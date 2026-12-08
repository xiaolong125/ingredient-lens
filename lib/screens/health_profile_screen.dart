import 'package:flutter/material.dart';

import '../data/prefs_repository.dart';
import '../models/health_profile.dart';
import '../theme/app_theme.dart';

class HealthProfileScreen extends StatefulWidget {
  const HealthProfileScreen({super.key});

  @override
  State<HealthProfileScreen> createState() => _HealthProfileScreenState();
}

class _HealthProfileScreenState extends State<HealthProfileScreen> {
  final _nicknameCtrl = TextEditingController();
  final _customAllergenCtrl = TextEditingController();
  final _customAvoidCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final Set<String> _goals = {};
  final Set<String> _allergens = {};
  final Set<String> _avoidIngredients = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await PrefsRepository.instance.loadHealthProfile();
    if (!mounted) return;
    setState(() {
      _nicknameCtrl.text = profile.nickname;
      _goals.addAll(profile.goals);
      _allergens.addAll(profile.allergens);
      _avoidIngredients.addAll(profile.avoidIngredients);
      _notesCtrl.text = profile.notes;
      _loading = false;
    });
  }

  @override
  void dispose() {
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
      _allergens.add(text);
      _customAllergenCtrl.clear();
    });
  }

  void _addCustomAvoid() {
    final text = _customAvoidCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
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
      avoidIngredients: _avoidIngredients.toList(),
      notes: _notesCtrl.text.trim(),
    );
    await PrefsRepository.instance.saveHealthProfile(profile);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('个人健康档案已保存，下次拍照自动生效')),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final allAllergenChoices = {
      ...HealthProfile.presetAllergens,
      ..._allergens,
    }.toList();
    final allAvoidChoices = {
      ...HealthProfile.presetAvoidIngredients,
      ..._avoidIngredients,
    }.toList();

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
                        const Text(
                          '我的过敏原（命中时红色强警示）',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: allAllergenChoices.map((item) {
                            final selected = _allergens.contains(item);
                            return FilterChip(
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
                                setState(() {
                                  if (v) {
                                    _allergens.add(item);
                                  } else {
                                    _allergens.remove(item);
                                  }
                                });
                              },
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
                        const Text(
                          '重点避雷成分黑名单',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '配料表一旦出现这些成分，详情页会自动标红置顶',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: allAvoidChoices.map((item) {
                            final selected = _avoidIngredients.contains(item);
                            return FilterChip(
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
                                setState(() {
                                  if (v) {
                                    _avoidIngredients.add(item);
                                  } else {
                                    _avoidIngredients.remove(item);
                                  }
                                });
                              },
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
