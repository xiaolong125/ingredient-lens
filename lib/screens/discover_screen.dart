import 'package:flutter/material.dart';

import '../data/prefs_repository.dart';
import '../models/community_report.dart';
import '../services/community_service.dart';
import '../theme/app_theme.dart';
import 'detail_screen.dart';

enum _LeaderboardTab {
  red('red', '红榜推荐'),
  black('black', '避雷黑榜'),
  latest('latest', '最新分享'),
  hot('hot', '高赞热门');

  final String id;
  final String label;
  const _LeaderboardTab(this.id, this.label);
}

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _searchCtrl = TextEditingController();
  String _serverUrl = '';
  String _deviceId = '';
  _LeaderboardTab _tab = _LeaderboardTab.red;
  String _selectedCategory = '全部';
  String _searchQuery = '';

  List<CommunityReport> _items = [];
  List<String> _categories = [];
  final Map<String, CommunityLeaderboardPage> _cache = {};
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  String get _cacheKey => '${_tab.id}|$_selectedCategory|$_searchQuery';

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final results = await Future.wait([
      PrefsRepository.instance.loadCommunityServerUrl(),
      PrefsRepository.instance.getOrCreateAnonymousDeviceId(),
    ]);
    if (!mounted) return;
    setState(() {
      _serverUrl = results[0];
      _deviceId = results[1];
    });
    if (_serverUrl.isNotEmpty) {
      await _loadLeaderboard();
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadLeaderboard({bool forceSpinner = false}) async {
    if (_serverUrl.isEmpty) {
      setState(() {
        _items = [];
        _loading = false;
        _refreshing = false;
        _error = null;
      });
      return;
    }

    final key = _cacheKey;
    final cached = _cache[key];
    if (cached != null && !forceSpinner) {
      setState(() {
        _items = cached.items;
        if (cached.categories.isNotEmpty) {
          _categories = cached.categories;
        }
        _loading = false;
        _refreshing = true;
        _error = null;
      });
    } else {
      setState(() {
        _loading = true;
        _refreshing = false;
        _error = null;
      });
    }

    try {
      final page = await CommunityService.instance.fetchLeaderboard(
        baseUrl: _serverUrl,
        tab: _tab.id,
        category: _selectedCategory,
        query: _searchQuery,
        deviceId: _deviceId,
      );
      _cache[key] = page;
      if (!mounted || _cacheKey != key) return;
      setState(() {
        _items = page.items;
        _categories = page.categories;
        _loading = false;
        _refreshing = false;
      });
    } catch (e) {
      if (!mounted || _cacheKey != key) return;
      setState(() {
        if (cached == null) {
          _error = e.toString();
        }
        _loading = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _toggleUpvote(CommunityReport item) async {
    if (_serverUrl.isEmpty) return;
    try {
      final res = await CommunityService.instance.toggleUpvote(
        baseUrl: _serverUrl,
        reportId: item.id,
        deviceId: _deviceId,
      );
      if (!mounted) return;
      setState(() {
        _items = _items
            .map(
              (r) => r.id == item.id
                  ? r.copyWith(upvotes: res.upvotes, upvoted: res.upvoted)
                  : r,
            )
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _openServerConfigDialog() async {
    final updated = await showCommunityServerDialog(
      context,
      initialUrl: _serverUrl,
    );
    if (updated != null && mounted) {
      _cache.clear();
      setState(() => _serverUrl = updated);
      await _loadLeaderboard(forceSpinner: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allCategories = ['全部', ..._categories];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('发现榜单'),
        actions: [
          IconButton(
            tooltip: '社区服务器设置',
            onPressed: _openServerConfigDialog,
            icon: Icon(
              Icons.dns_outlined,
              color: _serverUrl.isNotEmpty
                  ? AppColors.primary
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ),
      body: _serverUrl.isEmpty
          ? _buildSetupPlaceholder()
          : Column(
              children: [
                // Search Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) {
                      setState(() => _searchQuery = v.trim());
                      _loadLeaderboard();
                    },
                    onChanged: (v) {
                      if (v.trim().isEmpty && _searchQuery.isNotEmpty) {
                        setState(() => _searchQuery = '');
                        _loadLeaderboard();
                      }
                    },
                    decoration: InputDecoration(
                      hintText: '搜商品或配料（社区已有报告可直接 0 Token 查看）',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.textMuted,
                      ),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                                _loadLeaderboard();
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            )
                          : IconButton(
                              onPressed: () {
                                FocusScope.of(context).unfocus();
                                setState(
                                  () => _searchQuery = _searchCtrl.text.trim(),
                                );
                                _loadLeaderboard();
                              },
                              icon: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: AppColors.primary,
                              ),
                            ),
                    ),
                  ),
                ),

                // Leaderboard Tabs
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: _LeaderboardTab.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) {
                      final tab = _LeaderboardTab.values[index];
                      final selected = _tab == tab;
                      return ChoiceChip(
                        showCheckmark: false,
                        selected: selected,
                        selectedColor: AppColors.fabDark,
                        backgroundColor: AppColors.surface,
                        side: BorderSide(
                          color:
                              selected ? AppColors.fabDark : AppColors.border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        label: Text(
                          tab.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                        ),
                        onSelected: (_) {
                          if (_tab == tab) return;
                          setState(() => _tab = tab);
                          _loadLeaderboard();
                        },
                      );
                    },
                  ),
                ),

                // Category Chips
                if (allCategories.length > 1) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: allCategories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, index) {
                        final cat = allCategories[index];
                        final selected = _selectedCategory == cat;
                        return GestureDetector(
                          onTap: () {
                            if (_selectedCategory == cat) return;
                            setState(() => _selectedCategory = cat);
                            _loadLeaderboard();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primarySoft
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 8),
                if (_refreshing)
                  const LinearProgressIndicator(
                    minHeight: 2,
                    color: AppColors.primary,
                    backgroundColor: Colors.transparent,
                  ),

                // Leaderboard List
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.cloud_off_rounded,
                                      size: 44,
                                      color: AppColors.textMuted,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _error!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        OutlinedButton(
                                          onPressed: _openServerConfigDialog,
                                          child: const Text('修改服务器'),
                                        ),
                                        const SizedBox(width: 10),
                                        FilledButton(
                                          onPressed: _loadLeaderboard,
                                          child: const Text('重试'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _items.isEmpty
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(32),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.leaderboard_outlined,
                                          size: 46,
                                          color: AppColors.textMuted,
                                        ),
                                        SizedBox(height: 10),
                                        Text(
                                          '榜单暂时还没有商品记录',
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        SizedBox(height: 6),
                                        Text(
                                          '在任意商品详情页点击「匿名分享到社区榜单」即可贡献第一条',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : RefreshIndicator(
                                  onRefresh: _loadLeaderboard,
                                  child: ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      4,
                                      16,
                                      32,
                                    ),
                                    itemCount: _items.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (_, index) {
                                      final item = _items[index];
                                      final showRank =
                                          _tab != _LeaderboardTab.latest;
                                      return _CommunityReportCard(
                                        rank: showRank ? index + 1 : null,
                                        report: item,
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => DetailScreen(
                                              record: item.toScanRecord(),
                                              readOnlyCommunity: true,
                                            ),
                                          ),
                                        ),
                                        onUpvote: () => _toggleUpvote(item),
                                      );
                                    },
                                  ),
                                ),
                ),
              ],
            ),
    );
  }

  Widget _buildSetupPlaceholder() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.leaderboard_rounded,
                    size: 30,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '连接你的社区榜单服务器',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '配置你部署在 VPS 上的配料镜 Go 后端地址，即可浏览红黑榜、按商品名搜同款（0 Token 查看），并将识别结果匿名分享到榜单。\n\n不配置也不影响任何本地功能。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openServerConfigDialog,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: const Text(
                      '配置 VPS 服务器地址',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunityReportCard extends StatelessWidget {
  final int? rank;
  final CommunityReport report;
  final VoidCallback onTap;
  final VoidCallback onUpvote;

  const _CommunityReportCard({
    this.rank,
    required this.report,
    required this.onTap,
    required this.onUpvote,
  });

  Color _rankColor(int r) {
    if (r == 1) return const Color(0xFFD99A1E);
    if (r == 2) return const Color(0xFF7B8794);
    if (r == 3) return const Color(0xFFB86B35);
    return AppColors.textMuted;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (rank != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rank! <= 3
                        ? _rankColor(rank!).withValues(alpha: 0.14)
                        : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '#$rank',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _rankColor(rank!),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            report.productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: report.ratingLevel.backgroundColor,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '${report.score} 分 · ${report.ratingLevel.label}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: report.ratingLevel.color,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      report.oneLineSummary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            report.category,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: onUpvote,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: report.upvoted
                                  ? AppColors.primarySoft
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(9),
                              border: report.upvoted
                                  ? Border.all(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.4),
                                    )
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  report.upvoted
                                      ? Icons.thumb_up_rounded
                                      : Icons.thumb_up_outlined,
                                  size: 13.5,
                                  color: report.upvoted
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${report.upvotes}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: report.upvoted
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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

/// Reusable dialog to configure and test the user's self-hosted Go community server URL.
Future<String?> showCommunityServerDialog(
  BuildContext context, {
  String initialUrl = '',
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _CommunityServerConfigDialog(initialUrl: initialUrl),
  );
}

class _CommunityServerConfigDialog extends StatefulWidget {
  final String initialUrl;

  const _CommunityServerConfigDialog({required this.initialUrl});

  @override
  State<_CommunityServerConfigDialog> createState() =>
      _CommunityServerConfigDialogState();
}

class _CommunityServerConfigDialogState
    extends State<_CommunityServerConfigDialog> {
  late final TextEditingController _ctrl;
  bool _testing = false;
  String? _statusMsg;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _statusMsg = null;
    });
    final res = await CommunityService.instance.testServer(_ctrl.text.trim());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _statusOk = res.ok;
      _statusMsg = res.message;
    });
  }

  Future<void> _save() async {
    final url = _ctrl.text.trim();
    await PrefsRepository.instance.saveCommunityServerUrl(url);
    if (!mounted) return;
    Navigator.of(context).pop(url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('社区榜单服务器设置'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '填写你部署的 Go 后端地址（留空则关闭社区功能）：',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://lens.yourdomain.com',
            ),
          ),
          if (_statusMsg != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: _statusOk ? AppColors.safeBg : AppColors.dangerBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _statusMsg!,
                style: TextStyle(
                  fontSize: 12,
                  color: _statusOk ? AppColors.safe : AppColors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _testing ? null : _test,
          child: Text(_testing ? '测试中…' : '测试连接'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
