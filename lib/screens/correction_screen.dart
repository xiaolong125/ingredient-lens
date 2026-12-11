import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';
import '../widgets/model_switcher_sheet.dart';

class _EditableNutritionRow {
  final TextEditingController nameCtrl;
  final TextEditingController valueCtrl;
  final TextEditingController nrvCtrl;

  _EditableNutritionRow({
    String name = '',
    String value = '',
    String nrv = '',
  })  : nameCtrl = TextEditingController(text: name),
        valueCtrl = TextEditingController(text: value),
        nrvCtrl = TextEditingController(text: nrv);

  void dispose() {
    nameCtrl.dispose();
    valueCtrl.dispose();
    nrvCtrl.dispose();
  }
}

class CorrectionScreen extends StatefulWidget {
  final ScanRecord record;

  const CorrectionScreen({super.key, required this.record});

  @override
  State<CorrectionScreen> createState() => _CorrectionScreenState();
}

class _CorrectionScreenState extends State<CorrectionScreen> {
  late final TextEditingController _productNameCtrl;
  late final TextEditingController _ingredientsCtrl;
  late final TextEditingController _basisCtrl;
  late final List<_EditableNutritionRow> _nutritionRows;

  HealthProfile _profile = const HealthProfile();
  AiConfig _aiConfig = AiConfig.defaults;
  bool _submitting = false;
  String _submittingLabel = '';

  @override
  void initState() {
    super.initState();
    final analysis = widget.record.analysis;
    _productNameCtrl = TextEditingController(text: widget.record.productName);
    _ingredientsCtrl = TextEditingController(
      text: analysis.displayRawIngredientsText,
    );
    _basisCtrl = TextEditingController(
      text: analysis.nutrition.basis.isNotEmpty
          ? analysis.nutrition.basis
          : '每 100g',
    );
    _nutritionRows = analysis.displayRawNutritionRows
        .map(
          (r) => _EditableNutritionRow(
            name: r.name,
            value: r.value,
            nrv: r.nrv,
          ),
        )
        .toList();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final results = await Future.wait([
      PrefsRepository.instance.loadHealthProfile(),
      PrefsRepository.instance.loadAiConfig(),
    ]);
    if (!mounted) return;
    setState(() {
      _profile = results[0] as HealthProfile;
      _aiConfig = results[1] as AiConfig;
    });
  }

