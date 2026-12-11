import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../data/sample_data.dart';
import '../models/ai_config.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../theme/app_theme.dart';
import '../widgets/ingredient_stats_sheet.dart';
import 'capture_screen.dart';
import 'detail_screen.dart';
import 'health_profile_screen.dart';
import 'settings_screen.dart';

enum _HomeFilter {
  all('全部'),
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
  HealthProfile _profile = const HealthProfile();
  AiConfig _aiConfig = AiConfig.defaults;
  _HomeFilter _filter = _HomeFilter.all;
  bool _loading = true;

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
      PrefsRepository.instance.loadHealthProfile(),
      PrefsRepository.instance.loadAiConfig(),
    ]);
    if (!mounted) return;
    setState(() {
      _records = results[0] as List<ScanRecord>;
      _profile = results[1] as HealthProfile;
      _aiConfig = results[2] as AiConfig;
      _loading = false;
    });
  }

  List<ScanRecord> get _filteredRecords {
    switch (_filter) {
      case _HomeFilter.all:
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
                        item.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color:
                              selected ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                      onSelected: (_) => setState(() => _filter = item),
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // History List
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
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
                                  child: _RecordCard(
                                    record: record,
                                    onTap: () => _openDetail(record),
                                    onFavoriteTap: () =>
                                        _toggleFavorite(record),
                                  ),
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
      floatingActionButton: SizedBox(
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

class _RecordCard extends StatelessWidget {
  final ScanRecord record;
  final VoidCallback onTap;
  final VoidCallback onFavoriteTap;

  const _RecordCard({
    required this.record,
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

    return Card(
      clipBehavior: Clip.antiAlias,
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
