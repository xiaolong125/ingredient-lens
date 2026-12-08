import 'package:flutter/material.dart';

import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AiConfigStore _store = AiConfigStore.initial();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = await PrefsRepository.instance.loadAiConfigStore();
    if (!mounted) return;
    setState(() {
      _store = store;
      _loading = false;
    });
  }

  Future<void> _switchActive(AiConfig profile) async {
    if (profile.id == _store.activeId) return;
    final next = await PrefsRepository.instance.setActiveAiConfig(profile.id);
    if (!mounted) return;
    setState(() => _store = next);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('已切换到「${profile.displayName}」'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openEditor({AiConfig? existing, AiPreset? preset}) async {
    final saved = await Navigator.push<AiConfig>(
      context,
      MaterialPageRoute(
        builder: (_) => AiConfigEditorScreen(
          initialConfig: existing,
          initialPreset: preset,
        ),
      ),
    );
    if (saved == null) return;
    final next = await PrefsRepository.instance.upsertAiConfig(
      saved,
      makeActive: true,
    );
    if (!mounted) return;
    setState(() => _store = next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已保存并启用「${saved.displayName}」')),
    );
  }

  Future<void> _duplicateProfile(AiConfig source) async {
    final copy = source.copyWith(
      id: 'cfg_${DateTime.now().microsecondsSinceEpoch}',
      name: '${source.displayName} 副本',
    );
    await _openEditor(existing: copy);
  }

  Future<void> _deleteProfile(AiConfig profile) async {
    if (_store.profiles.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少保留一个模型配置')),
      );
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除模型配置？'),
        content: Text('确定删除「${profile.displayName}」吗？'),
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
    final next = await PrefsRepository.instance.deleteAiConfig(profile.id);
    if (!mounted) return;
    setState(() => _store = next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 模型配置'),
        actions: [
          TextButton.icon(
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text(
              '新建',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '支持保存多套 API 配置（如 Gemini 免费主力 + DeepSeek 国内备用），点选即可一键切换。所有密钥仅保存在本机。',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      '我的配置（${_store.profiles.length}）',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      '点击卡片立即切换',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ..._store.profiles.map((profile) {
                  final isActive = profile.id == _store.activeId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ProfileCard(
                      profile: profile,
                      isActive: isActive,
                      canDelete: _store.profiles.length > 1,
                      onSelect: () => _switchActive(profile),
                      onEdit: () => _openEditor(existing: profile),
                      onDuplicate: () => _duplicateProfile(profile),
                      onDelete: () => _deleteProfile(profile),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => _openEditor(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline,
                      color: AppColors.primary),
                  label: const Text(
                    '添加新模型配置',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  '快速从常用预设添加',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '点击预设即可创建一条预填好地址与模型名的新配置',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AiPreset.builtIn.map((preset) {
                    return ActionChip(
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.border),
                      avatar: const Icon(
                        Icons.add,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      label: Text(
                        preset.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      onPressed: () => _openEditor(preset: preset),
                    );
                  }).toList(),
                ),
              ],
            ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final AiConfig profile;
  final bool isActive;
  final bool canDelete;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  const _ProfileCard({
    required this.profile,
    required this.isActive,
    required this.canDelete,
    required this.onSelect,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isActive ? AppColors.primary : AppColors.border,
          width: isActive ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isActive
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isActive ? AppColors.primary : AppColors.textMuted,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '当前使用',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    icon: const Icon(
                      Icons.more_vert,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'duplicate') onDuplicate();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('编辑配置'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'duplicate',
                        child: Row(
                          children: [
                            Icon(Icons.copy_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('复制（复用 Key）'),
                          ],
                        ),
                      ),
                      if (canDelete)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline,
                                  size: 18, color: AppColors.danger),
                              SizedBox(width: 8),
                              Text('删除',
                                  style: TextStyle(color: AppColors.danger)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 32, right: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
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
                            profile.providerType.shortLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          profile.model,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          profile.isConfigured
                              ? Icons.key_rounded
                              : Icons.warning_amber_rounded,
                          size: 14,
                          color: profile.isConfigured
                              ? AppColors.safe
                              : AppColors.caution,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            profile.isConfigured
                                ? 'Key: ${profile.maskedApiKey}'
                                : '尚未填写 API Key，点右侧编辑填写',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: profile.isConfigured
                                  ? AppColors.textMuted
                                  : AppColors.caution,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: onEdit,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text(
                            '编辑',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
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

class AiConfigEditorScreen extends StatefulWidget {
  final AiConfig? initialConfig;
  final AiPreset? initialPreset;

  const AiConfigEditorScreen({
    super.key,
    this.initialConfig,
    this.initialPreset,
  });

  @override
  State<AiConfigEditorScreen> createState() => _AiConfigEditorScreenState();
}

class _AiConfigEditorScreenState extends State<AiConfigEditorScreen> {
  late String _id;
  late AiProviderType _providerType;
  final _nameCtrl = TextEditingController();
  final _baseUrlCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();

  bool _obscureKey = true;
  bool _testing = false;
  ConnectionTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialConfig ??
        widget.initialPreset?.toConfig() ??
        AiConfig(
          id: 'cfg_${DateTime.now().microsecondsSinceEpoch}',
          name: '',
          providerType: AiProviderType.geminiNative,
          baseUrl: 'https://generativelanguage.googleapis.com',
          apiKey: '',
          model: 'gemini-3.5-flash-lite',
        );
    _id = initial.id;
    _providerType = initial.providerType;
    _nameCtrl.text = initial.name;
    _baseUrlCtrl.text = initial.baseUrl;
    _apiKeyCtrl.text = initial.apiKey;
    _modelCtrl.text = initial.model;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  AiConfig _buildDraft() {
    final model = _modelCtrl.text.trim();
    final name = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : (model.isNotEmpty ? model : '自定义配置');
    return AiConfig(
      id: _id,
      name: name,
      providerType: _providerType,
      baseUrl: _baseUrlCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      model: model,
    );
  }

  void _applyPreset(AiPreset preset) {
    setState(() {
      _nameCtrl.text = preset.name;
      _providerType = preset.providerType;
      _baseUrlCtrl.text = preset.baseUrl;
      _modelCtrl.text = preset.model;
      _testResult = null;
    });
  }

  Future<void> _testConnection() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final res = await AiService.instance.testConnection(_buildDraft());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = res;
    });
  }

  void _save() {
    FocusScope.of(context).unfocus();
    final draft = _buildDraft();
    if (draft.baseUrl.isEmpty || draft.model.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写 Base URL 和模型名称')),
      );
      return;
    }
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialConfig != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? '编辑模型配置' : '新建模型配置'),
        actions: [
          TextButton(
            onPressed: _save,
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const Text(
            '套用预设模板（保留已填 Key）',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AiPreset.builtIn.map((preset) {
              final selected = _baseUrlCtrl.text.trim() == preset.baseUrl &&
                  _modelCtrl.text.trim() == preset.model;
              return ActionChip(
                backgroundColor:
                    selected ? AppColors.primarySoft : AppColors.surface,
                side: BorderSide(
                  color: selected ? AppColors.primary : AppColors.border,
                ),
                label: Text(
                  preset.name,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color:
                        selected ? AppColors.primary : AppColors.textPrimary,
                  ),
                ),
                onPressed: () => _applyPreset(preset),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '配置名称',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      hintText: '如：Gemini 免费主力 / DeepSeek 国内备用',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '接口协议',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<AiProviderType>(
                    segments: const [
                      ButtonSegment(
                        value: AiProviderType.geminiNative,
                        label: Text('Gemini 原生'),
                      ),
                      ButtonSegment(
                        value: AiProviderType.openAiCompatible,
                        label: Text('OpenAI 兼容'),
                      ),
                    ],
                    selected: {_providerType},
                    onSelectionChanged: (set) {
                      setState(() {
                        _providerType = set.first;
                        _testResult = null;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Base URL',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _baseUrlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      hintText: _providerType == AiProviderType.geminiNative
                          ? 'https://generativelanguage.googleapis.com'
                          : 'https://api.deepseek.com',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'API Key',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      hintText: '粘贴你的 API Key',
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '模型名称（需支持看图/多模态）',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _modelCtrl,
                    decoration: InputDecoration(
                      hintText: _providerType == AiProviderType.geminiNative
                          ? 'gemini-3.5-flash-lite / gemini-3.8-flash'
                          : 'deepseek-flash / qwen-vl-max-latest',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_testResult != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _testResult!.success
                    ? AppColors.safeBg
                    : AppColors.dangerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _testResult!.success
                      ? AppColors.safe.withValues(alpha: 0.35)
                      : AppColors.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _testResult!.success
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    color: _testResult!.success
                        ? AppColors.safe
                        : AppColors.danger,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _testResult!.message,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: _testResult!.success
                            ? AppColors.safe
                            : AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _testConnection,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering, size: 18),
                  label: Text(_testing ? '测试中...' : '测试连接'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    '保存并启用',
                    style: TextStyle(fontWeight: FontWeight.w700),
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
