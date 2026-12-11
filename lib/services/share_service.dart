import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../widgets/share_compare_card.dart';
import '../widgets/share_report_card.dart';

class ShareService {
  ShareService._();
  static final ShareService instance = ShareService._();

  Future<Uint8List> _renderWidgetToPng({
    required BuildContext context,
    required Widget child,
    List<String> precachePhotoPaths = const [],
    double pixelRatio = 2.8,
  }) async {
    final overlay = Overlay.of(context);

    for (final photoPath in precachePhotoPaths) {
      if (!File(photoPath).existsSync() || !context.mounted) continue;
      try {
        await precacheImage(FileImage(File(photoPath)), context);
      } catch (_) {}
    }

    final boundaryKey = GlobalKey();
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -5000,
        top: 0,
        child: IgnorePointer(
          child: Material(
            type: MaterialType.transparency,
            child: RepaintBoundary(
              key: boundaryKey,
              child: child,
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await WidgetsBinding.instance.endOfFrame;

      final renderObj = boundaryKey.currentContext?.findRenderObject();
      if (renderObj is! RenderRepaintBoundary) {
        throw StateError('无法生成分享卡片图像');
      }

      final ui.Image image = await renderObj.toImage(pixelRatio: pixelRatio);
      try {
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) {
          throw StateError('卡片图像编码失败');
        }
        return byteData.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      entry.remove();
    }
  }

  Future<void> _sharePngBytes(Uint8List bytes, String baseFileName) async {
    final tempDir = await getTemporaryDirectory();
    final safeName = baseFileName
        .replaceAll(RegExp(r'[^\u4e00-\u9fa5a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final trimmedName =
        safeName.length > 28 ? safeName.substring(0, 28) : safeName;
    final fileName =
        '${trimmedName.isEmpty ? "配料镜报告" : trimmedName}_${DateTime.now().millisecondsSinceEpoch}.png';
    final filePath = p.join(tempDir.path, fileName);
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType: 'image/png',
            name: fileName,
          ),
        ],
      ),
    );
  }

  /// Renders [ShareReportCard] offscreen as a crisp PNG byte buffer.
  Future<Uint8List> renderReportCardPng({
    required BuildContext context,
    required ScanRecord record,
    List<String> matchedAllergens = const [],
    List<String> matchedAvoid = const [],
    double pixelRatio = 2.8,
  }) async {
    final firstValid = record.imagePaths
        .where((path) => File(path).existsSync())
        .take(1)
        .toList();
    return _renderWidgetToPng(
      context: context,
      precachePhotoPaths: firstValid,
      pixelRatio: pixelRatio,
      child: ShareReportCard(
        record: record,
        matchedAllergens: matchedAllergens,
        matchedAvoid: matchedAvoid,
      ),
    );
  }

  /// Generates the single-product report card PNG and opens the native OS share sheet.
  Future<void> shareReportImage({
    required BuildContext context,
    required ScanRecord record,
    List<String> matchedAllergens = const [],
    List<String> matchedAvoid = const [],
  }) async {
    final bytes = await renderReportCardPng(
      context: context,
      record: record,
      matchedAllergens: matchedAllergens,
      matchedAvoid: matchedAvoid,
    );
    await _sharePngBytes(bytes, '配料镜_${record.productName}');
  }

  /// Generates the multi-product PK comparison card PNG and opens the native OS share sheet.
  Future<void> shareCompareImage({
    required BuildContext context,
    required List<ScanRecord> records,
    required HealthProfile profile,
    String aiVerdict = '',
    DateTime? timestamp,
  }) async {
    final photosToCache = <String>[
      for (final r in records)
        ...r.imagePaths.where((path) => File(path).existsSync()).take(1),
    ];
    final bytes = await _renderWidgetToPng(
      context: context,
      precachePhotoPaths: photosToCache,
      child: ShareCompareCard(
        records: records,
        profile: profile,
        aiVerdict: aiVerdict,
        timestamp: timestamp ?? DateTime.now(),
      ),
    );
    final leadName = records.isNotEmpty ? records.first.productName : '对比';
    await _sharePngBytes(bytes, '配料镜PK_${records.length}款_$leadName');
  }
}
