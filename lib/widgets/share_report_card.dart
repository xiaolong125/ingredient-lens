import 'dart:io';

import 'package:flutter/material.dart';

import '../models/scan_record.dart';
import '../services/nutrition_helper.dart';
import '../theme/app_theme.dart';
import 'score_bar.dart';

/// A comprehensive, high-readability report card designed to be rendered
/// offscreen as a PNG image for sharing to friends and family.
class ShareReportCard extends StatelessWidget {
  final ScanRecord record;
  final List<String> matchedAllergens;
  final List<String> matchedAvoid;

  const ShareReportCard({
    super.key,
    required this.record,
    this.matchedAllergens = const [],
    this.matchedAvoid = const [],
  });

  String _formatDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }

  bool _isPersonalAllergen(String allergen) {
    final lower = allergen.toLowerCase();
    for (final m in matchedAllergens) {
      final t = m.trim().toLowerCase();
      if (t.isEmpty) continue;
      if (lower.contains(t) || t.contains(lower)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final analysis = record.analysis;
    final validPhoto = record.imagePaths
        .where((p) => File(p).existsSync())
        .cast<String?>()
        .firstWhere((_) => true, orElse: () => null);
    final rawIngredients = analysis.displayRawIngredientsText;
    final rawNutritionRows = analysis.displayRawNutritionRows;
    final hasPersonalAlert =
        matchedAllergens.isNotEmpty || matchedAvoid.isNotEmpty;
    final keyFocusIngredients =
        analysis.ingredients.where((e) => e.isKeyFocus).take(6).toList();
    final highlightNutrition = analysis.nutrition.items
        .where((e) =>
            e.key == 'energy' ||
            e.key == 'protein' ||
            e.key == 'fat' ||
            e.key == 'sugar' ||
            e.key == 'sodium')
        .take(5)
        .toList();

    return Container(
      width: 390,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.headerMintStart, AppColors.background],
          stops: [0.0, 0.22],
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
              const Text(
                'AI 成分体检卡',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              const Spacer(),
              Text(
                _formatDate(record.createdAt),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Main White Report Card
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
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Product Name + Score + Photo
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.productName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              height: 1.3,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (analysis.category.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              analysis.category,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '${analysis.score}',
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.textPrimary,
                                  height: 1.0,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Text(
                                '分',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: analysis.ratingLevel.backgroundColor,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  analysis.ratingLevel.label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: analysis.ratingLevel.color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: 170,
                            child: ScoreBar(score: analysis.score),
                          ),
                          if (analysis.peerComparison.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              analysis.peerComparison,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (validPhoto != null) ...[
                      const SizedBox(width: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.file(
                          File(validPhoto),
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ],
                ),

                // One-line Summary
                if (analysis.oneLineSummary.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      analysis.oneLineSummary,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],

                // Personal Alert if matched
                if (hasPersonalAlert) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (matchedAllergens.isNotEmpty)
                          Text(
                            '⚠ 命中过敏原：${matchedAllergens.join("、")}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.danger,
                            ),
                          ),
                        if (matchedAvoid.isNotEmpty)
                          Text(
                            '⚠ 命中避雷成分：${matchedAvoid.join("、")}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                // 2. Highlights (Warnings / Cautions / Positives)
                if (analysis.highlights.warnings.isNotEmpty ||
                    analysis.highlights.cautions.isNotEmpty ||
                    analysis.highlights.positives.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  const _CardSectionTitle(title: '要点速览'),
                  const SizedBox(height: 8),
                  if (analysis.highlights.warnings.isNotEmpty) ...[
                    const _CardPill(
                      label: '警惕项',
                      color: AppColors.danger,
                      bgColor: AppColors.dangerBg,
                    ),
                    const SizedBox(height: 6),
                    ...analysis.highlights.warnings.map(
                      (e) => _CardBullet(text: e),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (analysis.highlights.cautions.isNotEmpty) ...[
                    const _CardPill(
                      label: '留意项',
                      color: AppColors.general,
                      bgColor: AppColors.generalBg,
                    ),
                    const SizedBox(height: 6),
                    ...analysis.highlights.cautions.map(
                      (e) => _CardBullet(text: e),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (analysis.highlights.positives.isNotEmpty) ...[
                    const _CardPill(
                      label: '优势项',
                      color: AppColors.safe,
                      bgColor: AppColors.safeBg,
                    ),
                    const SizedBox(height: 6),
                    ...analysis.highlights.positives.map(
                      (e) => _CardBullet(text: e),
                    ),
                  ],
                ],

                // 3. Personalized Advice
                if (analysis.personalizedAdvice.verdict.isNotEmpty ||
                    analysis.personalizedAdvice.tips.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  const _CardSectionTitle(title: '个体化建议'),
                  const SizedBox(height: 8),
                  if (analysis.personalizedAdvice.verdict.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        analysis.personalizedAdvice.verdict,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  ...analysis.personalizedAdvice.tips.map(
                    (tip) => _CardBullet(text: tip),
                  ),
                ],

                // 4. Ingredient Groups & Key Focus Ingredients Breakdown
                if (analysis.ingredientGroups.isNotEmpty ||
                    keyFocusIngredients.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  _CardSectionTitle(
                    title: '配料与添加剂拆解',
                    trailing: analysis.ingredients.isNotEmpty
                        ? '共 ${analysis.ingredients.length} 种成分'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  for (final group in analysis.ingredientGroups) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 7),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 1),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  NutritionHelper.riskBgColor(group.riskLevel),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '${group.count}项',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: NutritionHelper.riskTextColor(
                                  group.riskLevel,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  group.title,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (group.subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    group.subtitle,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (keyFocusIngredients.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const Text(
                      '重点关注成分说明',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    for (final item in keyFocusIngredients)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    NutritionHelper.riskBgColor(item.riskLevel),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                NutritionHelper.riskLabel(item.riskLevel),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: NutritionHelper.riskTextColor(
                                    item.riskLevel,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${item.name}：',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    TextSpan(
                                      text: item.explanation.isNotEmpty
                                          ? item.explanation
                                          : item.category,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],

                // 5. Nutrition Evaluation + Table + Food Analogies
                if (rawNutritionRows.isNotEmpty ||
                    analysis.nutrition.summary.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  _CardSectionTitle(
                    title: '营养成分表与解读',
                    trailing: analysis.nutrition.basis.isNotEmpty
                        ? analysis.nutrition.basis
                        : null,
                  ),
                  if (analysis.nutrition.summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      analysis.nutrition.summary,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  if (rawNutritionRows.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Container(
                            color: AppColors.surfaceSubtle,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: const Row(
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: Text(
                                    '项目',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    '含量',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    'NRV%',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final row in rawNutritionRows) ...[
                            const Divider(height: 1, color: AppColors.border),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5.5,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      row.name,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      row.value.isEmpty ? '-' : row.value,
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      row.nrv.isEmpty ? '-' : row.nrv,
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (highlightNutrition.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < highlightNutrition.length; i++) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${highlightNutrition[i].name}：',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    NutritionHelper.buildAnalogy(
                                      highlightNutrition[i],
                                      basis: analysis.nutrition.basis,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (i != highlightNutrition.length - 1)
                              const SizedBox(height: 4),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],

                // 6. Recognized Ingredients List
                if (rawIngredients.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  const _CardSectionTitle(title: '识别配料表原文'),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      rawIngredients,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],

                // 7. Allergens Badges
                if (analysis.allergens.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const _CardSectionTitle(title: '常见致敏原'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: analysis.allergens.map((allergen) {
                      final hit = _isPersonalAllergen(allergen);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: hit
                              ? AppColors.dangerBg
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: hit ? AppColors.danger : AppColors.border,
                          ),
                        ),
                        child: Text(
                          hit ? '$allergen（命中）' : allergen,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: hit ? FontWeight.w700 : FontWeight.w500,
                            color: hit
                                ? AppColors.danger
                                : AppColors.textSecondary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],

                // 8. Eating Scenarios Guide
                if (analysis.scenarios.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 12),
                  const _CardSectionTitle(title: '食用场景指南'),
                  const SizedBox(height: 8),
                  for (var i = 0; i < analysis.scenarios.length; i++) ...[
                    Text(
                      analysis.scenarios[i].title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      analysis.scenarios[i].advice,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (i != analysis.scenarios.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),

          // Footer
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

class _CardSectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;

  const _CardSectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 14,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13.5,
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

class _CardPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color bgColor;

  const _CardPill({
    required this.label,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _CardBullet extends StatelessWidget {
  final String text;

  const _CardBullet({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 4.5, color: AppColors.textPrimary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
