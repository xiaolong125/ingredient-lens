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
  late AiProviderType _providerType;
  final _baseUrlCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();

  bool _loading = true;
  bool _obscureKey = true;
  bool _testing = false;
  ConnectionTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    _providerType = AiConfig.defaults.providerType;
    _load();
  }

  Future<void> _load() async {
    final cfg = await PrefsRepository.instance.loadAiConfig();
    if (!mounted) return;
    setState(() {
      _providerType = cfg.providerType;
      _baseUrlCtrl.text = cfg.baseUrl;
      _apiKeyCtrl.text = cfg.apiKey;
      _modelCtrl.text = cfg.model;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  AiConfig _currentDraft() => AiConfig(
        providerType: _providerType,
        baseUrl: _baseUrlCtrl.text.trim(),
        apiKey: _apiKeyCtrl.text.trim(),
        model: _modelCtrl.text.trim(),
      );

  void _applyPreset(AiPreset preset) {
    setState(() {
      _providerType = preset.providerType;
      _baseUrlCtrl.text = preset.baseUrl;
      _modelCtrl.text = preset.model;
      _testResult = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已套用「${preset.name}」参数，填入你的 API Key 即可使用'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _testConnection() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final res = await AiService.instance.testConnection(_currentDraft());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = res;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final cfg = _currentDraft();
    await PrefsRepository.instance.saveAiConfig(cfg);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('AI 模型配置已保存')),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 模型设置'),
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                          '纯本地自用模式：你的 API Key 仅存储在手机本地，拍照图片直接请求你配置的模型接口，不经过任何第三方中转服务器。',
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
                const Text(
                  '常用视觉模型预设（点击一键填充）',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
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
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? AppColors.primary
                              : AppColors.textPrimary,
                        ),
                      ),
                      onPressed: () => _applyPreset(preset),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '接口协议',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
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
                        const SizedBox(height: 18),
                        const Text(
                          'Base URL',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _baseUrlCtrl,
                          keyboardType: TextInputType.url,
                          decoration: InputDecoration(
                            hintText: _providerType ==
                                    AiProviderType.geminiNative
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
                            color: AppColors.textPrimary,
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
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _modelCtrl,
                          decoration: InputDecoration(
                            hintText:
                                _providerType == AiProviderType.geminiNative
                                    ? 'gemini-2.5-flash'
                                    : 'deepseek-flash / gpt-4.1-mini / qwen-vl-max-latest',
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
                          '保存配置',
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
