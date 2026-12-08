import 'dart:convert';

class HealthProfile {
  final String nickname;
  final List<String> goals;
  final List<String> allergens;
  final List<String> avoidIngredients;
  final String notes;

  const HealthProfile({
    this.nickname = '我',
    this.goals = const [],
    this.allergens = const [],
    this.avoidIngredients = const [],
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
    List<String>? avoidIngredients,
    String? notes,
  }) {
    return HealthProfile(
      nickname: nickname ?? this.nickname,
      goals: goals ?? this.goals,
      allergens: allergens ?? this.allergens,
      avoidIngredients: avoidIngredients ?? this.avoidIngredients,
      notes: notes ?? this.notes,
    );
  }

  String toPromptContext() {
    if (isEmpty) {
      return '用户暂未设置特殊健康档案，请按一般健康成年人标准给出个体化建议。';
    }
    final parts = <String>[];
    if (goals.isNotEmpty) {
      parts.add('健康目标：${goals.join("、")}');
    }
    if (allergens.isNotEmpty) {
      parts.add('个人过敏原（必须重点核对并在 matchedAllergens 中返回命中项）：${allergens.join("、")}');
    }
    if (avoidIngredients.isNotEmpty) {
      parts.add(
        '重点避雷成分（必须逐一核对配料表并在 matchedAvoidList 中返回命中项）：${avoidIngredients.join("、")}',
      );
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
        'avoidIngredients': avoidIngredients,
        'notes': notes,
      };

  String toJsonString() => jsonEncode(toJson());

  factory HealthProfile.fromJson(Map<String, dynamic> json) {
    return HealthProfile(
      nickname: (json['nickname'] as String?)?.trim().isNotEmpty == true
          ? (json['nickname'] as String).trim()
          : '我',
      goals: _toStringList(json['goals']),
      allergens: _toStringList(json['allergens']),
      avoidIngredients: _toStringList(json['avoidIngredients']),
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
