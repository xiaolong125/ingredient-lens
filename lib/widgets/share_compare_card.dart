import 'dart:io';

import 'package:flutter/material.dart';

import '../models/compare_record.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../services/nutrition_helper.dart';
import '../theme/app_theme.dart';
import 'score_bar.dart';

/// A comprehensive, high-readability multi-product PK comparison card (2~8 items)
/// rendered offscreen as a PNG image for sharing.
class ShareCompareCard extends StatelessWidget {
  final List<ScanRecord> records;
  final HealthProfile profile;
  final String aiVerdict;
  final DateTime timestamp;

  const ShareCompareCard({
    super.key,
    required this.records,
    required this.profile,
    this.aiVerdict = '',
    required this.timestamp,
  });

  String _formatDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }

  Set<int> _findWinnerIndices(
    List<double?> values, {
    required bool higherIsBetter,
  }) {
    final valid = values.whereType<double>().toList();
    if (valid.length < 2) return const {};
    final maxVal = valid.reduce((a, b) => a > b ? a : b);
    final minVal = valid.reduce((a, b) => a < b ? a : b);
    if ((maxVal - minVal).abs() < 0.05) return const {};
    final target = higherIsBetter ? maxVal : minVal;
    final winners = <int>{};
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v != null && (v - target).abs() < 0.05) {
        winners.add(i);
      }
    }
    return winners;
  }

  List<_ShareTableRowData> _buildNutritionRows(bool sameBasis) {
    final itemMaps = records
        .map((r) => {for (final e in r.analysis.nutrition.items) e.key: e})
        .toList();

    const preferredOrder = [
      'energy',
      'protein',
      'fat',
      'saturated_fat',
      'carbs',
      'sugar',
      'sodium',
      'fiber',
    ];
    final allKeys = <String>{
      for (final map in itemMaps) ...map.keys,
    };
    final orderedKeys = <String>[
      ...preferredOrder.where(allKeys.contains),
      ...allKeys.where((k) => !preferredOrder.contains(k)),
    ];

    return orderedKeys.map((key) {
      final items = itemMaps.map((m) => m[key]).toList();
      final label = items
          .whereType<NutritionItem>()
          .map((e) => e.name)
          .firstWhere((_) => true, orElse: () => key);
      final units = items
          .whereType<NutritionItem>()
          .map((e) => e.unit.toLowerCase())
          .toSet();
      final comparable = sameBasis && units.length == 1;
      final higherIsBetter = key == 'protein' || key == 'fiber';
      final winners = comparable
          ? _findWinnerIndices(
              items.map((e) => e?.value).toList(),
              higherIsBetter: higherIsBetter,
            )
          : const <int>{};

      return _ShareTableRowData(
        label: label,
        values: items
            .map((e) => e != null ? NutritionHelper.formatValueWithUnit(e) : '-')
            .toList(),
        winnerIndices: winners,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scores = records.map((r) => r.score.toDouble()).toList();
    final scoreWinners = _findWinnerIndices(scores, higherIsBetter: true);
    final ingredientCounts =
        records.map((r) => r.analysis.ingredients.length.toDouble()).toList();
    final ingredientWinners =
        _findWinnerIndices(ingredientCounts, higherIsBetter: false);
    final keyFocusCounts = records
        .map((r) =>
            r.analysis.ingredients.where((e) => e.isKeyFocus).length.toDouble())
        .toList();
    final keyFocusWinners =
        _findWinnerIndices(keyFocusCounts, higherIsBetter: false);
    final allergenCounts =
        records.map((r) => r.analysis.allergens.length.toDouble()).toList();
    final allergenWinners =
        _findWinnerIndices(allergenCounts, higherIsBetter: false);
    final alertCounts = records
        .map((r) =>
            (NutritionHelper.findMatchedAllergens(r.analysis, profile).length +
                    NutritionHelper.findMatchedAvoidList(r.analysis, profile)
                        .length)
                .toDouble())
        .toList();
    final alertWinners =
        _findWinnerIndices(alertCounts, higherIsBetter: false);

    final uniqueBases =
        records.map((r) => r.analysis.nutrition.basis).toSet();
    final sameBasis = uniqueBases.length == 1;
    final nutRows = _buildNutritionRows(sameBasis);
    final cardWidth = records.length <= 4
        ? 390.0
        : 390.0 + (records.length - 4) * 58.0;
    final heroCols = records.length >= 7
        ? 4
        : records.length >= 5
            ? 3
            : 2;

    return Container(
      width: cardWidth,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.headerMintStart, AppColors.background],
          stops: [0.0, 0.2],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Brand Header
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.eco_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                '配料镜',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                records.length > 2
                    ? '${records.length} 款商品 PK 对比卡'
                    : '商品 PK 对比卡',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              const Spacer(),
              Text(
                _formatDate(timestamp),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Main Card
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Adaptive Hero Grid (2/3/4 columns depending on item count)
                for (var rowStart = 0;
                    rowStart < records.length;
                    rowStart += heroCols) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var col = 0; col < heroCols; col++) ...[
                        if (col > 0) const SizedBox(width: 8),
                        if (rowStart + col < records.length)
                          Expanded(
                            child: _ShareHeroSide(
                              tag: CompareRecord.labelForIndex(rowStart + col),
                              record: records[rowStart + col],
                              isWinner: scoreWinners.contains(rowStart + col),
                            ),
                          )
                        else
                          const Expanded(child: SizedBox.shrink()),
                      ],
                    ],
                  ),
                  if (rowStart + heroCols < records.length)
                    const SizedBox(height: 8),
                ],

                // 2. AI Verdict if generated
                if (aiVerdict.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'AI 选品裁判结论',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          aiVerdict.trim(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 3. One-line Summary Comparison
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 12),
                const _CompareSectionTitle(title: '一句话总评'),
                const SizedBox(height: 7),
                for (var i = 0; i < records.length; i++) ...[
                  Container(
                    width: double.infinity,
                    margin: EdgeInsets.only(
                      bottom: i == records.length - 1 ? 0 : 6,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '商品 ${CompareRecord.labelForIndex(i)}：',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          TextSpan(
                            text: records[i].oneLineSummary,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 4. Core Metrics Table
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 12),
                const _CompareSectionTitle(title: '核心指标对比'),
                const SizedBox(height: 6),
                _ShareMultiTable(
                  columnCount: records.length,
                  rows: [
                    _ShareTableRowData(
                      label: '综合评分',
                      values: records.map((r) => '${r.score}分').toList(),
                      winnerIndices: scoreWinners,
                    ),
                    _ShareTableRowData(
                      label: '配料总数',
                      values: records
                          .map((r) => '${r.analysis.ingredients.length}种')
                          .toList(),
                      winnerIndices: ingredientWinners,
                    ),
                    _ShareTableRowData(
                      label: '重点关注',
                      values: keyFocusCounts
                          .map((c) => '${c.round()}项')
                          .toList(),
                      winnerIndices: keyFocusWinners,
                    ),
                    _ShareTableRowData(
                      label: '致敏原数',
                      values: records
                          .map((r) => '${r.analysis.allergens.length}种')
                          .toList(),
                      winnerIndices: allergenWinners,
                    ),
                    _ShareTableRowData(
                      label: '档案预警',
                      values: alertCounts
                          .map((c) => c == 0 ? '无' : '${c.round()}项')
                          .toList(),
                      winnerIndices: alertWinners,
                      dangerIndices: {
                        for (var i = 0; i < alertCounts.length; i++)
                          if (alertCounts[i] > 0) i,
                      },
                    ),
                  ],
                ),

                // 5. Nutrition Comparison Table
                if (nutRows.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  _CompareSectionTitle(
                    title: '营养成分对比',
                    trailing: sameBasis ? uniqueBases.first : '基准不同',
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    '绿色为相对更优项（蛋白/纤维越高越优，热量/脂肪/糖/钠越低越优）',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _ShareMultiTable(
                    columnCount: records.length,
                    rows: nutRows,
                  ),
                ],

                // 6. Highlights & Key Focus Ingredients Comparison
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 12),
                const _CompareSectionTitle(title: '要点与重点成分对比'),
                const SizedBox(height: 8),
                for (var i = 0; i < records.length; i++) ...[
                  _ShareProductDetailBlock(
                    tag: CompareRecord.labelForIndex(i),
                    record: records[i],
                  ),
                  if (i != records.length - 1) ...[
                    const SizedBox(height: 8),
                    const Divider(height: 1, color: AppColors.border),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),
          const Center(
            child: Text(
              '由「配料镜」AI 识别生成 · 仅供个人选购参考',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareSectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;

  const _CompareSectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 13,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        if (trailing != null) ...[
          const Spacer(),
          Text(
            trailing!,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _ShareProductDetailBlock extends StatelessWidget {
  final String tag;
  final ScanRecord record;

  const _ShareProductDetailBlock({
    required this.tag,
    required this.record,
  });

  @override
  Widget build(BuildContext context) {
    final analysis = record.analysis;
    final warnings = analysis.highlights.warnings.take(3).toList();
    final positives = analysis.highlights.positives.take(2).toList();
    final keyFocusNames = analysis.ingredients
        .where((e) => e.isKeyFocus)
        .map((e) => e.name)
        .take(6)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: AppColors.fabDark,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '商品 $tag',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                record.productName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        if (warnings.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '警惕：${warnings.join("；")}',
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.danger,
              ),
            ),
          ),
        if (positives.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '优势：${positives.join("；")}',
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.safe,
              ),
            ),
          ),
        if (keyFocusNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '重点关注配料：${keyFocusNames.join("、")}',
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        if (analysis.allergens.isNotEmpty)
          Text(
            '致敏原：${analysis.allergens.join(" · ")}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textMuted,
            ),
          ),
      ],
    );
  }
}

class _ShareHeroSide extends StatelessWidget {
  final String tag;
  final ScanRecord record;
  final bool isWinner;

  const _ShareHeroSide({
    required this.tag,
    required this.record,
    required this.isWinner,
  });

  @override
  Widget build(BuildContext context) {
    final validPhoto = record.imagePaths.cast<String?>().firstWhere(
          (p) => p != null && File(p).existsSync(),
          orElse: () => null,
        );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isWinner
            ? AppColors.safeBg.withValues(alpha: 0.4)
            : AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isWinner
              ? AppColors.primary.withValues(alpha: 0.6)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '商品 $tag',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              if (isWinner)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppColors.safeBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    '领先',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.safe,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: validPhoto != null
                  ? Image.file(
                      File(validPhoto),
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      width: 54,
                      height: 54,
                      color: AppColors.primarySoft,
                      child: const Icon(
                        Icons.eco_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: Text(
              record.productName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${record.score}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 2),
              const Text(
                '分',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  record.ratingLevel.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: record.ratingLevel.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ScoreBar(score: record.score),
        ],
      ),
    );
  }
}

class _ShareTableRowData {
  final String label;
  final List<String> values;
  final Set<int> winnerIndices;
  final Set<int> dangerIndices;

  const _ShareTableRowData({
    required this.label,
    required this.values,
    this.winnerIndices = const {},
    this.dangerIndices = const {},
  });
}

class _ShareMultiTable extends StatelessWidget {
  final int columnCount;
  final List<_ShareTableRowData> rows;

  const _ShareMultiTable({
    required this.columnCount,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final compact = columnCount >= 4;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              SizedBox(
                width: compact ? 54 : 66,
                child: const Text(
                  '对比项',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              for (var i = 0; i < columnCount; i++)
                Expanded(
                  child: Text(
                    compact
                        ? CompareRecord.labelForIndex(i)
                        : '商品 ${CompareRecord.labelForIndex(i)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (final row in rows)
          Container(
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 0.7),
              ),
            ),
            padding: const EdgeInsets.symmetric(vertical: 5.5, horizontal: 4),
            child: Row(
              children: [
                SizedBox(
                  width: compact ? 54 : 66,
                  child: Text(
                    row.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 10.5 : 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                for (var i = 0; i < columnCount; i++)
                  Expanded(
                    child: _cell(
                      i < row.values.length ? row.values[i] : '-',
                      isWin: row.winnerIndices.contains(i),
                      isDanger: row.dangerIndices.contains(i),
                      compact: compact,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(
    String text, {
    required bool isWin,
    required bool isDanger,
    required bool compact,
  }) {
    final color = isDanger
        ? AppColors.danger
        : isWin
            ? AppColors.safe
            : AppColors.textPrimary;
    final bg = isDanger
        ? AppColors.dangerBg
        : isWin
            ? AppColors.safeBg
            : Colors.transparent;
    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 5, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 10.5 : 11,
            fontWeight: (isWin || isDanger) ? FontWeight.w700 : FontWeight.w500,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
