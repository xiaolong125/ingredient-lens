import 'dart:io';

import 'package:flutter/material.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../models/compare_record.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../services/ai_service.dart';
import '../services/nutrition_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/model_switcher_sheet.dart';
import '../widgets/score_bar.dart';
import '../services/share_service.dart';
import 'detail_screen.dart';

class CompareScreen extends StatefulWidget {
  final List<ScanRecord> records;
  final CompareRecord? savedRecord;

  const CompareScreen({
    super.key,
    required this.records,
    this.savedRecord,
  });

  factory CompareScreen.fromSaved(CompareRecord saved, {Key? key}) {
    return CompareScreen(
      key: key,
      records: saved.records,
      savedRecord: saved,
    );
  }

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  HealthProfile _profile = const HealthProfile();
  AiConfig _aiConfig = AiConfig.defaults;
  late CompareRecord _compareRecord;
  String? _aiVerdict;
  bool _loadingAi = false;
  bool _sharing = false;
  String? _aiError;

  List<ScanRecord> get _records => widget.records;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    if (widget.savedRecord != null) {
      _compareRecord = widget.savedRecord!;
      if (_compareRecord.aiVerdict.trim().isNotEmpty) {
        _aiVerdict = _compareRecord.aiVerdict.trim();
      }
    } else {
      _compareRecord = CompareRecord(
        id: 'cmp_${now.millisecondsSinceEpoch}',
        records: _records,
        createdAt: now,
        updatedAt: now,
      );
      _persistCompareRecord();
    }
    _loadPrefs();
  }

  Future<void> _persistCompareRecord() async {
    try {
      await DatabaseHelper.instance.upsertCompareRecord(_compareRecord);
    } catch (_) {
      // Safe no-op in non-DB test environments.
    }
  }

  Future<void> _shareCompareCard() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await ShareService.instance.shareCompareImage(
        context: context,
        records: _records,
        profile: _profile,
        aiVerdict: _aiVerdict ?? '',
        timestamp: _compareRecord.updatedAt,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('生成 PK 分享卡片失败：$e'),
            duration: const Duration(seconds: 2),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  Future<void> _deleteCompareRecord() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条 PK 记录？'),
        content: Text('确定删除这 ${_records.length} 款商品的对比记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await DatabaseHelper.instance.deleteCompareRecord(_compareRecord.id);
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _loadPrefs() async {
    final results = await Future.wait([
      PrefsRepository.instance.loadHealthProfile(),
      PrefsRepository.instance.loadAiConfig(),
    ]);
    if (!mounted) return;
    setState(() {
      _profile = results[0] as HealthProfile;
      _aiConfig = results[1] as AiConfig;
    });
  }

  Future<void> _switchModel() async {
    final next = await showModelSwitcherSheet(context);
    if (next != null && mounted) {
      setState(() => _aiConfig = next);
    }
  }

  Future<void> _runAiCompare() async {
    if (_loadingAi) return;
    setState(() {
      _loadingAi = true;
      _aiError = null;
    });
    try {
      final reply = await AiService.instance.compareProducts(
        config: _aiConfig,
        records: _records,
        profile: _profile,
      );
      final trimmed = reply.trim();
      _compareRecord = _compareRecord.copyWith(
        aiVerdict: trimmed,
        updatedAt: DateTime.now(),
      );
      await _persistCompareRecord();
      if (!mounted) return;
      setState(() {
        _aiVerdict = trimmed;
        _loadingAi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiError = AiService.formatFriendlyError(e);
        _loadingAi = false;
      });
    }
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

  List<_MultiNutritionRow> _buildNutritionRows(bool sameBasis) {
    final itemMaps = _records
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

      return _MultiNutritionRow(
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
    final records = _records;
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
            (NutritionHelper.findMatchedAllergens(r.analysis, _profile).length +
                    NutritionHelper.findMatchedAvoidList(r.analysis, _profile)
                        .length)
                .toDouble())
        .toList();
    final alertWinners =
        _findWinnerIndices(alertCounts, higherIsBetter: false);

    final uniqueBases =
        records.map((r) => r.analysis.nutrition.basis).toSet();
    final sameBasis = uniqueBases.length == 1;
    final nutritionRows = _buildNutritionRows(sameBasis);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          records.length > 2 ? '${records.length} 款商品 PK 对比' : '商品 PK 对比',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _switchModel,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 130),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _aiConfig.model.isNotEmpty
                            ? _aiConfig.model
                            : _aiConfig.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '分享 PK 卡片图',
            visualDensity: VisualDensity.compact,
            onPressed: _sharing ? null : _shareCompareCard,
            icon: _sharing
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.share_outlined, size: 21),
          ),
          IconButton(
            tooltip: '删除 PK 记录',
            visualDensity: VisualDensity.compact,
            onPressed: _deleteCompareRecord,
            icon: const Icon(Icons.delete_outline, size: 21),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // Product Hero Grid (2 columns per row, works cleanly for 2, 3, or 4 items)
          for (var rowStart = 0; rowStart < records.length; rowStart += 2) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _ProductHeroCard(
                    tag: CompareRecord.labelForIndex(rowStart),
                    record: records[rowStart],
                    isWinner: scoreWinners.contains(rowStart),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DetailScreen(record: records[rowStart]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (rowStart + 1 < records.length)
                  Expanded(
                    child: _ProductHeroCard(
                      tag: CompareRecord.labelForIndex(rowStart + 1),
                      record: records[rowStart + 1],
                      isWinner: scoreWinners.contains(rowStart + 1),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              DetailScreen(record: records[rowStart + 1]),
                        ),
                      ),
                    ),
                  )
                else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
            if (rowStart + 2 < records.length) const SizedBox(height: 10),
          ],

          const SizedBox(height: 14),

          // AI Verdict Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 19,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 7),
                      const Expanded(
                        child: Text(
                          'AI 选品裁判',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (_aiVerdict != null && !_loadingAi)
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: _runAiCompare,
                          child: const Text(
                            '重新生成',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_loadingAi)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '正在结合你的健康档案对比这 ${records.length} 款商品…',
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_aiVerdict != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SelectableText(
                        _aiVerdict!,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.6,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    )
                  else ...[
                    if (_aiError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.dangerBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _aiError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _runAiCompare,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: Text(
                          records.length > 2
                              ? '让 AI 给出 ${records.length} 选 1 选购建议'
                              : '让 AI 给出二选一选购建议',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Core Metrics Comparison Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '核心指标 PK',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _MultiCompareTable(
                    columnCount: records.length,
                    rows: [
                      _MultiCompareTableRow(
                        label: '综合评分',
                        values: records.map((r) => '${r.score} 分').toList(),
                        winnerIndices: scoreWinners,
                      ),
                      _MultiCompareTableRow(
                        label: '配料总数',
                        values: records
                            .map((r) => '${r.analysis.ingredients.length} 种')
                            .toList(),
                        winnerIndices: ingredientWinners,
                      ),
                      _MultiCompareTableRow(
                        label: '重点关注',
                        values: keyFocusCounts
                            .map((c) => '${c.round()} 项')
                            .toList(),
                        winnerIndices: keyFocusWinners,
                      ),
                      _MultiCompareTableRow(
                        label: '致敏原数',
                        values: records
                            .map((r) => '${r.analysis.allergens.length} 种')
                            .toList(),
                        winnerIndices: allergenWinners,
                      ),
                      _MultiCompareTableRow(
                        label: '档案预警',
                        values: alertCounts
                            .map((c) => c == 0 ? '无' : '命中 ${c.round()}')
                            .toList(),
                        winnerIndices: alertWinners,
                        dangerIndices: {
                          for (var i = 0; i < alertCounts.length; i++)
                            if (alertCounts[i] > 0) i,
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Nutrition Comparison Card
          if (nutritionRows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '营养成分对比',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          sameBasis ? uniqueBases.first : '基准不同（仅供参考）',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '绿色标示相对更优项（蛋白/膳食纤维越高越优，热量/脂肪/糖/钠越低越优）',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _MultiCompareTable(
                      columnCount: records.length,
                      rows: nutritionRows
                          .map(
                            (r) => _MultiCompareTableRow(
                              label: r.label,
                              values: r.values,
                              winnerIndices: r.winnerIndices,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Highlights Comparison Card
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '要点速览对比',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < records.length; i++) ...[
                    _HighlightsBlock(
                      tag: CompareRecord.labelForIndex(i),
                      productName: records[i].productName,
                      highlights: records[i].analysis.highlights,
                    ),
                    if (i != records.length - 1) ...[
                      const SizedBox(height: 10),
                      const Divider(height: 1, color: AppColors.border),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductHeroCard extends StatelessWidget {
  final String tag;
  final ScanRecord record;
  final bool isWinner;
  final VoidCallback onTap;

  const _ProductHeroCard({
    required this.tag,
    required this.record,
    required this.isWinner,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final validPhoto = record.imagePaths.cast<String?>().firstWhere(
          (p) => p != null && File(p).existsSync(),
          orElse: () => null,
        );

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isWinner ? AppColors.primary : AppColors.border,
          width: isWinner ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.fabDark,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '商品 $tag',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (isWinner)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.safeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '得分领先',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.safe,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: validPhoto != null
                      ? Image.file(
                          File(validPhoto),
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 64,
                          height: 64,
                          color: AppColors.primarySoft,
                          child: const Icon(
                            Icons.eco_rounded,
                            size: 26,
                            color: AppColors.primary,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: Text(
                  record.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${record.score}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Text(
                    '分',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      record.ratingLevel.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: record.ratingLevel.color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ScoreBar(score: record.score),
            ],
          ),
        ),
      ),
    );
  }
}

class _MultiCompareTableRow {
  final String label;
  final List<String> values;
  final Set<int> winnerIndices;
  final Set<int> dangerIndices;

  const _MultiCompareTableRow({
    required this.label,
    required this.values,
    this.winnerIndices = const {},
    this.dangerIndices = const {},
  });
}

class _MultiCompareTable extends StatelessWidget {
  final int columnCount;
  final List<_MultiCompareTableRow> rows;

  const _MultiCompareTable({
    required this.columnCount,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final useHorizontalScroll = columnCount >= 4;
    final table = Column(
      children: [
        // Header Row
        Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: const Text(
                  '对比项',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              for (var i = 0; i < columnCount; i++)
                useHorizontalScroll
                    ? SizedBox(
                        width: 76,
                        child: Text(
                          '商品 ${CompareRecord.labelForIndex(i)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    : Expanded(
                        child: Text(
                          '商品 ${CompareRecord.labelForIndex(i)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
            ],
          ),
        ),
        for (final row in rows) ...[
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    row.label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                for (var i = 0; i < columnCount; i++) ...[
                  if (useHorizontalScroll)
                    SizedBox(
                      width: 76,
                      child: _buildCell(
                        i < row.values.length ? row.values[i] : '-',
                        isWin: row.winnerIndices.contains(i),
                        isDanger: row.dangerIndices.contains(i),
                      ),
                    )
                  else
                    Expanded(
                      child: _buildCell(
                        i < row.values.length ? row.values[i] : '-',
                        isWin: row.winnerIndices.contains(i),
                        isDanger: row.dangerIndices.contains(i),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );

    if (!useHorizontalScroll) return table;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: table,
    );
  }

  Widget _buildCell(
    String text, {
    required bool isWin,
    required bool isDanger,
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: (isWin || isDanger) ? FontWeight.w700 : FontWeight.w500,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _HighlightsBlock extends StatelessWidget {
  final String tag;
  final String productName;
  final Highlights highlights;

  const _HighlightsBlock({
    required this.tag,
    required this.productName,
    required this.highlights,
  });

  @override
  Widget build(BuildContext context) {
    final warnings = highlights.warnings.take(3).toList();
    final positives = highlights.positives.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.fabDark,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '商品 $tag',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                productName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (warnings.isNotEmpty) ...[
          const Text(
            '警惕项',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(height: 3),
          for (final w in warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $w',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: 5),
        ],
        if (positives.isNotEmpty) ...[
          const Text(
            '优势项',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.safe,
            ),
          ),
          const SizedBox(height: 3),
          for (final p in positives)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $p',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
        if (warnings.isEmpty && positives.isEmpty)
          const Text(
            '暂无要点',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
      ],
    );
  }
}

class _MultiNutritionRow {
  final String label;
  final List<String> values;
  final Set<int> winnerIndices;

  const _MultiNutritionRow({
    required this.label,
    required this.values,
    required this.winnerIndices,
  });
}
