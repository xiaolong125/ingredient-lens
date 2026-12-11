import 'dart:convert';

class HealthProfile {
  final String nickname;
  final List<String> goals;
  final List<String> allergens;
  final List<String> customAllergens;
  final List<String> hiddenPresetAllergens;
  final List<String> avoidIngredients;
  final List<String> customAvoidIngredients;
  final List<String> hiddenPresetAvoidIngredients;
  final String notes;

  const HealthProfile({
    this.nickname = '我',
    this.goals = const [],
    this.allergens = const [],
    this.customAllergens = const [],
    this.hiddenPresetAllergens = const [],
    this.avoidIngredients = const [],
    this.customAvoidIngredients = const [],
    this.hiddenPresetAvoidIngredients = const [],
    this.notes = '',
  });

  static const List<String> presetGoals = [
    '控糖减糖',
    '控钠低盐',
    '减脂控卡',
    '高蛋白健身',
    '干净配料/少添加剂',
    '控饱和/反式脂肪',
    '控咖啡因',
    '儿童安全',
    '孕期注意',
  ];

  static const List<String> presetAllergens = [
    '麸质',
    '乳制品',
    '蛋类',
    '大豆',
    '花生',
    '坚果',
    '海鲜',
    '芝麻',
  ];

  static const List<String> presetAvoidIngredients = [
    '反式脂肪酸',
    '代可可脂',
    '起酥油',
    '人造奶油',
    '果葡糖浆',
    '阿斯巴甜',
    '焦亚硫酸钠',
    '苯甲酸钠',
    '亚硝酸钠',
    '味精',
  ];

  bool get isEmpty =>
      goals.isEmpty &&
      allergens.isEmpty &&
      avoidIngredients.isEmpty &&
      notes.trim().isEmpty;

  HealthProfile copyWith({
    String? nickname,
    List<String>? goals,
    List<String>? allergens,
    List<String>? customAllergens,
    List<String>? hiddenPresetAllergens,
    List<String>? avoidIngredients,
    List<String>? customAvoidIngredients,
    List<String>? hiddenPresetAvoidIngredients,
    String? notes,
  }) {
    return HealthProfile(
      nickname: nickname ?? this.nickname,
      goals: goals ?? this.goals,
      allergens: allergens ?? this.allergens,
      customAllergens: customAllergens ?? this.customAllergens,
      hiddenPresetAllergens:
          hiddenPresetAllergens ?? this.hiddenPresetAllergens,
      avoidIngredients: avoidIngredients ?? this.avoidIngredients,
      customAvoidIngredients:
          customAvoidIngredients ?? this.customAvoidIngredients,
      hiddenPresetAvoidIngredients:
          hiddenPresetAvoidIngredients ?? this.hiddenPresetAvoidIngredients,
      notes: notes ?? this.notes,
    );
  }

  String toPromptContext() {
    if (isEmpty) {
      return '用户暂未设置特殊健康档案（无个人过敏原、无重点避雷成分），matchedAllergens 和 matchedAvoidList 必须返回空数组 []，请按一般健康成年人标准给出个体化建议。';
    }
    final parts = <String>[];
    if (goals.isNotEmpty) {
      parts.add('健康目标：${goals.join("、")}');
    }
    if (allergens.isNotEmpty) {
      parts.add('个人过敏原（必须重点核对并在 matchedAllergens 中返回命中项）：${allergens.join("、")}');
    } else {
      parts.add('个人过敏原：无（matchedAllergens 必须返回空数组 []）');
    }
    if (avoidIngredients.isNotEmpty) {
      parts.add(
        '重点避雷成分（必须逐一核对配料表并在 matchedAvoidList 中返回命中项）：${avoidIngredients.join("、")}',
      );
    } else {
      parts.add('重点避雷成分：无（matchedAvoidList 必须返回空数组 []）');
    }
    if (notes.trim().isNotEmpty) {
      parts.add('个人补充说明：${notes.trim()}');
    }
    return parts.join('\n');
  }

  Map<String, dynamic> toJson() => {
        'nickname': nickname,
        'goals': goals,
        'allergens': allergens,
        'customAllergens': customAllergens,
        'hiddenPresetAllergens': hiddenPresetAllergens,
        'avoidIngredients': avoidIngredients,
        'customAvoidIngredients': customAvoidIngredients,
        'hiddenPresetAvoidIngredients': hiddenPresetAvoidIngredients,
        'notes': notes,
      };

  String toJsonString() => jsonEncode(toJson());

  factory HealthProfile.fromJson(Map<String, dynamic> json) {
    final allergens = _toStringList(json['allergens']);
    final avoid = _toStringList(json['avoidIngredients']);
    final savedCustomAllergens = _toStringList(json['customAllergens']);
    final savedCustomAvoid = _toStringList(json['customAvoidIngredients']);
    final hiddenAllergens = _toStringList(json['hiddenPresetAllergens'])
        .where((e) => !allergens.contains(e))
        .toList();
    final hiddenAvoid = _toStringList(json['hiddenPresetAvoidIngredients'])
        .where((e) => !avoid.contains(e))
        .toList();

    // Backward compatibility: keep any previously selected custom tags in custom lists.
    final mergedCustomAllergens = {
      ...savedCustomAllergens,
      ...allergens.where((e) => !presetAllergens.contains(e)),
    }.toList();
    final mergedCustomAvoid = {
      ...savedCustomAvoid,
      ...avoid.where((e) => !presetAvoidIngredients.contains(e)),
    }.toList();

    return HealthProfile(
      nickname: (json['nickname'] as String?)?.trim().isNotEmpty == true
          ? (json['nickname'] as String).trim()
          : '我',
      goals: _toStringList(json['goals']),
      allergens: allergens,
      customAllergens: mergedCustomAllergens,
      hiddenPresetAllergens: hiddenAllergens,
      avoidIngredients: avoid,
      customAvoidIngredients: mergedCustomAvoid,
      hiddenPresetAvoidIngredients: hiddenAvoid,
      notes: (json['notes'] as String?) ?? '',
    );
  }

  factory HealthProfile.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const HealthProfile();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return HealthProfile.fromJson(decoded);
      }
    } catch (_) {}
    return const HealthProfile();
  }

  static List<String> _toStringList(dynamic value) {
    if (value is List) {
      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }
}
