import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ingredient_lens/data/database_helper.dart';
import 'package:ingredient_lens/data/sample_data.dart';
import 'package:ingredient_lens/models/health_profile.dart';
import 'package:ingredient_lens/models/scan_record.dart';
import 'package:ingredient_lens/screens/capture_screen.dart';
import 'package:ingredient_lens/screens/detail_screen.dart';
import 'package:ingredient_lens/screens/health_profile_screen.dart';
import 'package:ingredient_lens/screens/settings_screen.dart';
import 'package:ingredient_lens/services/ai_service.dart';
import 'package:ingredient_lens/services/nutrition_helper.dart';
import 'package:ingredient_lens/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AiService JSON extraction & parsing', () {
    test('extracts JSON wrapped in markdown code fences', () {
      const raw = '''
Here is the result:
```json
{
  "productName": "测试燕麦饼干",
  "score": "84",
  "oneLineSummary": "高纤低糖",
  "nutrition": {
    "basis": "每 100g",
    "items": [
      {"key": "energy", "name": "能量", "value": "1674", "unit": "kJ", "level": "medium"}
    ]
  }
}
```
''';
      final map = AiService.extractJsonMap(raw);
      final analysis = IngredientAnalysis.fromJson(map);
      expect(analysis.productName, '测试燕麦饼干');
      expect(analysis.score, 84);
      expect(analysis.ratingLevel, RatingLevel.preferred);
      // 1674 kJ / 4.184 ≈ 400 kcal
      expect(analysis.nutrition.items.first.unit, 'kcal');
      expect(analysis.nutrition.items.first.value, 400);
    });
  });

  group('NutritionHelper analogies & personal alert matching', () {
    test('builds intuitive Chinese food analogies', () {
      const energy = NutritionItem(
        key: 'energy',
        name: '能量',
        value: 552,
        unit: 'kcal',
        level: 'very_high',
      );
      final text = NutritionHelper.buildAnalogy(energy);
      expect(text, contains('552 大卡'));
      expect(text, contains('2.8 碗米饭'));

      const sodium = NutritionItem(
        key: 'sodium',
        name: '钠',
        value: 684,
        unit: 'mg',
        level: 'very_high',
      );
      expect(NutritionHelper.buildAnalogy(sodium), contains('包榨菜'));
    });

    test('detects personal allergens and avoid ingredients deterministically', () {
      final sample = SampleData.buildStarterRecord();
      const profile = HealthProfile(
        allergens: ['麸质', '花生'],
        avoidIngredients: ['人造奶油', '阿斯巴甜'],
      );
      final matchedAllergens =
          NutritionHelper.findMatchedAllergens(sample.analysis, profile);
      final matchedAvoid =
          NutritionHelper.findMatchedAvoidList(sample.analysis, profile);
      expect(matchedAllergens, contains('麸质'));
      expect(matchedAllergens, isNot(contains('花生')));
      expect(matchedAvoid, contains('人造奶油'));
      expect(matchedAvoid, isNot(contains('阿斯巴甜')));
    });

    test('aggregates key-focus ingredient stats', () {
      final sample = SampleData.buildStarterRecord();
      final stats = DatabaseHelper.computeKeyIngredientStats([sample, sample]);
      final margarine = stats.firstWhere((e) => e.name == '人造奶油');
      expect(margarine.count, 2);
    });
  });

  group('Screen widget smoke tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('DetailScreen renders full report without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sample = SampleData.buildStarterRecord();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: DetailScreen(record: sample),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('70'), findsOneWidget);
      expect(find.text('一般推荐'), findsOneWidget);
      expect(find.text('要点速览'), findsOneWidget);
      expect(find.text('展开讲讲 · AI 追问'), findsOneWidget);

      await tester.tap(find.text('个体化建议'));
      await tester.pumpAndSettle();
      expect(find.textContaining('偶尔垫饥'), findsOneWidget);
    });

    testWidgets('SettingsScreen & HealthProfileScreen & CaptureScreen render cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('AI 模型设置'), findsOneWidget);
      expect(find.text('DeepSeek Flash'), findsOneWidget);
      expect(find.text('Gemini 2.5 Flash'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const HealthProfileScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('个人健康档案'), findsOneWidget);
      expect(find.text('控糖减糖'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const CaptureScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('拍照识成分'), findsOneWidget);
    });
  });
}
