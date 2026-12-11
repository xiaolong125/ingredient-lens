import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/community_report.dart';
import '../models/scan_record.dart';

class CommunityServiceException implements Exception {
  final String message;
  const CommunityServiceException(this.message);

  @override
  String toString() => message;
}

class CommunityService {
  CommunityService._();
  static final CommunityService instance = CommunityService._();

  static const Duration _timeout = Duration(seconds: 15);
  final http.Client _client = http.Client();

  String _normalizeBaseUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) {
      throw const CommunityServiceException('尚未配置社区服务器地址');
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Future<({bool ok, String message, int reportCount})> testServer(
    String rawBaseUrl,
  ) async {
    try {
      final base = _normalizeBaseUrl(rawBaseUrl);
      final resp = await _client
          .get(Uri.parse('$base/health'))
          .timeout(_timeout);
      if (resp.statusCode != 200) {
        return (
          ok: false,
          message: '服务器返回异常状态 (HTTP ${resp.statusCode})',
          reportCount: 0,
        );
      }
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is Map && decoded['status'] == 'ok') {
        final count = (decoded['reports'] as num?)?.toInt() ?? 0;
        return (
          ok: true,
          message: '连接成功，当前社区已收录 $count 条商品报告',
          reportCount: count,
        );
      }
      return (
        ok: false,
        message: '服务器响应格式不匹配，请确认运行的是配料镜社区后端',
        reportCount: 0,
      );
    } on TimeoutException {
      return (ok: false, message: '连接超时，请检查服务器地址与端口', reportCount: 0);
    } on SocketException {
      return (ok: false, message: '无法连接到服务器，请检查网络或防火墙', reportCount: 0);
    } catch (e) {
      return (ok: false, message: '连接失败：$e', reportCount: 0);
    }
  }

  Future<CommunityLeaderboardPage> fetchLeaderboard({
    required String baseUrl,
    required String tab, // red | black | latest | hot
    String category = '',
    String query = '',
    String deviceId = '',
    int limit = 40,
    int offset = 0,
  }) async {
    final base = _normalizeBaseUrl(baseUrl);
    final uri = Uri.parse('$base/api/v1/reports').replace(
      queryParameters: {
        'tab': tab,
        if (category.isNotEmpty && category != '全部') 'category': category,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (deviceId.isNotEmpty) 'deviceId': deviceId,
        'limit': '$limit',
        'offset': '$offset',
      },
    );

    try {
      final resp = await _client.get(uri).timeout(_timeout);
      final bodyText = utf8.decode(resp.bodyBytes);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw CommunityServiceException(_extractError(bodyText, resp.statusCode));
      }
      final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
      final rawItems = decoded['items'] as List? ?? const [];
      final items = rawItems
          .whereType<Map>()
          .map((e) => CommunityReport.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final categories = (decoded['categories'] as List? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      final total = (decoded['total'] as num?)?.toInt() ?? items.length;
      return CommunityLeaderboardPage(
        items: items,
        categories: categories,
        total: total,
      );
    } on CommunityServiceException {
      rethrow;
    } on TimeoutException {
      throw const CommunityServiceException('加载榜单超时，请检查网络连接');
    } on SocketException {
      throw const CommunityServiceException('无法连接到社区服务器，请检查网络或服务器状态');
    } catch (e) {
      throw CommunityServiceException('加载榜单失败：$e');
    }
  }

  /// Submits a sanitized product report anonymously. Personal health profile
  /// advice and local images are never sent.
  Future<CommunityReport> submitReport({
    required String baseUrl,
    required ScanRecord record,
    required String deviceId,
  }) async {
    final base = _normalizeBaseUrl(baseUrl);
    final sanitizedAnalysis = Map<String, dynamic>.from(
      record.analysis.toJson(),
    )..['personalizedAdvice'] = {
        'verdict': '',
        'matchedAllergens': <String>[],
        'matchedAvoidList': <String>[],
        'tips': <String>[],
      };

    final payload = {
      'productName': record.productName,
      'category': record.analysis.category,
      'score': record.score,
      'ratingLevel': record.ratingLevel.id,
      'oneLineSummary': record.oneLineSummary,
      'analysis': sanitizedAnalysis,
      'deviceId': deviceId,
    };

    try {
      final resp = await _client
          .post(
            Uri.parse('$base/api/v1/reports'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      final bodyText = utf8.decode(resp.bodyBytes);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw CommunityServiceException(_extractError(bodyText, resp.statusCode));
      }
      final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
      return CommunityReport.fromJson(decoded);
    } on CommunityServiceException {
      rethrow;
    } on TimeoutException {
      throw const CommunityServiceException('上传超时，请稍后重试');
    } on SocketException {
      throw const CommunityServiceException('无法连接到社区服务器，请检查网络或服务器地址');
    } catch (e) {
      throw CommunityServiceException('分享失败：$e');
    }
  }

  Future<({int upvotes, bool upvoted})> toggleUpvote({
    required String baseUrl,
    required String reportId,
    required String deviceId,
  }) async {
    final base = _normalizeBaseUrl(baseUrl);
    try {
      final resp = await _client
          .post(
            Uri.parse('$base/api/v1/reports/$reportId/upvote'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'deviceId': deviceId}),
          )
          .timeout(_timeout);
      final bodyText = utf8.decode(resp.bodyBytes);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw CommunityServiceException(_extractError(bodyText, resp.statusCode));
      }
      final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
      return (
        upvotes: (decoded['upvotes'] as num?)?.toInt() ?? 0,
        upvoted: decoded['upvoted'] == true,
      );
    } on CommunityServiceException {
      rethrow;
    } catch (e) {
      throw CommunityServiceException('点赞操作失败：$e');
    }
  }

  String _extractError(String bodyText, int statusCode) {
    try {
      final decoded = jsonDecode(bodyText);
      if (decoded is Map && decoded['error'] != null) {
        return decoded['error'].toString();
      }
    } catch (_) {}
    return '请求失败 (HTTP $statusCode)';
  }
}
