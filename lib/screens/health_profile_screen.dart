import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prefs_repository.dart';
import '../models/health_profile.dart';
import '../theme/app_theme.dart';

class HealthProfileScreen extends StatefulWidget {
  const HealthProfileScreen({super.key});

  @override
  State<HealthProfileScreen> createState() => _HealthProfileScreenState();
}

class _HealthProfileScreenState extends State<HealthProfileScreen>
    with SingleTickerProviderStateMixin {
  final _nicknameCtrl = TextEditingController();
  final _customAllergenCtrl = TextEditingController();
  final _customAvoidCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final Set<String> _goals = {};
  final Set<String> _allergens = {};
  final Set<String> _customAllergens = {};
  final Set<String> _hiddenPresetAllergens = {};
  final Set<String> _avoidIngredients = {};
  final Set<String> _customAvoidIngredients = {};
  final Set<String> _hiddenPresetAvoidIngredients = {};
  bool _loading = true;
  bool _editingAllergens = false;
  bool _editingAvoid = false;
  late final AnimationController _jiggleCtrl;

  @override
  void initState() {
    super.initState();
    _jiggleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 135),
    );
    _load();
  }

  List<String> get _allAllergenChoices => {
        ...HealthProfile.presetAllergens
            .where((e) => !_hiddenPresetAllergens.contains(e)),
        ..._customAllergens,
        ..._allergens,
      }.toList();

  List<String> get _allAvoidChoices => {
        ...HealthProfile.presetAvoidIngredients
            .where((e) => !_hiddenPresetAvoidIngredients.contains(e)),
        ..._customAvoidIngredients,
        ..._avoidIngredients,
      }.toList();

  void _syncJiggleAnimation() {
    if (_editingAllergens || _editingAvoid) {
      if (!_jiggleCtrl.isAnimating) {
        _jiggleCtrl.repeat(reverse: true);
      }
    } else {
      if (_jiggleCtrl.isAnimating) {
        _jiggleCtrl.stop();
      }
      _jiggleCtrl.value = 0.5;
    }
  }

  void _setEditingAllergens(bool editing) {
    if (editing && _allAllergenChoices.isEmpty) return;
    if (editing) HapticFeedback.mediumImpact();
    setState(() => _editingAllergens = editing);
    _syncJiggleAnimation();
  }

  void _setEditingAvoid(bool editing) {
    if (editing && _allAvoidChoices.isEmpty) return;
    if (editing) HapticFeedback.mediumImpact();
    setState(() => _editingAvoid = editing);
    _syncJiggleAnimation();
  }

  Future<void> _load() async {
    final profile = await PrefsRepository.instance.loadHealthProfile();
    if (!mounted) return;
    setState(() {
      _nicknameCtrl.text = profile.nickname;
      _goals.addAll(profile.goals);
      _allergens.addAll(profile.allergens);
      _customAllergens.addAll(profile.customAllergens);
      _hiddenPresetAllergens.addAll(profile.hiddenPresetAllergens);
      _avoidIngredients.addAll(profile.avoidIngredients);
      _customAvoidIngredients.addAll(profile.customAvoidIngredients);
      _hiddenPresetAvoidIngredients
          .addAll(profile.hiddenPresetAvoidIngredients);
      _notesCtrl.text = profile.notes;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _jiggleCtrl.dispose();
    _nicknameCtrl.dispose();
    _customAllergenCtrl.dispose();
    _customAvoidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _addCustomAllergen() {
    final text = _customAllergenCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      if (HealthProfile.presetAllergens.contains(text)) {
        _hiddenPresetAllergens.remove(text);
      } else {
        _customAllergens.add(text);
      }
      _allergens.add(text);
      _customAllergenCtrl.clear();
    });
  }

  void _addCustomAvoid() {
    final text = _customAvoidCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      if (HealthProfile.presetAvoidIngredients.contains(text)) {
        _hiddenPresetAvoidIngredients.remove(text);
      } else {
        _customAvoidIngredients.add(text);
      }
      _avoidIngredients.add(text);
      _customAvoidCtrl.clear();
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final profile = HealthProfile(
      nickname: _nicknameCtrl.text.trim().isEmpty
          ? '我'
          : _nicknameCtrl.text.trim(),
      goals: _goals.toList(),
      allergens: _allergens.toList(),
      customAllergens: _customAllergens.toList(),
      hiddenPresetAllergens: _hiddenPresetAllergens.toList(),
      avoidIngredients: _avoidIngredients.toList(),
      customAvoidIngredients: _customAvoidIngredients.toList(),
      hiddenPresetAvoidIngredients: _hiddenPresetAvoidIngredients.toList(),
      notes: _notesCtrl.text.trim(),
    );
    await PrefsRepository.instance.saveHealthProfile(profile);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('个人健康档案已保存，下次拍照自动生效'),
        duration: Duration(seconds: 2),
      ),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final allAllergenChoices = _allAllergenChoices;
    final allAvoidChoices = _allAvoidChoices;

    return Scaffold(
      appBar: AppBar(
        title: const Text('个人健康档案'),
        actions: [
          TextButton(
            onPressed: _loading ? null : _save,
            child: const Text(
              '保存',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '首页称呼',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _nicknameCtrl,
                          decoration: const InputDecoration(
                            hintText: '输入你的昵称',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '健康目标（驱动个体化建议）',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'AI 会重点围绕你的目标评估热量、糖、钠和配料清洁度',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: HealthProfile.presetGoals.map((goal) {
                            final selected = _goals.contains(goal);
                            return FilterChip(
                              selected: selected,
                              selectedColor: AppColors.primarySoft,
                              checkmarkColor: AppColors.primary,
                              side: BorderSide(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                              label: Text(
                                goal,
                                style: TextStyle(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              onSelected: (v) {
                                setState(() {
                                  if (v) {
                                    _goals.add(goal);
                                  } else {
                                    _goals.remove(goal);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '我的过敏原（命中时红色强警示）',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_editingAllergens &&
                                _hiddenPresetAllergens.isNotEmpty)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                                onPressed: () => setState(
                                  () => _hiddenPresetAllergens.clear(),
                                ),
                                child: const Text(
                                  '恢复默认',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            if (_editingAllergens)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                ),
                                onPressed: () => _setEditingAllergens(false),
                                child: const Text(
                                  '完成',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (allAllergenChoices.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            _editingAllergens
                                ? '点击右上角 × 删除过敏原标签'
                                : '长按标签可删除',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: allAllergenChoices
                              .asMap()
                              .entries
                              .map((entry) {
                            final index = entry.key;
                            final item = entry.value;
                            final selected = _allergens.contains(item);
                            final chip = FilterChip(
                              selected: selected,
                              selectedColor: AppColors.dangerBg,
                              checkmarkColor: AppColors.danger,
                              side: BorderSide(
                                color: selected
                                    ? AppColors.danger
                                    : AppColors.border,
                              ),
                              label: Text(
                                item,
                                style: TextStyle(
                                  color: selected
                                      ? AppColors.danger
                                      : AppColors.textPrimary,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              onSelected: (v) {
                                if (_editingAllergens) return;
                                setState(() {
                                  if (v) {
                                    _allergens.add(item);
                                  } else {
                                    _allergens.remove(item);
                                  }
                                });
                              },
                            );
                            return _JiggleDeletableChip(
                              jiggleAnimation: _jiggleCtrl,
                              index: index,
                              editing: _editingAllergens,
                              badgeColor: AppColors.danger,
                              onLongPress: () => _setEditingAllergens(true),
                              onDelete: () {
                                setState(() {
                                  _allergens.remove(item);
                                  if (HealthProfile.presetAllergens
                                      .contains(item)) {
                                    _hiddenPresetAllergens.add(item);
                                  } else {
                                    _customAllergens.remove(item);
                                  }
                                  if (_allAllergenChoices.isEmpty) {
                                    _editingAllergens = false;
                                  }
                                });
                                _syncJiggleAnimation();
                              },
                              child: chip,
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _customAllergenCtrl,
                                decoration: const InputDecoration(
                                  hintText: '添加自定义过敏原（如：芒果、蚕豆）',
                                ),
                                onSubmitted: (_) => _addCustomAllergen(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: _addCustomAllergen,
                              child: const Text('添加'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '重点避雷成分黑名单',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_editingAvoid &&
                                _hiddenPresetAvoidIngredients.isNotEmpty)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                                onPressed: () => setState(
                                  () => _hiddenPresetAvoidIngredients.clear(),
                                ),
                                child: const Text(
                                  '恢复默认',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            if (_editingAvoid)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                ),
                                onPressed: () => _setEditingAvoid(false),
                                child: const Text(
                                  '完成',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _editingAvoid
                              ? '点击右上角 × 删除避雷成分标签'
                              : '配料表一旦出现这些成分，详情页会自动标红置顶（长按标签可删除）',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: allAvoidChoices
                              .asMap()
                              .entries
                              .map((entry) {
                            final index = entry.key;
                            final item = entry.value;
                            final selected = _avoidIngredients.contains(item);
                            final chip = FilterChip(
                              selected: selected,
                              selectedColor: AppColors.cautionBg,
                              checkmarkColor: AppColors.caution,
                              side: BorderSide(
                                color: selected
                                    ? AppColors.caution
                                    : AppColors.border,
                              ),
                              label: Text(
                                item,
                                style: TextStyle(
                                  color: selected
                                      ? AppColors.caution
                                      : AppColors.textPrimary,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              onSelected: (v) {
                                if (_editingAvoid) return;
                                setState(() {
                                  if (v) {
                                    _avoidIngredients.add(item);
                                  } else {
                                    _avoidIngredients.remove(item);
                                  }
                                });
                              },
                            );
                            return _JiggleDeletableChip(
                              jiggleAnimation: _jiggleCtrl,
                              index: index,
                              editing: _editingAvoid,
                              badgeColor: AppColors.caution,
                              onLongPress: () => _setEditingAvoid(true),
                              onDelete: () {
                                setState(() {
                                  _avoidIngredients.remove(item);
                                  if (HealthProfile.presetAvoidIngredients
                                      .contains(item)) {
                                    _hiddenPresetAvoidIngredients.add(item);
                                  } else {
                                    _customAvoidIngredients.remove(item);
                                  }
                                  if (_allAvoidChoices.isEmpty) {
                                    _editingAvoid = false;
                                  }
                                });
                                _syncJiggleAnimation();
                              },
                              child: chip,
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _customAvoidCtrl,
                                decoration: const InputDecoration(
                                  hintText: '自定义避雷成分（如：棕榈油、三氯蔗糖）',
                                ),
                                onSubmitted: (_) => _addCustomAvoid(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: _addCustomAvoid,
                              child: const Text('添加'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '其他个人饮食备注',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _notesCtrl,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            hintText: '例如：轻度乳糖不耐受、尿酸偏高、晚上 6 点后不摄入咖啡因...',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    '保存个人健康档案',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
    );
  }
}

class _JiggleDeletableChip extends StatelessWidget {
  final Animation<double> jiggleAnimation;
  final int index;
  final bool editing;
  final Color badgeColor;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;
  final Widget child;

  const _JiggleDeletableChip({
    required this.jiggleAnimation,
    required this.index,
    required this.editing,
    required this.badgeColor,
    required this.onLongPress,
    required this.onDelete,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final content = GestureDetector(
      onLongPress: editing ? null : onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: editing
                ? const EdgeInsets.only(top: 5, right: 6)
                : EdgeInsets.zero,
            child: child,
          ),
          if (editing)
            Positioned(
              right: 0,
              top: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDelete,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!editing) return content;

    final dir = index.isEven ? 1.0 : -1.0;
    return AnimatedBuilder(
      animation: jiggleAnimation,
      builder: (_, animatedChild) {
        final angle = (jiggleAnimation.value - 0.5) * 0.075 * dir;
        return Transform.rotate(
          angle: angle,
          child: animatedChild,
        );
      },
      child: content,
    );
  }
}
