import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/scan_record.dart';
import '../widgets/share_report_card.dart';

class ShareService {
  ShareService._();
  static final ShareService instance = ShareService._();

  /// Renders [ShareReportCard] offscreen as a crisp PNG byte buffer.
  Future<Uint8List> renderReportCardPng({
    required BuildContext context,
    required ScanRecord record,
    List<String> matchedAllergens = const [],
    List<String> matchedAvoid = const [],
    double pixelRatio = 2.8,
  }) async {
    final overlay = Overlay.of(context);

    // Precache the first valid product photo so Image.file is decoded before capture.
    final validPhoto = record.imagePaths
        .where((path) => File(path).existsSync())
        .cast<String?>()
        .firstWhere((_) => true, orElse: () => null);
    if (validPhoto != null && context.mounted) {
      try {
        await precacheImage(FileImage(File(validPhoto)), context);
      } catch (_) {
        // Proceed even if photo precaching fails.
      }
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
              child: ShareReportCard(
                record: record,
                matchedAllergens: matchedAllergens,
                matchedAvoid: matchedAvoid,
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);
    try {
      // Wait for layout & paint to settle.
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

  /// Generates the report card PNG and opens the native OS share sheet.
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

    final tempDir = await getTemporaryDirectory();
    final safeName = record.productName
        .replaceAll(RegExp(r'[^\u4e00-\u9fa5a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final trimmedName =
        safeName.length > 24 ? safeName.substring(0, 24) : safeName;
    final fileName =
        '配料镜_${trimmedName.isEmpty ? "报告" : trimmedName}_${DateTime.now().millisecondsSinceEpoch}.png';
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
}
