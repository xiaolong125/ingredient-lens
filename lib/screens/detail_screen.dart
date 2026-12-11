import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../services/community_service.dart';
import '../services/nutrition_helper.dart';
import '../services/share_service.dart';
import '../theme/app_theme.dart';
import '../widgets/allergen_grid.dart';
import '../widgets/nutrition_card.dart';
import '../widgets/score_bar.dart';
import 'ai_chat_screen.dart';
import 'correction_screen.dart';
import 'discover_screen.dart';
import 'health_profile_screen.dart';

class DetailScreen extends StatefulWidget {
  final ScanRecord record;
  final bool readOnlyCommunity;

  const DetailScreen({
    super.key,
    required this.record,
    this.readOnlyCommunity = false,
  });

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late ScanRecord _record;
  HealthProfile _profile = const HealthProfile();
  int _selectedTab = 0; // 0 = 要点速览, 1 = 个体化建议
  bool _showRecognizedSource = true;
  bool _sharing = false;
  bool _submittingCommunity = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await PrefsRepository.instance.loadHealthProfile();
    if (mounted) {
      setState(() => _profile = profile);
    }
  }

  Future<void> _shareReport(
    List<String> matchedAllergens,
    List<String> matchedAvoid,
  ) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await ShareService.instance.shareReportImage(
        context: context,
        record: _record,
        matchedAllergens: matchedAllergens,
        matchedAvoid: matchedAvoid,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('生成分享卡片失败：$e'),
            duration: const Duration(seconds: 2),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  Future<void> _openCorrection() async {
    final updated = await Navigator.push<ScanRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => CorrectionScreen(record: _record),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _record = updated;
        _dirty = true;
      });
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('已按修正内容重新分析并更新报告'),
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _submitToCommunity() async {
    if (_submittingCommunity || widget.readOnlyCommunity) return;

    var serverUrl = await PrefsRepository.instance.loadCommunityServerUrl();
    if (!mounted) return;
    if (serverUrl.isEmpty) {
      final configured = await showCommunityServerDialog(context);
      if (configured == null || configured.trim().isEmpty || !mounted) return;
      serverUrl = configured.trim();
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('匿名分享到社区榜单？'),
        content: Text(
          '将匿名上传「${_record.productName}」的评分、配料与营养成分数据到社区榜单。\n\n'
          '隐私保护：不会上传你的个人健康档案、API Key 或实拍原图。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认匿名分享'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _submittingCommunity = true);
    try {
      final deviceId =
          await PrefsRepository.instance.getOrCreateAnonymousDeviceId();
      await CommunityService.instance.submitReport(
        baseUrl: serverUrl,
        record: _record,
        deviceId: deviceId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('已匿名分享到社区榜单，感谢贡献！'),
            duration: Duration(seconds: 2),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            duration: const Duration(seconds: 3),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _submittingCommunity = false);
      }
    }
  }

  Future<void> _toggleFavorite() async {
    final next = !_record.isFavorite;
    await DatabaseHelper.instance.setFavorite(_record.id, next);
    if (!mounted) return;
    setState(() {
      _record = _record.copyWith(isFavorite: next);
      _dirty = true;
    });
  }

  Future<void> _renameProduct() async {
    final ctrl = TextEditingController(text: _record.productName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改产品名称'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入产品名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (newName == null || newName.isEmpty || newName == _record.productName) {
      return;
    }
    final updated = _record.copyWith(productName: newName);
    await DatabaseHelper.instance.updateRecord(updated);
    if (!mounted) return;
    setState(() {
      _record = updated;
      _dirty = true;
    });
  }

  Future<void> _deleteRecord() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条记录？'),
        content: Text('确定删除「${_record.productName}」及其追问记录吗？'),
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
    await DatabaseHelper.instance.deleteRecord(_record, deleteFiles: true);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  void _openPhotoViewer(int initialIndex) {
    final validPaths =
        _record.imagePaths.where((p) => File(p).existsSync()).toList();
    if (validPaths.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _PhotoGalleryScreen(
          imagePaths: validPaths,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  void _showAllIngredientsSheet(List<String> matchedAvoid) {
    final items = List<IngredientItem>.from(_record.analysis.ingredients);
    items.sort((a, b) {
      final aHit = _matchesAvoid(a, matchedAvoid) ? 1 : 0;
      final bHit = _matchesAvoid(b, matchedAvoid) ? 1 : 0;
      if (aHit != bHit) return bHit.compareTo(aHit);
      const order = {'high': 3, 'medium': 2, 'low': 1, 'safe': 0};
      return (order[b.riskLevel] ?? 0).compareTo(order[a.riskLevel] ?? 0);
    });

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Row(
                  children: [
                    Text(
                      '全部成分拆解（${items.length} 种）',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.border),
              Expanded(
                child: ListView.separated(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final item = items[index];
                    final hitAvoid = _matchesAvoid(item, matchedAvoid);
                    final riskColor = hitAvoid
                        ? AppColors.danger
                        : NutritionHelper.riskTextColor(item.riskLevel);
                    final riskBg = hitAvoid
                        ? AppColors.dangerBg
                        : NutritionHelper.riskBgColor(item.riskLevel);

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: hitAvoid
                            ? AppColors.dangerBg.withValues(alpha: 0.5)
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: hitAvoid
                            ? Border.all(
                                color: AppColors.danger.withValues(alpha: 0.45),
                              )
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: riskBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  hitAvoid
                                      ? '命中避雷'
                                      : NutritionHelper.riskLabel(
                                          item.riskLevel,
                                        ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: riskColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.category,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                          if (item.explanation.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              item.explanation,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.45,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _matchesAvoid(IngredientItem item, List<String> matchedAvoid) {
    for (final avoid in matchedAvoid) {
      final t = avoid.toLowerCase();
      if (item.name.toLowerCase().contains(t)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _record.analysis;
    final matchedAllergens =
        NutritionHelper.findMatchedAllergens(analysis, _profile);
    final matchedAvoid =
        NutritionHelper.findMatchedAvoidList(analysis, _profile);
    final hasPersonalAlert =
        matchedAllergens.isNotEmpty || matchedAvoid.isNotEmpty;
    final validPhotos =
        _record.imagePaths.where((p) => File(p).existsSync()).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_dirty);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            onPressed: () => Navigator.of(context).pop(_dirty),
          ),
          titleSpacing: 0,
          title: Row(
            children: [
              Flexible(
                child: Text(
                  _record.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!widget.readOnlyCommunity)
                IconButton(
                  tooltip: '编辑名称',
                  onPressed: _renameProduct,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '分享卡片图',
              onPressed: _sharing
                  ? null
                  : () => _shareReport(matchedAllergens, matchedAvoid),
              icon: _sharing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share_outlined),
            ),
            if (!widget.readOnlyCommunity) ...[
              IconButton(
                tooltip: _record.isFavorite ? '取消收藏' : '收藏',
                onPressed: _toggleFavorite,
                icon: Icon(
                  _record.isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: _record.isFavorite
                      ? AppColors.danger
                      : AppColors.textPrimary,
                ),
              ),
              IconButton(
                tooltip: '删除记录',
                onPressed: _deleteRecord,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
          children: [
            // Hero Score Section
            Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${analysis.score}',
                              style: const TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              '分',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          analysis.ratingLevel.label,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: analysis.ratingLevel.color,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: 175,
                          child: ScoreBar(score: analysis.score),
                        ),
                        if (analysis.peerComparison.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            analysis.peerComparison,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: validPhotos.isNotEmpty
                        ? () => _openPhotoViewer(0)
                        : null,
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: validPhotos.isNotEmpty
                              ? Image.file(
                                  File(validPhotos.first),
                                  width: 112,
                                  height: 112,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  width: 112,
                                  height: 112,
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.eco_rounded,
                                        size: 36,
                                        color: AppColors.primary,
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        '示例商品',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        if (validPhotos.length > 1)
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${validPhotos.length} 张',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Personal Alert Banner if allergen or avoid-list matched
            if (hasPersonalAlert) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.danger,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '个人健康档案命中预警',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.danger,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (matchedAllergens.isNotEmpty)
                            Text(
                              '命中个人过敏原：${matchedAllergens.join("、")}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (matchedAvoid.isNotEmpty)
                            Text(
                              '命中避雷黑名单：${matchedAvoid.join("、")}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.danger,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Segmented Highlights / Personalized Card
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _TabHeaderButton(
                        title: '要点速览',
                        selected: _selectedTab == 0,
                        onTap: () => setState(() => _selectedTab = 0),
                      ),
                      _TabHeaderButton(
                        title: '个体化建议',
                        selected: _selectedTab == 1,
                        badgeDot: hasPersonalAlert,
                        onTap: () => setState(() => _selectedTab = 1),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_selectedTab == 0) ...[
                          _HighlightsSection(highlights: analysis.highlights),
                          const SizedBox(height: 16),
                          _RecognizedSourceSection(
                            analysis: analysis,
                            expanded: _showRecognizedSource,
                            hasPhotos: validPhotos.isNotEmpty,
                            onToggle: () => setState(
                              () => _showRecognizedSource =
                                  !_showRecognizedSource,
                            ),
                            onViewPhoto: validPhotos.isNotEmpty
                                ? () => _openPhotoViewer(0)
                                : null,
                            onCorrect: _openCorrection,
                          ),
                        ] else
                          _PersonalizedSection(
                            advice: analysis.personalizedAdvice,
                            profile: _profile,
                            onEditProfile: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const HealthProfileScreen(),
                                ),
                              );
                              _loadProfile();
                            },
                          ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AiChatScreen(record: _record),
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              side: const BorderSide(
                                color: AppColors.primary,
                                width: 1.3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            icon: const Icon(
                              Icons.auto_awesome_outlined,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            label: const Text(
                              '展开讲讲 · AI 追问',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Ingredient Breakdown Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '配料与添加剂拆解',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (analysis.ingredientGroups.isEmpty)
                      Text(
                        analysis.oneLineSummary,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                        ),
                      )
                    else
                      for (var i = 0;
                          i < analysis.ingredientGroups.length;
                          i++) ...[
                        _IngredientGroupRow(
                          group: analysis.ingredientGroups[i],
                          onTap: () => _showAllIngredientsSheet(matchedAvoid),
                        ),
                        if (i != analysis.ingredientGroups.length - 1)
                          const Divider(height: 1, color: AppColors.border),
                      ],
                    if (analysis.ingredients.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () =>
                              _showAllIngredientsSheet(matchedAvoid),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            '详细了解 ${analysis.ingredients.length} 种成分',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Allergens Card
            if (analysis.allergens.isNotEmpty) ...[
              const SizedBox(height: 14),
              AllergenGrid(
                allergens: analysis.allergens,
                personalAllergens: _profile.allergens,
              ),
            ],

            // Nutrition Card
            const SizedBox(height: 14),
            NutritionCard(nutrition: analysis.nutrition),

            // Eating Scenarios Card
            if (analysis.scenarios.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '食用场景指南',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (var i = 0; i < analysis.scenarios.length; i++) ...[
                        Text(
                          analysis.scenarios[i].title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          analysis.scenarios[i].advice,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (i != analysis.scenarios.length - 1)
                          const SizedBox(height: 16),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            if (!widget.readOnlyCommunity) ...[
              const SizedBox(height: 14),
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _submittingCommunity ? null : _submitToCommunity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: _submittingCommunity
                              ? const Padding(
                                  padding: EdgeInsets.all(9),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.leaderboard_outlined,
                                  size: 20,
                                  color: AppColors.primary,
                                ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '匿名分享到社区榜单',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '仅上传商品配料与营养评分，不含个人健康档案与原图',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '免责声明：本分析基于你拍摄的包装信息由 AI 自动生成，仅供个人选购参考，不替代专业医疗或营养建议。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabHeaderButton extends StatelessWidget {
  final String title;
  final bool selected;
  final bool badgeDot;
  final VoidCallback onTap;

  const _TabHeaderButton({
    required this.title,
    required this.selected,
    this.badgeDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          color: selected ? AppColors.surface : AppColors.surfaceSubtle,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
              if (badgeDot) ...[
                const SizedBox(width: 5),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HighlightsSection extends StatelessWidget {
  final Highlights highlights;

  const _HighlightsSection({required this.highlights});

  @override
  Widget build(BuildContext context) {
    final hasAny = highlights.warnings.isNotEmpty ||
        highlights.cautions.isNotEmpty ||
        highlights.positives.isNotEmpty;

    if (!hasAny) {
      return const Text(
        '暂无分项亮点提取，请向下查看详细配料与营养数据。',
        style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (highlights.warnings.isNotEmpty) ...[
          const _SectionPill(
            label: '警惕项',
            color: AppColors.danger,
            bgColor: AppColors.dangerBg,
          ),
          const SizedBox(height: 8),
          ...highlights.warnings.map((e) => _BulletRow(text: e)),
          const SizedBox(height: 14),
        ],
        if (highlights.cautions.isNotEmpty) ...[
          const _SectionPill(
            label: '留意项',
            color: AppColors.general,
            bgColor: AppColors.generalBg,
          ),
          const SizedBox(height: 8),
          ...highlights.cautions.map((e) => _BulletRow(text: e)),
          const SizedBox(height: 14),
        ],
        if (highlights.positives.isNotEmpty) ...[
          const _SectionPill(
            label: '优势项',
            color: AppColors.safe,
            bgColor: AppColors.safeBg,
          ),
          const SizedBox(height: 8),
          ...highlights.positives.map((e) => _BulletRow(text: e)),
        ],
      ],
    );
  }
}

class _RecognizedSourceSection extends StatelessWidget {
  final IngredientAnalysis analysis;
  final bool expanded;
  final bool hasPhotos;
  final VoidCallback onToggle;
  final VoidCallback? onViewPhoto;
  final VoidCallback onCorrect;

  const _RecognizedSourceSection({
    required this.analysis,
    required this.expanded,
    required this.hasPhotos,
    required this.onToggle,
    this.onViewPhoto,
    required this.onCorrect,
  });

  @override
  Widget build(BuildContext context) {
    final ingredientsText = analysis.displayRawIngredientsText;
    final nutritionRows = analysis.displayRawNutritionRows;
    final isIngredientsFallback =
        analysis.rawIngredientsText.trim().isEmpty && ingredientsText.isNotEmpty;
    final isNutritionFallback =
        analysis.rawNutritionRows.isEmpty && nutritionRows.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(14),
              bottom: Radius.circular(expanded ? 0 : 14),
            ),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
              child: Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    size: 17,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text(
                      '识别原文核对',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (hasPhotos && onViewPhoto != null) ...[
                    GestureDetector(
                      onTap: onViewPhoto,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '看原图',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  GestureDetector(
                    onTap: onCorrect,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Text(
                        '纠错重算',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '以下为 AI 从照片识别的配料表与营养成分表，建议对照包装核验，避免识别误差。',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text(
                        '识别到的配料表',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (isIngredientsFallback) ...[
                        const SizedBox(width: 6),
                        const Text(
                          '按成分汇总',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ingredientsText.isNotEmpty
                        ? SelectableText(
                            ingredientsText,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.55,
                              color: AppColors.textPrimary,
                            ),
                          )
                        : const Text(
                            '未在照片中识别到配料表原文',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        '识别到的营养成分表',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (isNutritionFallback) ...[
                        const SizedBox(width: 6),
                        const Text(
                          '按解析汇总',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (analysis.nutrition.basis.isNotEmpty)
                        Text(
                          analysis.nutrition.basis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: nutritionRows.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: Text(
                              '未在照片中识别到营养成分表',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              Container(
                                color: AppColors.surfaceSubtle
                                    .withValues(alpha: 0.7),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                child: const Row(
                                  children: [
                                    Expanded(
                                      flex: 4,
                                      child: Text(
                                        '项目',
                                        style: TextStyle(
                                          fontSize: 11.5,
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
                                          fontSize: 11.5,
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
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              for (var i = 0; i < nutritionRows.length; i++) ...[
                                const Divider(
                                  height: 1,
                                  color: AppColors.border,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          nutritionRows[i].name,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          nutritionRows[i].value.isEmpty
                                              ? '-'
                                              : nutritionRows[i].value,
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12.5,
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
                                          nutritionRows[i].nrv.isEmpty
                                              ? '-'
                                              : nutritionRows[i].nrv,
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12,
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
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PersonalizedSection extends StatelessWidget {
  final PersonalizedAdvice advice;
  final HealthProfile profile;
  final VoidCallback onEditProfile;

  const _PersonalizedSection({
    required this.advice,
    required this.profile,
    required this.onEditProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (advice.verdict.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              advice.verdict,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        ...advice.tips.map((tip) => _BulletRow(text: tip)),
        const SizedBox(height: 10),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onEditProfile,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.tune_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    profile.isEmpty
                        ? '完善你的个人健康档案（控糖/控盐/过敏原），获得更精准建议 ›'
                        : '当前档案：${profile.goals.isEmpty ? "已配置过敏原/忌口" : profile.goals.take(3).join(" · ")}（点此调整）',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color bgColor;

  const _SectionPill({
    required this.label,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  final String text;

  const _BulletRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 7),
            child: Icon(Icons.circle, size: 5.5, color: AppColors.textPrimary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14.5,
                height: 1.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IngredientGroupRow extends StatelessWidget {
  final IngredientGroup group;
  final VoidCallback onTap;

  const _IngredientGroupRow({
    required this.group,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = NutritionHelper.riskTextColor(group.riskLevel);
    final bgColor = NutritionHelper.riskBgColor(group.riskLevel);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(
                group.riskLevel == 'high'
                    ? Icons.priority_high_rounded
                    : group.riskLevel == 'medium'
                        ? Icons.info_outline_rounded
                        : Icons.science_outlined,
                size: 18,
                color: textColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (group.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      group.subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${group.count} 项',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoGalleryScreen extends StatefulWidget {
  final List<String> imagePaths;
  final int initialIndex;

  const _PhotoGalleryScreen({
    required this.imagePaths,
    required this.initialIndex,
  });

  @override
  State<_PhotoGalleryScreen> createState() => _PhotoGalleryScreenState();
}

class _PhotoGalleryScreenState extends State<_PhotoGalleryScreen> {
  late PageController _controller;
  late int _current;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _controller = PageController(initialPage: _current);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveCurrentImage() async {
    if (_saving ||
        _current < 0 ||
        _current >= widget.imagePaths.length) {
      return;
    }
    setState(() => _saving = true);
    try {
      await Gal.putImage(widget.imagePaths[_current]);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('已保存到相册'),
            duration: Duration(seconds: 2),
          ),
        );
    } on GalException catch (e) {
      if (!mounted) return;
      final msg = e.type == GalExceptionType.permissionDenied
          ? '未获得相册权限，请在系统设置中开启后重试'
          : '保存失败：${e.type.message}';
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            duration: const Duration(seconds: 2),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('保存失败：$e'),
            duration: const Duration(seconds: 2),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text(
          '${_current + 1} / ${widget.imagePaths.length}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '保存到相册',
            onPressed: _saving ? null : _saveCurrentImage,
            color: Colors.white,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, size: 22),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.imagePaths.length,
        onPageChanged: (i) => setState(() => _current = i),
        itemBuilder: (_, index) {
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child: Image.file(
                File(widget.imagePaths[index]),
                fit: BoxFit.contain,
              ),
            ),
          );
        },
      ),
    );
  }
}
