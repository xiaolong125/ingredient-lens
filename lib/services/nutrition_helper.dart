import 'package:flutter/material.dart';

import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../theme/app_theme.dart';

class ParsedNutritionBasis {
  final double amount;
  final String unit; // 'g' or 'mL'

  const ParsedNutritionBasis({
    required this.amount,
    required this.unit,
  });

  bool get isLiquid => unit.toLowerCase() == 'ml';

  String formatAmount(double val) {
    final text = val == val.roundToDouble()
        ? val.toStringAsFixed(0)
        : val.toStringAsFixed(1);
    return '$text$unit';
  }
}

class NutritionHelper {
  /// Parses a nutrition basis string like "每 100g", "每 100mL", "每 30克" into
  /// a numeric base amount and normalized unit ("g" or "mL").
  static ParsedNutritionBasis parseBasis(String basis) {
    final lower = basis.toLowerCase();
    final isLiquid = lower.contains('ml') || basis.contains('毫升');
    final unit = isLiquid ? 'mL' : 'g';
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(basis);
    final parsed = match != null ? double.tryParse(match.group(1)!) : null;
    final amount = (parsed != null && parsed > 0) ? parsed : 100.0;
    return ParsedNutritionBasis(amount: amount, unit: unit);
  }

  /// Returns a scaled copy of [item] for an actual serving factor (e.g., 0.5x or 2.5x).
  static NutritionItem scaleItem(NutritionItem item, double factor) {
    if ((factor - 1.0).abs() < 0.001) return item;
    final scaledVal = item.value * factor;
    final scaledNrv =
        item.nrvPercent != null ? item.nrvPercent! * factor : null;
    return NutritionItem(
      key: item.key,
      name: item.name,
      value: scaledVal,
      unit: item.unit,
      nrvPercent: scaledNrv,
      level: item.level,
      analogy: item.analogy,
    );
  }

  static String formatValueWithUnit(NutritionItem item) {
    final formatted = item.value == item.value.roundToDouble()
        ? item.value.toStringAsFixed(0)
        : item.value.toStringAsFixed(1);
    final unitCn = switch (item.unit.toLowerCase()) {
      'kcal' => '大卡',
      'kj' => '千焦',
      'g' => '克',
      'mg' => '毫克',
      _ => item.unit,
    };
    return '$formatted $unitCn';
  }

  /// Computes intuitive everyday food analogies deterministically from nutrition values.
  static String buildAnalogy(NutritionItem item, {String basis = '每 100g'}) {
    final baseText = '$basis含 ${formatValueWithUnit(item)}';
    if (item.value <= 0) {
      return '$baseText，几乎不含';
    }

    switch (item.key) {
      case 'energy':
        final bowls = item.value / 200.0;
        final iconCount = bowls.ceil().clamp(1, 4);
        final icons = List.filled(iconCount, '🍚').join();
        return '$baseText，约为 ${bowls.toStringAsFixed(1)} 碗米饭 $icons';
      case 'protein':
        final eggs = item.value / 6.0;
        final iconCount = eggs.ceil().clamp(1, 4);
        final icons = List.filled(iconCount, '🥚').join();
        return '$baseText，约为 ${eggs.toStringAsFixed(1)} 个鸡蛋 $icons';
      case 'fat':
        final spoons = item.value / 10.0;
        return '$baseText，约为 ${spoons.toStringAsFixed(1)} 勺食用油 🥄';
      case 'saturated_fat':
        final pct = ((item.value / 20.0) * 100).round();
        return '$baseText，约占每日建议上限 $pct%';
      case 'carbs':
        final buns = item.value / 45.0;
        final iconCount = buns.ceil().clamp(1, 4);
        final icons = List.filled(iconCount, '🍞').join();
        return '$baseText，约为 ${buns.toStringAsFixed(1)} 个馒头 $icons';
      case 'sugar':
        final cubes = item.value / 4.5;
        return '$baseText，约为 ${cubes.toStringAsFixed(1)} 块方糖 🧊';
      case 'sodium':
        final packs = item.value / 600.0;
        final saltG = item.value / 393.0;
        return '$baseText，约为 ${packs.toStringAsFixed(1)} 包榨菜（约 ${saltG.toStringAsFixed(1)}g 盐）🧂';
      case 'fiber':
        final pct = ((item.value / 25.0) * 100).round();
        return '$baseText，约占每日推荐膳食纤维 $pct% 🥦';
      default:
        if (item.analogy.isNotEmpty) {
          return '$baseText，${item.analogy}';
        }
        return baseText;
    }
  }

