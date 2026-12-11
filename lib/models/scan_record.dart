import 'dart:convert';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum RatingLevel {
  preferred,
  general,
  cautious,
  avoid;

  String get id => name;

  String get label {
    switch (this) {
      case RatingLevel.preferred:
        return '优先推荐';
      case RatingLevel.general:
        return '一般推荐';
      case RatingLevel.cautious:
        return '酌情选择';
      case RatingLevel.avoid:
        return '谨慎选择';
    }
  }

  Color get color {
    switch (this) {
      case RatingLevel.preferred:
        return AppColors.safe;
      case RatingLevel.general:
        return AppColors.general;
      case RatingLevel.cautious:
        return AppColors.caution;
      case RatingLevel.avoid:
        return AppColors.danger;
    }
  }

  Color get backgroundColor {
    switch (this) {
      case RatingLevel.preferred:
        return AppColors.safeBg;
      case RatingLevel.general:
        return AppColors.generalBg;
      case RatingLevel.cautious:
        return AppColors.cautionBg;
      case RatingLevel.avoid:
        return AppColors.dangerBg;
    }
  }

  static RatingLevel fromStringOrScore(String? raw, int score) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized == 'preferred' || normalized.contains('优先')) {
      return RatingLevel.preferred;
    }
    if (normalized == 'general' || normalized.contains('一般')) {
      return RatingLevel.general;
    }
    if (normalized == 'cautious' || normalized.contains('酌情')) {
      return RatingLevel.cautious;
    }
    if (normalized == 'avoid' || normalized.contains('谨慎') || normalized.contains('不推荐')) {
      return RatingLevel.avoid;
    }
    if (score >= 82) return RatingLevel.preferred;
    if (score >= 68) return RatingLevel.general;
    if (score >= 52) return RatingLevel.cautious;
    return RatingLevel.avoid;
  }
}

class Highlights {
  final List<String> warnings;
  final List<String> cautions;
  final List<String> positives;

  const Highlights({
    this.warnings = const [],
    this.cautions = const [],
    this.positives = const [],
  });

  factory Highlights.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const Highlights();
    return Highlights(
      warnings: _readStringList(json['warnings']),
      cautions: _readStringList(json['cautions']),
      positives: _readStringList(json['positives']),
    );
  }

  Map<String, dynamic> toJson() => {
        'warnings': warnings,
        'cautions': cautions,
        'positives': positives,
      };
}

class PersonalizedAdvice {
  final String verdict;
  final List<String> matchedAllergens;
  final List<String> matchedAvoidList;
  final List<String> tips;

  const PersonalizedAdvice({
    this.verdict = '',
    this.matchedAllergens = const [],
    this.matchedAvoidList = const [],
    this.tips = const [],
  });

  factory PersonalizedAdvice.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PersonalizedAdvice();
    return PersonalizedAdvice(
      verdict: _readString(json['verdict']),
      matchedAllergens: _readStringList(json['matchedAllergens']),
      matchedAvoidList: _readStringList(json['matchedAvoidList']),
      tips: _readStringList(json['tips']),
    );
  }

  Map<String, dynamic> toJson() => {
        'verdict': verdict,
        'matchedAllergens': matchedAllergens,
        'matchedAvoidList': matchedAvoidList,
        'tips': tips,
      };
}

class IngredientGroup {
  final String title;
  final String subtitle;
  final String riskLevel; // high, medium, low, safe
  final int count;

  const IngredientGroup({
    required this.title,
    required this.subtitle,
    required this.riskLevel,
    required this.count,
  });

  factory IngredientGroup.fromJson(Map<String, dynamic> json) {
    return IngredientGroup(
      title: _readString(json['title'], fallback: '其他配料'),
      subtitle: _readString(json['subtitle']),
      riskLevel: _readString(json['riskLevel'], fallback: 'low'),
      count: _readInt(json['count'], fallback: 1),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'subtitle': subtitle,
        'riskLevel': riskLevel,
        'count': count,
      };
}

class IngredientItem {
  final String name;
  final String category;
  final String riskLevel; // high, medium, low, safe
  final bool isKeyFocus;
  final String explanation;

  const IngredientItem({
    required this.name,
    required this.category,
    required this.riskLevel,
    required this.isKeyFocus,
    required this.explanation,
  });

