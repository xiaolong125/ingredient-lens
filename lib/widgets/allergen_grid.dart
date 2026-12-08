import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AllergenGrid extends StatelessWidget {
  final List<String> allergens;
  final List<String> personalAllergens;

  const AllergenGrid({
    super.key,
    required this.allergens,
    required this.personalAllergens,
  });

  bool _isPersonalMatch(String allergen) {
    final lower = allergen.toLowerCase();
    for (final p in personalAllergens) {
      final target = p.trim().toLowerCase();
      if (target.isEmpty) continue;
      if (lower.contains(target) || target.contains(lower)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (allergens.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '存在 ${allergens.length} 种常见致敏原',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: allergens.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final allergen = allergens[index];
                  final matched = _isPersonalMatch(allergen);
                  return Container(
                    width: 82,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: matched ? AppColors.dangerBg : AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: matched ? AppColors.danger : AppColors.border,
                        width: matched ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _emojiForAllergen(allergen),
                          style: const TextStyle(fontSize: 26),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          allergen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                matched ? FontWeight.w700 : FontWeight.w500,
                            color: matched
                                ? AppColors.danger
                                : AppColors.textPrimary,
                          ),
                        ),
                        if (matched)
                          const Text(
                            '已命中',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.danger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _emojiForAllergen(String name) {
    if (name.contains('麸') || name.contains('麦') || name.contains('谷')) {
      return '🌾';
    }
    if (name.contains('乳') || name.contains('奶')) return '🥛';
    if (name.contains('蛋')) return '🥚';
    if (name.contains('豆')) return '🫘';
    if (name.contains('花生')) return '🥜';
    if (name.contains('坚果') || name.contains('核桃') || name.contains('杏仁')) {
      return '🌰';
    }
    if (name.contains('海鲜') ||
        name.contains('鱼') ||
        name.contains('虾') ||
        name.contains('蟹')) {
      return '🦐';
    }
    if (name.contains('芝麻')) return '🌿';
    return '⚠️';
  }
}
