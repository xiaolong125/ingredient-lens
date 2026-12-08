import 'dart:convert';

enum AiProviderType {
  openAiCompatible,
  geminiNative;

  String get id => name;

  String get label {
    switch (this) {
      case AiProviderType.openAiCompatible:
        return 'OpenAI 兼容接口';
      case AiProviderType.geminiNative:
        return 'Gemini 原生接口';
    }
  }

  String get shortLabel {
    switch (this) {
      case AiProviderType.openAiCompatible:
        return 'OpenAI 兼容';
      case AiProviderType.geminiNative:
        return 'Gemini 原生';
    }
  }

  static AiProviderType fromId(String? value) {
    if (value == AiProviderType.geminiNative.name) {
      return AiProviderType.geminiNative;
    }
    return AiProviderType.openAiCompatible;
  }
}

class AiPreset {
  final String name;
  final String subtitle;
  final AiProviderType providerType;
  final String baseUrl;
  final String model;

  const AiPreset({
    required this.name,
    required this.subtitle,
    required this.providerType,
    required this.baseUrl,
    required this.model,
  });

  static const List<AiPreset> builtIn = [
    AiPreset(
      name: 'Gemini 3.5 Flash Lite',
      subtitle: 'AI Studio 免费层每天 500 次，速度快',
      providerType: AiProviderType.geminiNative,
      baseUrl: 'https://generativelanguage.googleapis.com',
      model: 'gemini-3.5-flash-lite',
    ),
    AiPreset(
      name: 'Gemini 3.8 Flash',
      subtitle: '高精度多模态，免费层每天 20 次',
      providerType: AiProviderType.geminiNative,
      baseUrl: 'https://generativelanguage.googleapis.com',
      model: 'gemini-3.8-flash',
    ),
    AiPreset(
      name: 'DeepSeek Flash',
      subtitle: '官方原生视觉模型，性价比极高、国内直连',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://api.deepseek.com',
      model: 'deepseek-flash',
    ),
    AiPreset(
      name: '通义千问 Qwen-VL-Max',
      subtitle: '阿里云百炼，中文小字 OCR 很强（国内直连）',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      model: 'qwen-vl-max-latest',
    ),
    AiPreset(
      name: '智谱 GLM-Flash',
      subtitle: '国内直连、价格低廉',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      model: 'glm-4.6v-flash',
    ),
    AiPreset(
      name: '豆包 Vision（火山方舟）',
      subtitle: '需替换为你自己的模型或接入点 ID',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
      model: 'doubao-1-5-vision-pro-32k-250115',
    ),
    AiPreset(
      name: 'OpenAI GPT-4.1-mini',
      subtitle: '高性价比视觉识别',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4.1-mini',
    ),
    AiPreset(
      name: 'OpenRouter',
      subtitle: '一站式路由多家视觉模型',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'google/gemini-2.5-flash',
    ),
  ];

  AiConfig toConfig({String? id, String apiKey = ''}) {
    return AiConfig(
      id: id ?? 'cfg_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      providerType: providerType,
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
    );
  }
}

class AiConfig {
  final String id;
  final String name;
  final AiProviderType providerType;
  final String baseUrl;
  final String apiKey;
  final String model;

  const AiConfig({
    this.id = 'default',
    this.name = '',
    required this.providerType,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  });

  static const AiConfig defaults = AiConfig(
    id: 'default_deepseek',
    name: 'DeepSeek Flash',
    providerType: AiProviderType.openAiCompatible,
    baseUrl: 'https://api.deepseek.com',
    apiKey: '',
    model: 'deepseek-flash',
  );

  String get displayName =>
      name.trim().isNotEmpty ? name.trim() : (model.trim().isNotEmpty ? model.trim() : '未命名配置');

  String get maskedApiKey {
    final k = apiKey.trim();
    if (k.isEmpty) return '未填写 Key';
    if (k.length <= 8) return '••••${k.substring(k.length - 2)}';
    return '${k.substring(0, 4)}••••${k.substring(k.length - 4)}';
  }

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  AiConfig copyWith({
    String? id,
    String? name,
    AiProviderType? providerType,
    String? baseUrl,
    String? apiKey,
    String? model,
  }) {
    return AiConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      providerType: providerType ?? this.providerType,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name.trim(),
        'providerType': providerType.id,
        'baseUrl': baseUrl.trim(),
        'apiKey': apiKey.trim(),
        'model': model.trim(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    final model = (json['model'] as String?) ?? defaults.model;
    final rawName = (json['name'] as String?)?.trim() ?? '';
    return AiConfig(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'cfg_${model.hashCode.abs()}',
      name: rawName.isNotEmpty ? rawName : _inferName(model),
      providerType: AiProviderType.fromId(json['providerType'] as String?),
      baseUrl: (json['baseUrl'] as String?) ?? defaults.baseUrl,
      apiKey: (json['apiKey'] as String?) ?? '',
      model: model,
    );
  }

  factory AiConfig.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AiConfig.fromJson(decoded);
      }
    } catch (_) {}
    return defaults;
  }

  static String _inferName(String model) {
    for (final preset in AiPreset.builtIn) {
      if (preset.model.toLowerCase() == model.trim().toLowerCase()) {
        return preset.name;
      }
    }
    return model.trim().isNotEmpty ? model.trim() : '默认配置';
  }
}

class AiConfigStore {
  final List<AiConfig> profiles;
  final String activeId;

  const AiConfigStore({
    required this.profiles,
    required this.activeId,
  });

  factory AiConfigStore.initial() {
    return const AiConfigStore(
      profiles: [AiConfig.defaults],
      activeId: 'default_deepseek',
    );
  }

  AiConfig get activeConfig {
    if (profiles.isEmpty) return AiConfig.defaults;
    for (final p in profiles) {
      if (p.id == activeId) return p;
    }
    return profiles.first;
  }

  AiConfigStore setActive(String id) {
    if (profiles.any((p) => p.id == id)) {
      return AiConfigStore(profiles: profiles, activeId: id);
    }
    return this;
  }

  AiConfigStore upsert(AiConfig config, {bool makeActive = false}) {
    final idx = profiles.indexWhere((p) => p.id == config.id);
    final next = List<AiConfig>.from(profiles);
    if (idx >= 0) {
      next[idx] = config;
    } else {
      next.add(config);
    }
    return AiConfigStore(
      profiles: next,
      activeId: makeActive ? config.id : activeId,
    );
  }

  AiConfigStore remove(String id) {
    if (profiles.length <= 1) return this;
    final next = profiles.where((p) => p.id != id).toList();
    final nextActive = next.any((p) => p.id == activeId)
        ? activeId
        : next.first.id;
    return AiConfigStore(profiles: next, activeId: nextActive);
  }

  Map<String, dynamic> toJson() => {
        'activeId': activeId,
        'profiles': profiles.map((p) => p.toJson()).toList(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory AiConfigStore.fromJson(Map<String, dynamic> json) {
    final rawProfiles = json['profiles'];
    final list = rawProfiles is List
        ? rawProfiles
            .whereType<Map>()
            .map((e) => AiConfig.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <AiConfig>[];
    if (list.isEmpty) return AiConfigStore.initial();
    final rawActive = (json['activeId'] as String?) ?? '';
    final active = list.any((p) => p.id == rawActive) ? rawActive : list.first.id;
    return AiConfigStore(profiles: list, activeId: active);
  }

  factory AiConfigStore.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return AiConfigStore.initial();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AiConfigStore.fromJson(decoded);
      }
    } catch (_) {}
    return AiConfigStore.initial();
  }
}