  factory IngredientItem.fromJson(Map<String, dynamic> json) {
    final risk = _readString(json['riskLevel'], fallback: 'safe');
    return IngredientItem(
      name: _readString(json['name'], fallback: '未知成分'),
      category: _readString(json['category'], fallback: '常规配料'),
      riskLevel: risk,
      isKeyFocus: json['isKeyFocus'] is bool
          ? json['isKeyFocus'] as bool
          : (risk == 'high' || risk == 'medium'),
      explanation: _readString(json['explanation']),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'category': category,
        'riskLevel': riskLevel,
        'isKeyFocus': isKeyFocus,
        'explanation': explanation,
      };
}

class NutritionItem {
  final String key; // energy, protein, fat, saturated_fat, carbs, sugar, sodium, fiber
  final String name;
  final double value;
  final String unit; // kcal, kJ, g, mg
  final double? nrvPercent;
  final String level; // very_high, high, medium, low, zero
  final String analogy;

  const NutritionItem({
    required this.key,
    required this.name,
    required this.value,
    required this.unit,
    this.nrvPercent,
    required this.level,
    this.analogy = '',
  });

  factory NutritionItem.fromJson(Map<String, dynamic> json) {
    final rawKey = _readString(json['key']).toLowerCase();
    final rawName = _readString(json['name']);
    var val = _readDouble(json['value']);
    var unit = _readString(json['unit'], fallback: 'g');

    // Normalize kJ -> kcal automatically for energy consistency.
    if ((rawKey == 'energy' || rawName.contains('能量')) &&
        unit.toLowerCase() == 'kj') {
      val = double.parse((val / 4.184).toStringAsFixed(0));
      unit = 'kcal';
    }

    return NutritionItem(
      key: rawKey.isNotEmpty ? rawKey : _inferNutritionKey(rawName),
      name: rawName.isNotEmpty ? rawName : '营养项',
      value: val,
      unit: unit,
      nrvPercent: json['nrvPercent'] != null
          ? _readDouble(json['nrvPercent'])
          : null,
      level: _readString(json['level'], fallback: 'medium').toLowerCase(),
      analogy: _readString(json['analogy']),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'name': name,
        'value': value,
        'unit': unit,
        'nrvPercent': nrvPercent,
        'level': level,
        'analogy': analogy,
      };

  static String _inferNutritionKey(String name) {
    if (name.contains('能量') || name.contains('热量')) return 'energy';
    if (name.contains('蛋白')) return 'protein';
    if (name.contains('饱和')) return 'saturated_fat';
    if (name.contains('反式')) return 'trans_fat';
    if (name.contains('脂肪')) return 'fat';
    if (name.contains('碳水')) return 'carbs';
    if (name.contains('糖')) return 'sugar';
    if (name.contains('钠')) return 'sodium';
    if (name.contains('纤维')) return 'fiber';
    return 'other';
  }
}

class NutritionInfo {
  final String summary;
  final String basis;
  final List<NutritionItem> items;

  const NutritionInfo({
    this.summary = '',
    this.basis = '每 100g',
    this.items = const [],
  });

