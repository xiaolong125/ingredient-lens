import 'package:flutter/material.dart';

import '../models/scan_record.dart';
import '../services/nutrition_helper.dart';
import '../theme/app_theme.dart';

class NutritionCard extends StatelessWidget {
  final NutritionInfo nutrition;

  const NutritionCard({super.key, required this.nutrition});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '营养成分表',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    nutrition.basis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            if (nutrition.summary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  nutrition.summary,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
            if (nutrition.items.isEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                '未在照片中识别到具体营养成分表数值。',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
            ] else ...[
              const SizedBox(height: 8),
              for (var i = 0; i < nutrition.items.length; i++) ...[
                _NutritionRow(
                  item: nutrition.items[i],
                  basis: nutrition.basis,
                ),
                if (i != nutrition.items.length - 1)
                  const Divider(height: 1, color: AppColors.border),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _NutritionRow extends StatelessWidget {
  final NutritionItem item;
  final String basis;

  const _NutritionRow({
    required this.item,
    required this.basis,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = NutritionHelper.levelTextColor(item);
    final bgColor = NutritionHelper.levelBgColor(item);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _iconForKey(item.key),
              size: 19,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (item.nrvPercent != null && item.nrvPercent! > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        'NRV ${item.nrvPercent!.round()}%',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  NutritionHelper.buildAnalogy(item, basis: basis),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              NutritionHelper.levelLabel(item.level),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'energy':
        return Icons.local_fire_department_outlined;
      case 'protein':
        return Icons.egg_alt_outlined;
      case 'fat':
      case 'saturated_fat':
      case 'trans_fat':
        return Icons.water_drop_outlined;
      case 'carbs':
        return Icons.bakery_dining_outlined;
      case 'sugar':
        return Icons.icecream_outlined;
      case 'sodium':
        return Icons.grain_outlined;
      case 'fiber':
        return Icons.eco_outlined;
      default:
        return Icons.analytics_outlined;
    }
  }
}