  static String levelLabel(String level) {
    switch (level.toLowerCase()) {
      case 'very_high':
        return '很高';
      case 'high':
        return '偏高';
      case 'medium':
        return '中等';
      case 'low':
        return '较低';
      case 'zero':
        return '无';
      default:
        return '中等';
    }
  }

  static Color levelTextColor(NutritionItem item) {
    final isBeneficial = item.key == 'protein' || item.key == 'fiber';
    switch (item.level.toLowerCase()) {
      case 'very_high':
        return isBeneficial ? AppColors.safe : AppColors.danger;
      case 'high':
        return isBeneficial ? AppColors.safe : AppColors.caution;
      case 'medium':
        return AppColors.general;
      case 'low':
        return isBeneficial ? AppColors.general : AppColors.safe;
      case 'zero':
        return isBeneficial ? AppColors.textMuted : AppColors.safe;
      default:
        return AppColors.textSecondary;
    }
  }

  static Color levelBgColor(NutritionItem item) {
    final isBeneficial = item.key == 'protein' || item.key == 'fiber';
    switch (item.level.toLowerCase()) {
      case 'very_high':
        return isBeneficial ? AppColors.safeBg : AppColors.dangerBg;
      case 'high':
        return isBeneficial ? AppColors.safeBg : AppColors.cautionBg;
      case 'medium':
        return AppColors.generalBg;
      case 'low':
        return isBeneficial ? AppColors.generalBg : AppColors.safeBg;
      case 'zero':
        return isBeneficial ? AppColors.surfaceSubtle : AppColors.safeBg;
      default:
        return AppColors.surfaceSubtle;
    }
  }

  static Color riskTextColor(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'high':
        return AppColors.danger;
      case 'medium':
        return AppColors.caution;
      case 'low':
        return AppColors.general;
      default:
        return AppColors.safe;
    }
  }

  static Color riskBgColor(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'high':
        return AppColors.dangerBg;
      case 'medium':
        return AppColors.cautionBg;
      case 'low':
        return AppColors.generalBg;
      default:
        return AppColors.safeBg;
    }
  }

  static String riskLabel(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'high':
        return '高风险';
      case 'medium':
        return '需留意';
      case 'low':
        return '低风险';
      default:
        return '安全';
    }
  }

  /// Performs a deterministic client-side check against user's current HealthProfile.
  /// Only reports matches for allergens currently selected by the user, preventing
  /// stale or hallucinated AI matches from showing when no allergen is checked.
  static List<String> findMatchedAllergens(
    IngredientAnalysis analysis,
    HealthProfile profile,
  ) {
    final activeAllergens = profile.allergens
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (activeAllergens.isEmpty) return const [];

    final matched = <String>{};
    for (final userAllergen in activeAllergens) {
      final target = userAllergen.toLowerCase();
      for (final aiMatched in analysis.personalizedAdvice.matchedAllergens) {
        final aiLower = aiMatched.trim().toLowerCase();
        if (aiLower.isEmpty) continue;
        if (aiLower.contains(target) || target.contains(aiLower)) {
          matched.add(userAllergen);
        }
      }
      for (final detected in analysis.allergens) {
        final detectedLower = detected.trim().toLowerCase();
        if (detectedLower.isEmpty) continue;
        if (detectedLower.contains(target) || target.contains(detectedLower)) {
          matched.add(userAllergen);
        }
      }
      for (final item in analysis.ingredients) {
        if (item.name.toLowerCase().contains(target)) {
          matched.add(userAllergen);
        }
      }
      if (analysis.rawIngredientsText.toLowerCase().contains(target)) {
        matched.add(userAllergen);
      }
    }
    return matched.toList();
  }

  static List<String> findMatchedAvoidList(
    IngredientAnalysis analysis,
    HealthProfile profile,
  ) {
    final activeAvoid = profile.avoidIngredients
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (activeAvoid.isEmpty) return const [];

    final matched = <String>{};
    for (final avoid in activeAvoid) {
      final target = avoid.toLowerCase();
      for (final aiMatched in analysis.personalizedAdvice.matchedAvoidList) {
        final aiLower = aiMatched.trim().toLowerCase();
        if (aiLower.isEmpty) continue;
        if (aiLower.contains(target) || target.contains(aiLower)) {
          matched.add(avoid);
        }
      }
      for (final item in analysis.ingredients) {
        if (item.name.toLowerCase().contains(target) ||
            item.explanation.toLowerCase().contains(target)) {
          matched.add(avoid);
        }
      }
      if (analysis.rawIngredientsText.toLowerCase().contains(target)) {
        matched.add(avoid);
      }
    }
    return matched.toList();
  }
}
