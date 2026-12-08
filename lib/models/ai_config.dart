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
      name: 'DeepSeek Flash',
      subtitle: '官方原生视觉模型，性价比极高、国内直连',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://api.deepseek.com',
      model: 'deepseek-flash',
    ),
    AiPreset(
      name: 'Gemini 2.5 Flash',
      subtitle: '速度快、原生视觉与 JSON 稳定',
      providerType: AiProviderType.geminiNative,
      baseUrl: 'https://generativelanguage.googleapis.com',
      model: 'gemini-2.5-flash',
    ),
    AiPreset(
      name: 'OpenAI GPT-4.1-mini',
      subtitle: '高性价比视觉识别',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4.1-mini',
    ),
    AiPreset(
      name: '通义千问 Qwen-VL-Max',
      subtitle: '阿里云百炼（国内直连）',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      model: 'qwen-vl-max-latest',
    ),
    AiPreset(
      name: '豆包 Vision（火山方舟）',
      subtitle: '需替换为你自己的推理接入点 ID',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
      model: 'doubao-1-5-vision-pro-32k-250115',
    ),
    AiPreset(
      name: 'OpenRouter',
      subtitle: '一站式路由多家视觉模型',
      providerType: AiProviderType.openAiCompatible,
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'google/gemini-2.5-flash',
    ),
  ];
}

class AiConfig {
  final AiProviderType providerType;
  final String baseUrl;
  final String apiKey;
  final String model;

  const AiConfig({
    required this.providerType,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  });

  static const AiConfig defaults = AiConfig(
    providerType: AiProviderType.openAiCompatible,
    baseUrl: 'https://api.deepseek.com',
    apiKey: '',
    model: 'deepseek-flash',
  );

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  AiConfig copyWith({
    AiProviderType? providerType,
    String? baseUrl,
    String? apiKey,
    String? model,
  }) {
    return AiConfig(
      providerType: providerType ?? this.providerType,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
    );
  }

  Map<String, dynamic> toJson() => {
        'providerType': providerType.id,
        'baseUrl': baseUrl.trim(),
        'apiKey': apiKey.trim(),
        'model': model.trim(),
      };

  String toJsonString() => jsonEncode(toJson());

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    return AiConfig(
      providerType: AiProviderType.fromId(json['providerType'] as String?),
      baseUrl: (json['baseUrl'] as String?) ?? defaults.baseUrl,
      apiKey: (json['apiKey'] as String?) ?? '',
      model: (json['model'] as String?) ?? defaults.model,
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
}
