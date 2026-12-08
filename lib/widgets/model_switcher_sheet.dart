import 'package:flutter/material.dart';

import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../screens/settings_screen.dart';
import '../theme/app_theme.dart';

/// Opens a bottom sheet allowing 1-tap switching between saved AI model configs.
/// Returns the newly active [AiConfig] (or null if dismissed without change).
Future<AiConfig?> showModelSwitcherSheet(BuildContext context) async {
  return showModalBottomSheet<AiConfig>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _ModelSwitcherSheet(),
  );
}

class _ModelSwitcherSheet extends StatefulWidget {
  const _ModelSwitcherSheet();

  @override
  State<_ModelSwitcherSheet> createState() => _ModelSwitcherSheetState();
}

class _ModelSwitcherSheetState extends State<_ModelSwitcherSheet> {
  AiConfigStore _store = AiConfigStore.initial();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = await PrefsRepository.instance.loadAiConfigStore();
    if (mounted) {
      setState(() {
        _store = store;
        _loading = false;
      });
    }
  }

  Future<void> _select(AiConfig profile) async {
    final next = await PrefsRepository.instance.setActiveAiConfig(profile.id);
    if (!mounted) return;
    Navigator.of(context).pop(next.activeConfig);
  }

  Future<void> _openManage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    final updated = await PrefsRepository.instance.loadAiConfigStore();
    if (!mounted) return;
    Navigator.of(context).pop(updated.activeConfig);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        18 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                '切换 AI 模型配置',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _openManage,
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text(
                  '管理 / 新建',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: CircularProgressIndicator(),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _store.profiles.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final p = _store.profiles[index];
                  final isActive = p.id == _store.activeId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _select(p),
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: isActive
                            ? AppColors.primarySoft
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isActive ? AppColors.primary : AppColors.border,
                          width: isActive ? 1.4 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isActive
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isActive
                                ? AppColors.primary
                                : AppColors.textMuted,
                            size: 21,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        p.providerType.shortLabel,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${p.model} · ${p.isConfigured ? p.maskedApiKey : "未填写 Key"}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.isConfigured
                                        ? AppColors.textSecondary
                                        : AppColors.caution,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