  @override
  void dispose() {
    _productNameCtrl.dispose();
    _ingredientsCtrl.dispose();
    _basisCtrl.dispose();
    for (final row in _nutritionRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _switchModel() async {
    final next = await showModelSwitcherSheet(context);
    if (next != null && mounted) {
      setState(() => _aiConfig = next);
    }
  }

  void _addNutritionRow() {
    setState(() {
      _nutritionRows.add(_EditableNutritionRow());
    });
  }

  void _removeNutritionRow(int index) {
    setState(() {
      final removed = _nutritionRows.removeAt(index);
      removed.dispose();
    });
  }

  void _openQuickPhotoPreview(List<String> validPhotos, int initialIndex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _QuickPhotoViewer(
          imagePaths: validPhotos,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  Future<void> _reanalyzeFromText() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final ingredientsText = _ingredientsCtrl.text.trim();
    final cleanedRows = _nutritionRows
        .map(
          (r) => RawNutritionRow(
            name: r.nameCtrl.text.trim(),
            value: r.valueCtrl.text.trim(),
            nrv: r.nrvCtrl.text.trim(),
          ),
        )
        .where((r) => r.name.isNotEmpty || r.value.isNotEmpty)
        .toList();

    if (ingredientsText.isEmpty && cleanedRows.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('请至少保留配料表或营养成分表其中一项再重新分析'),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    setState(() {
      _submitting = true;
      _submittingLabel = '正在按修正后的配料与营养表重新评分…';
    });

    try {
      final newAnalysis = await AiService.instance.reanalyzeFromCorrectedText(
        config: _aiConfig,
        productName: _productNameCtrl.text.trim(),
        rawIngredientsText: ingredientsText,
        nutritionBasis: _basisCtrl.text.trim(),
        rawNutritionRows: cleanedRows,
        profile: _profile,
        userNote: widget.record.userNote,
      );
      final updated = widget.record.copyWith(
        productName: newAnalysis.productName,
        analysis: newAnalysis,
      );
      await DatabaseHelper.instance.updateRecord(updated);
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showErrorDialog(e.toString());
    }
  }

  Future<void> _reanalyzeFromPhotos(List<String> validPhotos) async {
    if (_submitting || validPhotos.isEmpty) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _submitting = true;
      _submittingLabel = '正在使用 ${_aiConfig.displayName} 重新识别原图…';
    });

    try {
      final newAnalysis = await AiService.instance.analyzeImages(
        config: _aiConfig,
        imagePaths: validPhotos,
        profile: _profile,
        userNote: widget.record.userNote,
      );
      final updated = widget.record.copyWith(
        productName: newAnalysis.productName,
        analysis: newAnalysis,
      );
      await DatabaseHelper.instance.updateRecord(updated);
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showErrorDialog(e.toString());
    }
  }

  void _showErrorDialog(String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重新分析未能完成'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _switchModel();
            },
            child: const Text('切换模型'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final validPhotos = widget.record.imagePaths
        .where((p) => File(p).existsSync())
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('识别纠错与重算'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _submitting ? null : _switchModel,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 155),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _aiConfig.model.isNotEmpty
                            ? _aiConfig.model
                            : _aiConfig.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              // Original photos strip for side-by-side verification
              if (validPhotos.isNotEmpty) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.photo_library_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            SizedBox(width: 6),
                            Text(
                              '实拍原图对照（点击放大核对）',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: validPhotos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, index) => GestureDetector(
                              onTap: () =>
                                  _openQuickPhotoPreview(validPhotos, index),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(validPhotos[index]),
                                  width: 76,
                                  height: 76,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Product Name
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '产品名称',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _productNameCtrl,
                        decoration: const InputDecoration(
                          hintText: '输入正确的产品名称',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Ingredients Text Editor
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '配料表原文',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        '可直接修改错别字、补全漏识别的配料或删除误识别内容',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _ingredientsCtrl,
                        maxLines: 5,
                        minLines: 3,
                        decoration: const InputDecoration(
                          hintText: '例如：小麦粉、植物油、白砂糖、食用盐…',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Nutrition Rows Editor
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '营养成分表',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 112,
                            child: TextField(
                              controller: _basisCtrl,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 7,
                                ),
                                hintText: '每 100g',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_nutritionRows.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '暂无营养成分行，可点击下方按钮手动添加',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        )
                      else ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  '项目',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                              SizedBox(width: 6),
                              Expanded(
                                flex: 4,
                                child: Text(
                                  '含量（含单位）',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                              SizedBox(width: 6),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'NRV%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                              SizedBox(width: 34),
                            ],
                          ),
                        ),
                        for (var i = 0; i < _nutritionRows.length; i++) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: TextField(
                                    controller: _nutritionRows[i].nameCtrl,
                                    style: const TextStyle(fontSize: 13),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 9,
                                      ),
                                      hintText: '如：钠',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  flex: 4,
                                  child: TextField(
                                    controller: _nutritionRows[i].valueCtrl,
                                    style: const TextStyle(fontSize: 13),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 9,
                                      ),
                                      hintText: '684 mg',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: _nutritionRows[i].nrvCtrl,
                                    style: const TextStyle(fontSize: 13),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 9,
                                      ),
                                      hintText: '34%',
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 34,
                                  child: IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    tooltip: '删除该行',
                                    onPressed: () => _removeNutritionRow(i),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      size: 19,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _addNutritionRow,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          '添加营养项',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Primary Action: Re-analyze from corrected text
              FilledButton.icon(
                onPressed: _submitting ? null : _reanalyzeFromText,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                label: const Text(
                  '按修正内容重新 AI 分析',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              // Secondary Action: Re-run vision OCR with selected model on saved photos
              if (validPhotos.isNotEmpty) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _submitting
                      ? null
                      : () => _reanalyzeFromPhotos(validPhotos),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: AppColors.textPrimary,
                  ),
                  label: const Text(
                    '直接用当前模型重新识图',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (_submitting)
            Container(
              color: Colors.black.withValues(alpha: 0.32),
              child: Center(
                child: Card(
                  margin: const EdgeInsets.symmetric(horizontal: 36),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text(
                          _submittingLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickPhotoViewer extends StatefulWidget {
  final List<String> imagePaths;
  final int initialIndex;

  const _QuickPhotoViewer({
    required this.imagePaths,
    required this.initialIndex,
  });

  @override
  State<_QuickPhotoViewer> createState() => _QuickPhotoViewerState();
}

class _QuickPhotoViewerState extends State<_QuickPhotoViewer> {
  late final PageController _controller;
  late int _current;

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
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.imagePaths.length,
        onPageChanged: (i) => setState(() => _current = i),
        itemBuilder: (_, index) => InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.0,
          child: Center(
            child: Image.file(
              File(widget.imagePaths[index]),
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
