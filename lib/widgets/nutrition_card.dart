import 'package:flutter/material.dart';

import '../models/scan_record.dart';
import '../services/nutrition_helper.dart';
import '../theme/app_theme.dart';

class NutritionCard extends StatefulWidget {
  final NutritionInfo nutrition;

  const NutritionCard({super.key, required this.nutrition});

  @override
  State<NutritionCard> createState() => _NutritionCardState();
}

class _NutritionCardState extends State<NutritionCard> {
  late ParsedNutritionBasis _parsedBasis;
  late double _servingAmount;

  @override
  void initState() {
    super.initState();
    _parsedBasis = NutritionHelper.parseBasis(widget.nutrition.basis);
    _servingAmount = _parsedBasis.amount;
  }

  @override
  void didUpdateWidget(covariant NutritionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nutrition.basis != widget.nutrition.basis) {
      _parsedBasis = NutritionHelper.parseBasis(widget.nutrition.basis);
      _servingAmount = _parsedBasis.amount;
    }
  }

  List<double> get _presets {
    final defaults = _parsedBasis.isLiquid
        ? <double>[100, 250, 330, 500]
        : <double>[30, 50, 100, 150, 200];
    if (!defaults.any((v) => (v - _parsedBasis.amount).abs() < 0.01)) {
      return [_parsedBasis.amount, ...defaults]..sort();
    }
    return defaults;
  }

  bool get _isScaled => (_servingAmount - _parsedBasis.amount).abs() > 0.01;

  double get _factor => _servingAmount / _parsedBasis.amount;

  String get _activeBasisLabel =>
      _isScaled ? '每 ${_parsedBasis.formatAmount(_servingAmount)}' : widget.nutrition.basis;

  Future<void> _promptCustomAmount() async {
    final ctrl = TextEditingController(
      text: _servingAmount == _servingAmount.roundToDouble()
          ? _servingAmount.toStringAsFixed(0)
          : _servingAmount.toStringAsFixed(1),
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('输入实际食用份量（${_parsedBasis.unit}）'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            hintText: _parsedBasis.isLiquid ? '例如：500' : '例如：65',
            suffixText: _parsedBasis.unit,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val != null && val > 0 && val <= 5000) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('换算'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && mounted) {
      setState(() => _servingAmount = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nutrition = widget.nutrition;
    final presets = _presets;
    final isPresetSelected =
        presets.any((v) => (v - _servingAmount).abs() < 0.01);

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
                    color: _isScaled
                        ? AppColors.primarySoft
                        : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _activeBasisLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: _isScaled
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight: _isScaled ? FontWeight.w700 : FontWeight.w500,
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
              const SizedBox(height: 12),
              // Serving Portion Converter Strip
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.scale_outlined,
                          size: 15,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isScaled
                                ? '已按 ${_parsedBasis.formatAmount(_servingAmount)} 换算（${_factor.toStringAsFixed(_factor == _factor.roundToDouble() ? 0 : 1)}×）'
                                : '按实际食用份量换算',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _isScaled
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (_isScaled)
                          GestureDetector(
                            onTap: () => setState(
                              () => _servingAmount = _parsedBasis.amount,
                            ),
                            child: const Text(
                              '恢复基准',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final amount in presets)
                          _PortionChip(
                            label: _parsedBasis.formatAmount(amount),
                            selected: (_servingAmount - amount).abs() < 0.01,
                            onTap: () =>
                                setState(() => _servingAmount = amount),
                          ),
                        _PortionChip(
                          label: !isPresetSelected
                              ? '${_parsedBasis.formatAmount(_servingAmount)} ✎'
                              : '自定义',
                          selected: !isPresetSelected,
                          onTap: _promptCustomAmount,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < nutrition.items.length; i++) ...[
                _NutritionRow(
                  item: NutritionHelper.scaleItem(nutrition.items[i], _factor),
                  basis: _activeBasisLabel,
                  isScaled: _isScaled,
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

class _PortionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PortionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : AppColors.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _NutritionRow extends StatelessWidget {
  final NutritionItem item;
  final String basis;
  final bool isScaled;

  const _NutritionRow({
    required this.item,
    required this.basis,
    required this.isScaled,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = NutritionHelper.levelTextColor(item);
    final bgColor = NutritionHelper.levelBgColor(item);
    final isBeneficial = item.key == 'protein' || item.key == 'fiber';
    final highScaledNrv = isScaled &&
        !isBeneficial &&
        item.nrvPercent != null &&
        item.nrvPercent! >= 50;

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
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: highScaledNrv
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: highScaledNrv
                              ? AppColors.danger
                              : AppColors.textMuted,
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