  factory NutritionInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const NutritionInfo();
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => NutritionItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <NutritionItem>[];
    return NutritionInfo(
      summary: _readString(json['summary']),
      basis: _readString(json['basis'], fallback: '每 100g'),
      items: items,
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'basis': basis,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class RawNutritionRow {
  final String name;
  final String value;
  final String nrv;

  const RawNutritionRow({
    required this.name,
    required this.value,
    this.nrv = '',
  });

  factory RawNutritionRow.fromJson(Map<String, dynamic> json) {
    final rawNrv = _readString(json['nrv']);
    final fallbackNrv = json['nrvPercent'] != null
        ? '${_readString(json['nrvPercent']).replaceAll('%', '')}%'
        : '';
    return RawNutritionRow(
      name: _readString(json['name'], fallback: '营养项'),
      value: _readString(json['value']),
      nrv: rawNrv.isNotEmpty ? rawNrv : fallbackNrv,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'value': value,
        'nrv': nrv,
      };
}

class EatingScenario {
  final String title;
  final String advice;

  const EatingScenario({
    required this.title,
    required this.advice,
  });

  factory EatingScenario.fromJson(Map<String, dynamic> json) {
    return EatingScenario(
      title: _readString(json['title'], fallback: '食用建议'),
      advice: _readString(json['advice']),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'advice': advice,
      };
}

class IngredientAnalysis {
  final String productName;
  final String category;
  final int score;
  final RatingLevel ratingLevel;
  final String oneLineSummary;
  final String peerComparison;
  final Highlights highlights;
  final PersonalizedAdvice personalizedAdvice;
  final List<IngredientGroup> ingredientGroups;
  final List<IngredientItem> ingredients;
  final List<String> allergens;
  final NutritionInfo nutrition;
  final List<EatingScenario> scenarios;
  final String rawIngredientsText;
  final List<RawNutritionRow> rawNutritionRows;

  const IngredientAnalysis({
    required this.productName,
    required this.category,
    required this.score,
    required this.ratingLevel,
    required this.oneLineSummary,
    this.peerComparison = '',
    required this.highlights,
    required this.personalizedAdvice,
    required this.ingredientGroups,
    required this.ingredients,
    required this.allergens,
    required this.nutrition,
    required this.scenarios,
    this.rawIngredientsText = '',
    this.rawNutritionRows = const [],
  });

  String get displayRawIngredientsText {
    final trimmed = rawIngredientsText.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (ingredients.isEmpty) return '';
    return ingredients.map((e) => e.name).join('、');
  }

  List<RawNutritionRow> get displayRawNutritionRows {
    if (rawNutritionRows.isNotEmpty) return rawNutritionRows;
    if (nutrition.items.isEmpty) return const [];
    return nutrition.items.map((item) {
      final formattedVal = item.value == item.value.roundToDouble()
          ? item.value.toStringAsFixed(0)
          : item.value.toStringAsFixed(1);
      final nrvText =
          item.nrvPercent != null ? '${item.nrvPercent!.round()}%' : '';
      return RawNutritionRow(
        name: item.name,
        value: '$formattedVal ${item.unit}',
        nrv: nrvText,
      );
    }).toList();
  }

  IngredientAnalysis copyWith({String? productName}) {
    return IngredientAnalysis(
      productName: productName ?? this.productName,
      category: category,
      score: score,
      ratingLevel: ratingLevel,
      oneLineSummary: oneLineSummary,
      peerComparison: peerComparison,
      highlights: highlights,
      personalizedAdvice: personalizedAdvice,
      ingredientGroups: ingredientGroups,
      ingredients: ingredients,
      allergens: allergens,
      nutrition: nutrition,
      scenarios: scenarios,
      rawIngredientsText: rawIngredientsText,
      rawNutritionRows: rawNutritionRows,
    );
  }

  factory IngredientAnalysis.fromJson(Map<String, dynamic> json) {
    final score = _readInt(json['score'], fallback: 65).clamp(0, 100);
    final rating = RatingLevel.fromStringOrScore(
      _readString(json['ratingLevel']).isNotEmpty
          ? _readString(json['ratingLevel'])
          : _readString(json['ratingLabel']),
      score,
    );

    final rawGroups = json['ingredientGroups'];
    final groups = rawGroups is List
        ? rawGroups
            .whereType<Map>()
            .map((e) => IngredientGroup.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <IngredientGroup>[];

    final rawIngredients = json['ingredients'];
    final ingredients = rawIngredients is List
        ? rawIngredients
            .whereType<Map>()
            .map((e) => IngredientItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <IngredientItem>[];

    final rawScenarios = json['scenarios'];
    final scenarios = rawScenarios is List
        ? rawScenarios
            .whereType<Map>()
            .map((e) => EatingScenario.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <EatingScenario>[];

    final rawNutRows = json['rawNutritionRows'];
    final rawNutritionRows = rawNutRows is List
        ? rawNutRows
            .whereType<Map>()
            .map((e) => RawNutritionRow.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.name.isNotEmpty || e.value.isNotEmpty)
            .toList()
        : <RawNutritionRow>[];

    return IngredientAnalysis(
      productName: _readString(json['productName'], fallback: '未命名食品'),
      category: _readString(json['category'], fallback: '包装食品'),
      score: score,
      ratingLevel: rating,
      oneLineSummary: _readString(
        json['oneLineSummary'],
        fallback: '已完成配料表与营养成分分析，点击查看详情。',
      ),
      peerComparison: _readString(json['peerComparison']),
      highlights: Highlights.fromJson(
        json['highlights'] is Map
            ? Map<String, dynamic>.from(json['highlights'] as Map)
            : null,
      ),
      personalizedAdvice: PersonalizedAdvice.fromJson(
        json['personalizedAdvice'] is Map
            ? Map<String, dynamic>.from(json['personalizedAdvice'] as Map)
            : null,
      ),
      ingredientGroups: groups,
      ingredients: ingredients,
      allergens: _readStringList(json['allergens']),
      nutrition: NutritionInfo.fromJson(
        json['nutrition'] is Map
            ? Map<String, dynamic>.from(json['nutrition'] as Map)
            : null,
      ),
      scenarios: scenarios,
      rawIngredientsText: _readString(json['rawIngredientsText']),
      rawNutritionRows: rawNutritionRows,
    );
  }

  Map<String, dynamic> toJson() => {
        'productName': productName,
        'category': category,
        'score': score,
        'ratingLevel': ratingLevel.id,
        'ratingLabel': ratingLevel.label,
        'oneLineSummary': oneLineSummary,
        'peerComparison': peerComparison,
        'highlights': highlights.toJson(),
        'personalizedAdvice': personalizedAdvice.toJson(),
        'ingredientGroups': ingredientGroups.map((e) => e.toJson()).toList(),
        'ingredients': ingredients.map((e) => e.toJson()).toList(),
        'allergens': allergens,
        'nutrition': nutrition.toJson(),
        'scenarios': scenarios.map((e) => e.toJson()).toList(),
        'rawIngredientsText': rawIngredientsText,
        'rawNutritionRows': rawNutritionRows.map((e) => e.toJson()).toList(),
      };
}

class ScanRecord {
  final String id;
  final String productName;
  final int score;
  final RatingLevel ratingLevel;
  final String oneLineSummary;
  final List<String> imagePaths;
  final IngredientAnalysis analysis;
  final bool isFavorite;
  final DateTime createdAt;
  final String userNote;

  const ScanRecord({
    required this.id,
    required this.productName,
    required this.score,
    required this.ratingLevel,
    required this.oneLineSummary,
    required this.imagePaths,
    required this.analysis,
    required this.isFavorite,
    required this.createdAt,
    this.userNote = '',
  });

  ScanRecord copyWith({
    String? productName,
    IngredientAnalysis? analysis,
    bool? isFavorite,
    List<String>? imagePaths,
    String? userNote,
  }) {
    final nextAnalysis = analysis ??
        (productName != null
            ? this.analysis.copyWith(productName: productName)
            : this.analysis);
    return ScanRecord(
      id: id,
      productName: productName ?? nextAnalysis.productName,
      score: nextAnalysis.score,
      ratingLevel: nextAnalysis.ratingLevel,
      oneLineSummary: nextAnalysis.oneLineSummary,
      imagePaths: imagePaths ?? this.imagePaths,
      analysis: nextAnalysis,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt,
      userNote: userNote ?? this.userNote,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'product_name': productName,
        'score': score,
        'rating_level': ratingLevel.id,
        'one_line_summary': oneLineSummary,
        'image_paths_json': jsonEncode(imagePaths),
        'analysis_json': jsonEncode(analysis.toJson()),
        'is_favorite': isFavorite ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'user_note': userNote,
      };

  factory ScanRecord.fromDbMap(Map<String, dynamic> map) {
    final analysisDecoded =
        jsonDecode(map['analysis_json'] as String) as Map<String, dynamic>;
    final analysis = IngredientAnalysis.fromJson(analysisDecoded);
    final rawPaths = jsonDecode(map['image_paths_json'] as String? ?? '[]');
    final paths = rawPaths is List
        ? rawPaths.map((e) => e.toString()).toList()
        : <String>[];

    final score = (map['score'] as int?) ?? analysis.score;
    return ScanRecord(
      id: map['id'] as String,
      productName: (map['product_name'] as String?) ?? analysis.productName,
      score: score,
      ratingLevel: RatingLevel.fromStringOrScore(
        map['rating_level'] as String?,
        score,
      ),
      oneLineSummary:
          (map['one_line_summary'] as String?) ?? analysis.oneLineSummary,
      imagePaths: paths,
      analysis: analysis,
      isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      userNote: (map['user_note'] as String?) ?? '',
    );
  }
}

class IngredientStat {
  final String name;
  final int count;
  final String riskLevel;

  const IngredientStat({
    required this.name,
    required this.count,
    required this.riskLevel,
  });
}

String _readString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

int _readInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9.\-]'), '');
    final parsed = double.tryParse(cleaned);
    if (parsed != null) return parsed.round();
  }
  return fallback;
}

double _readDouble(dynamic value, {double fallback = 0}) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9.\-]'), '');
    final parsed = double.tryParse(cleaned);
    if (parsed != null) return parsed;
  }
  return fallback;
}

List<String> _readStringList(dynamic value) {
  if (value is List) {
    return value
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  return const [];
}
