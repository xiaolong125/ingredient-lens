import 'package:flutter/material.dart';

import '../data/database_helper.dart';
import '../data/prefs_repository.dart';
import '../models/ai_config.dart';
import '../models/chat_message.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';
import '../services/ai_service.dart';
import '../theme/app_theme.dart';
import '../widgets/model_switcher_sheet.dart';
import 'settings_screen.dart';

class AiChatScreen extends StatefulWidget {
  final ScanRecord record;

  const AiChatScreen({super.key, required this.record});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  static const List<String> _quickPrompts = [
    '配料表里最需要注意的是什么？',
    '减脂或控糖期每天最多吃多少？',
    '有没有更健康的同类平替推荐？',
    '给小孩或老人吃合适吗？',
  ];

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<ChatMessage> _messages = [];
  AiConfig _aiConfig = AiConfig.defaults;
  HealthProfile _profile = const HealthProfile();
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      DatabaseHelper.instance.getChatMessages(widget.record.id),
      PrefsRepository.instance.loadAiConfig(),
      PrefsRepository.instance.loadHealthProfile(),
    ]);
    if (!mounted) return;
    setState(() {
      _messages = results[0] as List<ChatMessage>;
      _aiConfig = results[1] as AiConfig;
      _profile = results[2] as HealthProfile;
      _loading = false;
    });
    _scrollToBottom();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _sending) return;

    if (!_aiConfig.isConfigured) {
      final goSettings = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('尚未配置 AI 模型'),
          content: const Text('追问对话需要调用你配置的视觉/对话模型，现在去设置页填写 API Key 吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('去设置'),
            ),
          ],
        ),
      );
      if (goSettings == true && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
        final updated = await PrefsRepository.instance.loadAiConfig();
        if (mounted) setState(() => _aiConfig = updated);
      }
      return;
    }

    _inputCtrl.clear();
    final userMsg = ChatMessage(
      recordId: widget.record.id,
      role: 'user',
      content: text,
      createdAt: DateTime.now(),
    );

    final previousHistory = List<ChatMessage>.from(_messages);
    await DatabaseHelper.instance.insertChatMessage(userMsg);
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, userMsg];
      _sending = true;
    });
    _scrollToBottom();

    try {
      final reply = await AiService.instance.askFollowUp(
        config: _aiConfig,
        record: widget.record,
        profile: _profile,
        history: previousHistory,
        question: text,
      );
      final assistantMsg = ChatMessage(
        recordId: widget.record.id,
        role: 'assistant',
        content: reply.trim(),
        createdAt: DateTime.now(),
      );
      await DatabaseHelper.instance.insertChatMessage(assistantMsg);
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, assistantMsg];
        _sending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('追问失败：$e'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _clearHistory() async {
    await DatabaseHelper.instance.clearChatMessages(widget.record.id);
    if (!mounted) return;
    setState(() => _messages = []);
  }

  Future<void> _switchModel() async {
    final picked = await showModelSwitcherSheet(context);
    if (picked != null && mounted) {
      setState(() => _aiConfig = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 追问'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.border),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      _aiConfig.isConfigured ? _aiConfig.displayName : '选择模型',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 15,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              onPressed: _switchModel,
            ),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: '清空对话',
              onPressed: _clearHistory,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: record.ratingLevel.backgroundColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${record.score} 分',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: record.ratingLevel.color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    record.productName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          const SizedBox(height: 18),
                          const Icon(
                            Icons.auto_awesome_outlined,
                            size: 40,
                            color: AppColors.primary,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '针对这款食品，想进一步了解什么？',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'AI 已掌握它的完整配料表、营养表和你的个人健康档案',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 22),
                          ..._quickPrompts.map(
                            (prompt) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _send(prompt),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 13,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          prompt,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_forward_ios,
                                        size: 14,
                                        color: AppColors.textMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: _messages.length + (_sending ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (_sending && index == _messages.length) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      '正在分析回复...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          final msg = _messages[index];
                          return Align(
                            alignment: msg.isUser
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.82,
                              ),
                              margin: const EdgeInsets.symmetric(vertical: 5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: msg.isUser
                                    ? AppColors.fabDark
                                    : AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: msg.isUser
                                    ? null
                                    : Border.all(color: AppColors.border),
                              ),
                              child: SelectableText(
                                msg.content,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.55,
                                  color: msg.isUser
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              12 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: const InputDecoration(
                      hintText: '继续追问配料、食用量或替代方案...',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _sending ? null : () => _send(_inputCtrl.text),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
