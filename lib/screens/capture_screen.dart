import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../models/scan_record.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';
import '../widgets/model_switcher_sheet.dart';
import 'detail_screen.dart';
import 'settings_screen.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  static const int _maxPhotos = 4;
  static const List<String> _quickNotes = [
    '给孩子吃',
    '减脂期加餐',
    '控糖选品',
    '高血压/控盐',
  ];

  final _picker = ImagePicker();
  final _noteCtrl = TextEditingController();
  final List<String> _imagePaths = [];

  AiConfig _aiConfig = AiConfig.defaults;
  bool _analyzing = false;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final cfg = await PrefsRepository.instance.loadAiConfig();
    if (mounted) setState(() => _aiConfig = cfg);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _takePhoto() async {
    if (_imagePaths.length >= _maxPhotos) {
      _showToast('最多一次添加 $_maxPhotos 张照片');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file != null && mounted) {
        setState(() => _imagePaths.add(file.path));
      }
    } catch (e) {
      _showToast('打开相机失败：$e');
    }
  }

  Future<void> _pickFromGallery() async {
    final remaining = _maxPhotos - _imagePaths.length;
    if (remaining <= 0) {
      _showToast('最多一次添加 $_maxPhotos 张照片');
      return;
    }
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
        limit: remaining,
      );
      if (files.isNotEmpty && mounted) {
        setState(() {
          for (final f in files.take(remaining)) {
            _imagePaths.add(f.path);
          }
        });
      }
    } catch (e) {
      _showToast('打开相册失败：$e');
    }
  }

  Future<void> _startAnalyze() async {
    if (_imagePaths.isEmpty) {
      _showToast('请先拍一张配料表或营养成分表照片');
      return;
    }
    if (!_aiConfig.isConfigured) {
      await _openSettings();
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _analyzing = true;
      _statusText = '正在读取照片并结合个人档案解析配料表...';
    });

    try {
      final profile = await PrefsRepository.instance.loadHealthProfile();
      final analysis = await AiService.instance.analyzeImages(
        config: _aiConfig,
        imagePaths: _imagePaths,
        profile: profile,
        userNote: _noteCtrl.text.trim(),
      );

      if (!mounted) return;
      setState(() => _statusText = '解析完成，正在保存本地记录...');

      final recordId = 'scan_${DateTime.now().millisecondsSinceEpoch}';
      final persistedPaths =
          await DatabaseHelper.instance.persistImages(recordId, _imagePaths);

      final record = ScanRecord(
        id: recordId,
        productName: analysis.productName,
        score: analysis.score,
        ratingLevel: analysis.ratingLevel,
        oneLineSummary: analysis.oneLineSummary,
        imagePaths: persistedPaths,
        analysis: analysis,
        isFavorite: false,
        createdAt: DateTime.now(),
        userNote: _noteCtrl.text.trim(),
      );

      await DatabaseHelper.instance.insertRecord(record);

      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => DetailScreen(record: record)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyzing = false);
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('解析未能完成'),
          content: Text(AiService.formatFriendlyError(e)),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _openSettings();
              },
              child: const Text('API 设置'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final beforeId = _aiConfig.id;
                await _openModelSwitcher();
                if (mounted && _aiConfig.id != beforeId) {
                  _startAnalyze();
                }
              },
              child: const Text('换模型重试'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _startAnalyze();
              },
              child: const Text('立即重试'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    await _loadConfig();
  }

  Future<void> _openModelSwitcher() async {
    final picked = await showModelSwitcherSheet(context);
    if (picked != null && mounted) {
      setState(() => _aiConfig = picked);
    } else {
      await _loadConfig();
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: const Text('拍照识成分'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ActionChip(
                  backgroundColor: _aiConfig.isConfigured
                      ? AppColors.surface
                      : AppColors.cautionBg,
                  side: BorderSide(
                    color: _aiConfig.isConfigured
                        ? AppColors.border
                        : AppColors.caution.withValues(alpha: 0.5),
                  ),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 135),
                        child: Text(
                          _aiConfig.isConfigured
                              ? _aiConfig.displayName
                              : '未配 API',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: _aiConfig.isConfigured
                                ? AppColors.textPrimary
                                : AppColors.caution,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: _aiConfig.isConfigured
                            ? AppColors.textSecondary
                            : AppColors.caution,
                      ),
                    ],
                  ),
                  onPressed: _openModelSwitcher,
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (!_aiConfig.isConfigured)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cautionBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.key_outlined,
                        color: AppColors.caution,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          '请先配置你的视觉模型 API Key（支持 DeepSeek / Gemini / OpenAI / 通义千问 / 豆包）',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _openSettings,
                        child: const Text(
                          '去设置',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.caution,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Guidance & Photo Picker Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            '拍摄或添加包装照片',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_imagePaths.length} / $_maxPhotos 张',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '建议连续拍 1~3 张：正面产品名 + 清晰配料表 + 营养成分表，多角度一起分析更准确。',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_imagePaths.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.document_scanner_outlined,
                                size: 42,
                                color: AppColors.primary,
                              ),
                              SizedBox(height: 10),
                              Text(
                                '对准配料表和营养成分表拍清晰即可',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.05,
                          ),
                          itemCount: _imagePaths.length,
                          itemBuilder: (_, index) {
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.file(
                                    File(_imagePaths[index]),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  left: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.62),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '图 ${index + 1}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 6,
                                  top: 6,
                                  child: GestureDetector(
                                    onTap: () => setState(
                                      () => _imagePaths.removeAt(index),
                                    ),
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.65),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: _takePhoto,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primarySoft,
                                foregroundColor: AppColors.primary,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: Text(
                                _imagePaths.isEmpty ? '立即拍照' : '继续补拍',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickFromGallery,
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text(
                                '相册多选',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Optional Scene Note
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '本次选购备注（可选）',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _quickNotes.map((tag) {
                          return ActionChip(
                            label: Text(tag, style: const TextStyle(fontSize: 12.5)),
                            onPressed: () {
                              final current = _noteCtrl.text.trim();
                              if (!current.contains(tag)) {
                                _noteCtrl.text =
                                    current.isEmpty ? tag : '$current，$tag';
                              }
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(
                          hintText: '例如：准备买给家里老人当早餐、健身后加餐...',
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              FilledButton.icon(
                onPressed: _analyzing ? null : _startAnalyze,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.fabDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                  _aiConfig.isConfigured ? '开始 AI 成分解析' : '先配置 AI API Key',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_analyzing)
          Container(
            color: Colors.black.withValues(alpha: 0.52),
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 36),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.primary),
                    const SizedBox(height: 18),
                    const Text(
                      '正在解析配料与营养表',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _statusText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
