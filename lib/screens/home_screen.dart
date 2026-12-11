import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../data/sample_data.dart';
import '../models/ai_config.dart';
import '../models/compare_record.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../theme/app_theme.dart';
import '../widgets/ingredient_stats_sheet.dart';
import 'additive_wiki_screen.dart';
import 'capture_screen.dart';
import 'compare_screen.dart';
import 'detail_screen.dart';
import 'discover_screen.dart';
import 'health_profile_screen.dart';
import 'settings_screen.dart';

enum _HomeFilter {
  all('全部'),
  compareHistory('PK 记录'),
  favorite('收藏'),
  preferred('优先推荐'),
  general('一般推荐'),
  cautious('酌情选择'),
  avoid('谨慎选择');

  final String label;
  const _HomeFilter(this.label);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ScanRecord> _records = [];
  List<CompareRecord> _compareRecords = [];
  HealthProfile _profile = const HealthProfile();
  AiConfig _aiConfig = AiConfig.defaults;
  _HomeFilter _filter = _HomeFilter.all;
  bool _loading = true;
  bool _compareMode = false;
  final List<String> _selectedCompareIds = [];

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final seeded = await PrefsRepository.instance.hasSeededSample();
    if (!seeded) {
      final existing = await DatabaseHelper.instance.getAllRecords();
      if (existing.isEmpty) {
        await DatabaseHelper.instance
            .insertRecord(SampleData.buildStarterRecord());
      }
      await PrefsRepository.instance.markSampleSeeded();
    }
    await _reload();
  }

  Future<void> _reload() async {
    final results = await Future.wait([
      DatabaseHelper.instance.getAllRecords(),
      DatabaseHelper.instance.getAllCompareRecords(),
      PrefsRepository.instance.loadHealthProfile(),
      PrefsRepository.instance.loadAiConfig(),
    ]);
    if (!mounted) return;
    setState(() {
      _records = results[0] as List<ScanRecord>;
      _compareRecords = results[1] as List<CompareRecord>;
      _profile = results[2] as HealthProfile;
      _aiConfig = results[3] as AiConfig;
      _loading = false;
    });
  }

  List<ScanRecord> get _filteredRecords {
    switch (_filter) {
      case _HomeFilter.all:
      case _HomeFilter.compareHistory:
        return _records;
      case _HomeFilter.favorite:
        return _records.where((r) => r.isFavorite).toList();
      case _HomeFilter.preferred:
        return _records
            .where((r) => r.ratingLevel == RatingLevel.preferred)
            .toList();
      case _HomeFilter.general:
        return _records
            .where((r) => r.ratingLevel == RatingLevel.general)
            .toList();
      case _HomeFilter.cautious:
        return _records
            .where((r) => r.ratingLevel == RatingLevel.cautious)
            .toList();
      case _HomeFilter.avoid:
        return _records
            .where((r) => r.ratingLevel == RatingLevel.avoid)
            .toList();
    }
  }

  void _openStatsSheet(List<IngredientStat> stats) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => IngredientStatsSheet(
        totalScans: _records.length,
        stats: stats,
      ),
    );
  }

  Future<void> _toggleFavorite(ScanRecord record) async {
    final next = !record.isFavorite;
    await DatabaseHelper.instance.setFavorite(record.id, next);
    if (!mounted) return;
    setState(() {
      _records = _records
          .map((r) => r.id == record.id ? r.copyWith(isFavorite: next) : r)
          .toList();
    });
  }

  Future<void> _deleteWithUndo(ScanRecord record) async {
    await DatabaseHelper.instance.deleteRecord(record, deleteFiles: false);
    if (!mounted) return;
    setState(() {
      _records = _records.where((r) => r.id != record.id).toList();
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('已删除「${record.productName}」'),
          duration: const Duration(seconds: 2),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () async {
              await DatabaseHelper.instance.insertRecord(record);
              _reload();
            },
          ),
        ),
      );
  }

  Future<void> _openCapture() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CaptureScreen()),
    );
    _reload();
  }

  Future<void> _openDetail(ScanRecord record) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DetailScreen(record: record)),
    );
    _reload();
  }

  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HealthProfileScreen()),
    );
    _reload();
  }

  void _toggleCompareMode() {
    if (!_compareMode && _records.length < 2) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('至少需要 2 条识别记录才能进行 PK 对比'),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    setState(() {
      _compareMode = !_compareMode;
      _selectedCompareIds.clear();
      if (_compareMode && _filter == _HomeFilter.compareHistory) {
        _filter = _HomeFilter.all;
      }
    });
  }

  static const int _maxCompareCount = 8;

  void _toggleCompareSelection(ScanRecord record) {
    setState(() {
      if (_selectedCompareIds.contains(record.id)) {
        _selectedCompareIds.remove(record.id);
      } else if (_selectedCompareIds.length < _maxCompareCount) {
        _selectedCompareIds.add(record.id);
      } else {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('最多选择 $_maxCompareCount 款商品进行 PK 对比'),
              duration: Duration(seconds: 2),
            ),
          );
      }
    });
  }

  Future<void> _openCompare() async {
    if (_selectedCompareIds.length < 2) return;
    final byId = {for (final r in _records) r.id: r};
    final selected = _selectedCompareIds
        .map((id) => byId[id])
        .whereType<ScanRecord>()
        .toList();
    if (selected.length < 2) return;

    setState(() {
      _compareMode = false;
      _selectedCompareIds.clear();
    });
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompareScreen(records: selected),
      ),
    );
    _reload();
  }

  Future<void> _openSavedCompare(CompareRecord record) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompareScreen.fromSaved(record),
      ),
    );
    _reload();
  }

  Future<void> _deleteCompareWithUndo(CompareRecord record) async {
    await DatabaseHelper.instance.deleteCompareRecord(record.id);
    if (!mounted) return;
    setState(() {
      _compareRecords =
          _compareRecords.where((r) => r.id != record.id).toList();
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('已删除该条 PK 记录'),
          duration: const Duration(seconds: 2),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () async {
              await DatabaseHelper.instance.upsertCompareRecord(record);
              _reload();
            },
          ),
        ),
      );
  }

  Future<void> _openDiscover() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DiscoverScreen()),
    );
  }

  Future<void> _openWiki() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdditiveWikiScreen()),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final keyStats = DatabaseHelper.computeKeyIngredientStats(_records);
    final visible = _filteredRecords;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightSystemUiOverlayStyle,
      child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment(0, -0.35),
            colors: [
              AppColors.headerMintStart,
              AppColors.headerMintEnd,
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hi, ${_profile.nickname}',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () => _openStatsSheet(keyStats),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '已为你识别重点关注成分 ${keyStats.length} 项',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '个人健康档案',
                      onPressed: _openProfile,
                      icon: const Icon(
                        Icons.health_and_safety_outlined,
                        color: AppColors.textPrimary,
                        size: 24,
                      ),
                    ),
                    Stack(
                      children: [
                        IconButton(
                          tooltip: 'AI 模型设置',
                          onPressed: _openSettings,
                          icon: const Icon(
                            Icons.hexagon_outlined,
                            color: AppColors.textPrimary,
                            size: 24,
                          ),
                        ),
                        if (!_aiConfig.isConfigured)
                          Positioned(
                            right: 10,
                            top: 10,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppColors.caution,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Compare Mode Selection Banner OR Compact Quick Tools Strip
              if (_compareMode)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.compare_arrows_rounded,
                          size: 19,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '选择 2~$_maxCompareCount 款商品 PK（已选 ${_selectedCompareIds.length}/$_maxCompareCount）',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _toggleCompareMode,
                          child: const Text(
                            '取消',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: _QuickToolButton(
                          icon: Icons.compare_arrows_rounded,
                          label: '商品 PK',
                          onTap: _toggleCompareMode,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickToolButton(
                          icon: Icons.leaderboard_outlined,
                          label: '发现榜单',
                          onTap: _openDiscover,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickToolButton(
                          icon: Icons.menu_book_outlined,
                          label: '添加剂速查',
                          onTap: _openWiki,
                        ),
                      ),
                    ],
                  ),
                ),

              // Compact Setup Banner when API key is not configured
              if (!_aiConfig.isConfigured)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _openSettings,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: AppColors.primary,
                            size: 22,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '配置你的 AI 视觉模型 API',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '支持 DeepSeek / Gemini / OpenAI / 通义千问 / 豆包，配好即拍即查',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Filter Chips
              SizedBox(
                height: 44,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: _HomeFilter.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) {
                    final item = _HomeFilter.values[index];
                    final selected = _filter == item;
                    return ChoiceChip(
                      showCheckmark: false,
                      selected: selected,
                      selectedColor: AppColors.fabDark,
                      backgroundColor: AppColors.surface,
                      side: BorderSide(
                        color: selected ? AppColors.fabDark : AppColors.border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      label: Text(
                        item == _HomeFilter.compareHistory &&
                                _compareRecords.isNotEmpty
                            ? '${item.label} (${_compareRecords.length})'
                            : item.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color:
                              selected ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                      onSelected: (_) => setState(() {
                        _filter = item;
                        if (item == _HomeFilter.compareHistory &&
                            _compareMode) {
                          _compareMode = false;
                          _selectedCompareIds.clear();
                        }
                      }),
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // History List (Scan Records or PK Compare History)
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : (_filter == _HomeFilter.compareHistory && !_compareMode)
                        ? (_compareRecords.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.compare_arrows_rounded,
                                        size: 48,
                                        color: AppColors.textMuted,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        '暂无商品 PK 对比记录',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      FilledButton.tonalIcon(
                                        onPressed: _toggleCompareMode,
                                        icon: const Icon(
                                          Icons.compare_arrows_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('选择 2 款商品开始 PK'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _reload,
                                child: ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 4, 16, 112),
                                  itemCount: _compareRecords.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (_, index) {
                                    final item = _compareRecords[index];
                                    return Dismissible(
                                      key: ValueKey(item.id),
                                      direction: DismissDirection.endToStart,
                                      background: Container(
                                        alignment: Alignment.centerRight,
                                        padding:
                                            const EdgeInsets.only(right: 22),
                                        decoration: BoxDecoration(
                                          color: AppColors.danger,
                                          borderRadius:
                                              BorderRadius.circular(18),
                                        ),
                                        child: const Text(
                                          '删除',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      onDismissed: (_) =>
                                          _deleteCompareWithUndo(item),
                                      child: _CompareHistoryCard(
                                        record: item,
                                        onTap: () => _openSavedCompare(item),
                                      ),
                                    );
                                  },
                                ),
                              ))
                        : visible.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.eco_outlined,
                                    size: 48,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _filter == _HomeFilter.all
                                        ? '点击下方相机按钮，拍一张配料表吧'
                                        : '「${_filter.label}」下暂无记录',
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _reload,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                              itemCount: visible.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (_, index) {
                                final record = visible[index];
                                final compareIdx =
                                    _selectedCompareIds.indexOf(record.id);
                                final card = _RecordCard(
                                  record: record,
                                  compareMode: _compareMode,
                                  compareLabel: compareIdx >= 0
                                      ? CompareRecord.labelForIndex(compareIdx)
                                      : null,
                                  onTap: _compareMode
                                      ? () => _toggleCompareSelection(record)
                                      : () => _openDetail(record),
                                  onFavoriteTap: () => _toggleFavorite(record),
                                );
                                if (_compareMode) return card;
                                return Dismissible(
                                  key: ValueKey(record.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 22),
                                    decoration: BoxDecoration(
                                      color: AppColors.danger,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Text(
                                      '删除',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  onDismissed: (_) => _deleteWithUndo(record),
                                  child: card,
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _compareMode
          ? FloatingActionButton.extended(
              onPressed:
                  _selectedCompareIds.length >= 2 ? _openCompare : null,
              backgroundColor: _selectedCompareIds.length >= 2
                  ? AppColors.primary
                  : AppColors.textMuted,
              foregroundColor: Colors.white,
              elevation: 4,
              icon: const Icon(Icons.compare_arrows_rounded),
              label: Text(
                _selectedCompareIds.length >= 2
                    ? '开始 PK 对比（${_selectedCompareIds.length} 款）'
                    : '至少选 2 款（${_selectedCompareIds.length}/$_maxCompareCount）',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : SizedBox(
              width: 68,
              height: 68,
              child: FloatingActionButton(
                onPressed: _openCapture,
                backgroundColor: AppColors.fabDark,
                foregroundColor: Colors.white,
                elevation: 6,
                shape: const CircleBorder(),
                child: const Icon(Icons.camera_alt_rounded, size: 30),
              ),
            ),
      ),
    );
  }
}

class _QuickToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: AppColors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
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
        ),
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  final ScanRecord record;
  final bool compareMode;
  final String? compareLabel;
  final VoidCallback onTap;
  final VoidCallback onFavoriteTap;

  const _RecordCard({
    required this.record,
    this.compareMode = false,
    this.compareLabel,
    required this.onTap,
    required this.onFavoriteTap,
  });

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final mm = dt.month.toString();
    final dd = dt.day.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    if (dt.year == now.year) {
      return '$mm月$dd日 $hh:$min';
    }
    return '${dt.year}年$mm月$dd日 $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final firstValidPhoto = record.imagePaths.cast<String?>().firstWhere(
          (p) => p != null && File(p).existsSync(),
          orElse: () => null,
        );

    final selectedForCompare = compareLabel != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: selectedForCompare
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.primary, width: 1.8),
            )
          : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: firstValidPhoto != null
                    ? Image.file(
                        File(firstValidPhoto),
                        width: 86,
                        height: 86,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 86,
                        height: 86,
                        color: AppColors.primarySoft,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.eco_rounded,
                              size: 30,
                              color: AppColors.primary,
                            ),
                            SizedBox(height: 4),
                            Text(
                              '示例',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            record.productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (compareMode)
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedForCompare
                                  ? AppColors.primary
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selectedForCompare
                                    ? AppColors.primary
                                    : AppColors.textMuted,
                                width: 1.6,
                              ),
                            ),
                            child: selectedForCompare
                                ? Text(
                                    compareLabel!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  )
                                : null,
                          )
                        else
                          GestureDetector(
                            onTap: onFavoriteTap,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                record.isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                size: 20,
                                color: record.isFavorite
                                    ? AppColors.danger
                                    : AppColors.textMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          record.ratingLevel.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: record.ratingLevel.color,
                          ),
                        ),
                        const Text(
                          ' · ',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${record.score} 分',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      record.oneLineSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDate(record.createdAt),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareHistoryCard extends StatelessWidget {
  final CompareRecord record;
  final VoidCallback onTap;

  const _CompareHistoryCard({
    required this.record,
    required this.onTap,
  });

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final mm = dt.month.toString();
    final dd = dt.day.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    if (dt.year == now.year) {
      return '$mm月$dd日 $hh:$min';
    }
    return '${dt.year}年$mm月$dd日 $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final items = record.records;
    final maxScore =
        items.map((e) => e.score).reduce((a, b) => a > b ? a : b);
    final minScore =
        items.map((e) => e.score).reduce((a, b) => a < b ? a : b);
    final hasLeader = maxScore > minScore;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (items.length == 2)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _CompareMiniSide(
                        label: 'A',
                        record: items[0],
                        isWinner: hasLeader && items[0].score == maxScore,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 14,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Text(
                          'VS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _CompareMiniSide(
                        label: 'B',
                        record: items[1],
                        isWinner: hasLeader && items[1].score == maxScore,
                      ),
                    ),
                  ],
                )
              else
                Column(
                  children: [
                    for (var rowStart = 0;
                        rowStart < items.length;
                        rowStart += 2) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _CompareMiniSide(
                              label: CompareRecord.labelForIndex(rowStart),
                              record: items[rowStart],
                              isWinner: hasLeader &&
                                  items[rowStart].score == maxScore,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (rowStart + 1 < items.length)
                            Expanded(
                              child: _CompareMiniSide(
                                label:
                                    CompareRecord.labelForIndex(rowStart + 1),
                                record: items[rowStart + 1],
                                isWinner: hasLeader &&
                                    items[rowStart + 1].score == maxScore,
                              ),
                            )
                          else
                            const Expanded(child: SizedBox.shrink()),
                        ],
                      ),
                      if (rowStart + 2 < items.length)
                        const SizedBox(height: 8),
                    ],
                  ],
                ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${items.length} 款 PK · ${_formatDate(record.updatedAt)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  if (record.aiVerdict.trim().isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 12,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '含 AI 裁判结论',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareMiniSide extends StatelessWidget {
  final String label;
  final ScanRecord record;
  final bool isWinner;

  const _CompareMiniSide({
    required this.label,
    required this.record,
    required this.isWinner,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isWinner ? AppColors.safeBg.withValues(alpha: 0.45) : AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: isWinner
            ? Border.all(color: AppColors.safe.withValues(alpha: 0.4))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '商品 $label',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
              const Spacer(),
              if (isWinner)
                const Text(
                  '领先',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.safe,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            record.productName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '${record.score} 分',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  record.ratingLevel.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: record.ratingLevel.color,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
