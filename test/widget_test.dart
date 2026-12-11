import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ingredient_lens/data/database_helper.dart';
import 'package:ingredient_lens/data/prefs_repository.dart';
import 'package:ingredient_lens/data/sample_data.dart';
import 'package:ingredient_lens/models/ai_config.dart';
import 'package:ingredient_lens/models/compare_record.dart';
import 'package:ingredient_lens/models/health_profile.dart';
import 'package:ingredient_lens/models/scan_record.dart';
import 'package:ingredient_lens/screens/additive_wiki_screen.dart';
import 'package:ingredient_lens/screens/capture_screen.dart';
import 'package:ingredient_lens/screens/compare_screen.dart';
import 'package:ingredient_lens/screens/correction_screen.dart';
import 'package:ingredient_lens/screens/detail_screen.dart';
import 'package:ingredient_lens/screens/discover_screen.dart';
import 'package:ingredient_lens/screens/health_profile_screen.dart';
import 'package:ingredient_lens/screens/settings_screen.dart';
import 'package:ingredient_lens/services/ai_service.dart';
import 'package:ingredient_lens/services/nutrition_helper.dart';
import 'package:ingredient_lens/theme/app_theme.dart';
import 'package:ingredient_lens/widgets/nutrition_card.dart';
import 'package:ingredient_lens/widgets/share_compare_card.dart';
import 'package:ingredient_lens/widgets/share_report_card.dart';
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
      expect(analysis.nutrition.items.first.unit, 'kcal');
      expect(analysis.nutrition.items.first.value, 400);
      // Fallback when rawIngredientsText / rawNutritionRows are omitted
      expect(analysis.displayRawNutritionRows.length, 1);
      expect(analysis.displayRawNutritionRows.first.value, '400 kcal');
    });

    test('parses rawIngredientsText and rawNutritionRows verbatim', () {
      const raw = '''
{
  "productName": "原味豆浆",
  "score": 90,
  "rawIngredientsText": "水、非转基因大豆",
  "rawNutritionRows": [
    {"name": "能量", "value": "140 kJ", "nrv": "2%"},
    {"name": "蛋白质", "value": "2.8 g", "nrv": "5%"}
  ]
}
''';
      final analysis = IngredientAnalysis.fromJson(AiService.extractJsonMap(raw));
      expect(analysis.displayRawIngredientsText, '水、非转基因大豆');
      expect(analysis.displayRawNutritionRows.length, 2);
      expect(analysis.displayRawNutritionRows.first.value, '140 kJ');
      expect(analysis.displayRawNutritionRows.first.nrv, '2%');
    });
  });

  group('Multi-profile AiConfigStore & migration', () {
    test('migrates legacy v1 single config into v2 store seamlessly', () async {
      SharedPreferences.setMockInitialValues({
        'ai_config_v1': const AiConfig(
          providerType: AiProviderType.geminiNative,
          baseUrl: 'https://generativelanguage.googleapis.com',
          apiKey: 'AIzaTestKey123456',
          model: 'gemini-3.5-flash-lite',
        ).toJsonString(),
      });

      final store = await PrefsRepository.instance.loadAiConfigStore();
      expect(store.profiles.length, 1);
      expect(store.activeConfig.apiKey, 'AIzaTestKey123456');
      expect(store.activeConfig.model, 'gemini-3.5-flash-lite');

      // Add a second config and switch between them
      const deepseek = AiConfig(
        id: 'cfg_ds',
        name: 'DeepSeek 备用',
        providerType: AiProviderType.openAiCompatible,
        baseUrl: 'https://api.deepseek.com',
        apiKey: 'sk-test-9999',
        model: 'deepseek-flash',
      );
      final updated = await PrefsRepository.instance
          .upsertAiConfig(deepseek, makeActive: true);
      expect(updated.profiles.length, 2);
      expect(updated.activeConfig.id, 'cfg_ds');

      final switchedBack = await PrefsRepository.instance
          .setActiveAiConfig(store.profiles.first.id);
      expect(switchedBack.activeConfig.model, 'gemini-3.5-flash-lite');

      final afterDelete =
          await PrefsRepository.instance.deleteAiConfig('cfg_ds');
      expect(afterDelete.profiles.length, 1);

      // Deleting the last remaining config is a safe no-op
      final keepLast = await PrefsRepository.instance
          .deleteAiConfig(afterDelete.profiles.first.id);
      expect(keepLast.profiles.length, 1);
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

    test('parses nutrition basis and scales serving portions accurately', () {
      final solid = NutritionHelper.parseBasis('每 100g');
      expect(solid.amount, 100);
      expect(solid.unit, 'g');
      expect(solid.isLiquid, isFalse);

      final liquid = NutritionHelper.parseBasis('每 250mL');
      expect(liquid.amount, 250);
      expect(liquid.unit, 'mL');
      expect(liquid.isLiquid, isTrue);

      const energy = NutritionItem(
        key: 'energy',
        name: '能量',
        value: 552,
        unit: 'kcal',
        nrvPercent: 28,
        level: 'very_high',
      );
      final half = NutritionHelper.scaleItem(energy, 0.5);
      expect(half.value, 276);
      expect(half.nrvPercent, 14);
    });

    test('detects personal allergens and avoid ingredients deterministically',
        () {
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

    test('returns empty allergen/avoid matches when none are checked in profile',
        () {
      final base = SampleData.buildStarterRecord().analysis;
      final withStaleAiMatch = IngredientAnalysis.fromJson({
        ...base.toJson(),
        'personalizedAdvice': {
          'verdict': 'test',
          'matchedAllergens': ['麸质', '花生'],
          'matchedAvoidList': ['人造奶油'],
          'tips': <String>[],
        },
      });
      const emptyProfile = HealthProfile();
      expect(
        NutritionHelper.findMatchedAllergens(withStaleAiMatch, emptyProfile),
        isEmpty,
      );
      expect(
        NutritionHelper.findMatchedAvoidList(withStaleAiMatch, emptyProfile),
        isEmpty,
      );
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
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);
      expect(find.text('要点速览'), findsOneWidget);
      expect(find.text('识别原文核对'), findsOneWidget);
      expect(find.text('纠错重算'), findsOneWidget);
      expect(find.text('识别到的配料表'), findsOneWidget);
      expect(find.text('识别到的营养成分表'), findsOneWidget);
      expect(find.text('2310 kJ'), findsOneWidget);

      // Scroll down to verify the AI follow-up button is reachable and renders
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('展开讲讲 · AI 追问'), findsOneWidget);

      // Scroll back up to tap 个体化建议 tab
      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('个体化建议'));
      await tester.pumpAndSettle();
      expect(find.textContaining('偶尔垫饥'), findsOneWidget);
    });

    testWidgets(
        'SettingsScreen & HealthProfileScreen & CaptureScreen render cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.build(), home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('AI 模型配置'), findsOneWidget);
      expect(find.text('Gemini 3.5 Flash Lite'), findsOneWidget);
      expect(find.text('当前使用'), findsOneWidget);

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

    testWidgets('ShareReportCard renders cleanly without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sample = SampleData.buildStarterRecord();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShareReportCard(
                record: sample,
                matchedAllergens: const ['麸质'],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('配料镜'), findsOneWidget);
      expect(find.text('AI 成分体检卡'), findsOneWidget);
      expect(find.text('70'), findsOneWidget);
      expect(find.text('2310 kJ'), findsOneWidget);
      expect(find.textContaining('命中过敏原：麸质'), findsOneWidget);
      expect(find.text('个体化建议'), findsOneWidget);
      expect(find.text('配料与添加剂拆解'), findsOneWidget);
      expect(find.text('营养成分表与解读'), findsOneWidget);
      expect(find.text('食用场景指南'), findsOneWidget);
    });

    testWidgets(
        'HealthProfileScreen keeps custom allergen visible after unchecking',
        (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: const HealthProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll down to custom allergen input
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, '添加自定义过敏原（如：芒果、蚕豆）'),
        '芒果',
      );
      await tester.tap(find.text('添加').first);
      await tester.pumpAndSettle();

      expect(find.text('芒果'), findsOneWidget);

      // Uncheck '芒果': chip must stay visible (not disappear) and no delete button yet
      await tester.tap(find.widgetWithText(FilterChip, '芒果'));
      await tester.pumpAndSettle();
      expect(find.text('芒果'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);

      // Long-press a default allergen ('花生'): enters iOS-style jiggle edit mode
      await tester.longPress(find.widgetWithText(FilterChip, '花生'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('完成'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsWidgets);

      // Delete the custom allergen '芒果' (last close icon in the allergens wrap)
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('芒果'), findsNothing);

      // Delete the first default allergen ('麸质') and verify '恢复默认' appears
      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('麸质'), findsNothing);
      expect(find.text('恢复默认'), findsOneWidget);

      // Tap '完成' to exit edit mode
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.text('完成'), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('NutritionCard scales values interactively by serving portion',
        (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sample = SampleData.buildStarterRecord();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: NutritionCard(nutrition: sample.analysis.nutrition),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('552 大卡'), findsOneWidget);
      await tester.tap(find.text('50g'));
      await tester.pumpAndSettle();
      expect(find.textContaining('276 大卡'), findsOneWidget);
      expect(find.text('恢复基准'), findsOneWidget);
    });

    testWidgets('CompareScreen renders multi-product PK report without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final recordA = SampleData.buildStarterRecord();
      final recordB = recordA.copyWith(
        productName: '原味全麦苏打饼干',
        analysis: IngredientAnalysis.fromJson({
          ...recordA.analysis.toJson(),
          'productName': '原味全麦苏打饼干',
          'score': 86,
          'ratingLevel': 'preferred',
        }),
      );
      final recordC = recordA.copyWith(
        productName: '海盐芝士薄脆',
        analysis: IngredientAnalysis.fromJson({
          ...recordA.analysis.toJson(),
          'productName': '海盐芝士薄脆',
          'score': 62,
          'ratingLevel': 'cautious',
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: CompareScreen(records: [recordA, recordB, recordC]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 款商品 PK 对比'), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);
      expect(find.text('得分领先'), findsOneWidget);
      expect(find.text('AI 选品裁判'), findsOneWidget);
      expect(find.text('核心指标 PK'), findsOneWidget);

      // Verify multi-product CompareRecord round-trip serialization and saved AI verdict restoration
      final saved = CompareRecord(
        id: 'cmp_test_1',
        records: [recordA, recordB, recordC],
        aiVerdict: '首选推荐：商品 B（原味全麦苏打饼干） > 商品 A > 商品 C。',
        createdAt: DateTime(2026, 12, 10, 18, 0),
        updatedAt: DateTime(2026, 12, 10, 18, 5),
      );
      final restored = CompareRecord.fromDbMap(saved.toDbMap());
      expect(restored.id, 'cmp_test_1');
      expect(restored.records.length, 3);
      expect(restored.aiVerdict, contains('首选推荐：商品 B'));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: CompareScreen.fromSaved(
            restored,
            key: const ValueKey('saved_compare'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('首选推荐：商品 B'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShareCompareCard(
                records: [recordA, recordB, recordC],
                profile: const HealthProfile(),
                aiVerdict: restored.aiVerdict,
                timestamp: restored.updatedAt,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 款商品 PK 对比卡'), findsOneWidget);
      expect(find.text('AI 选品裁判结论'), findsOneWidget);
      expect(find.text('一句话总评'), findsOneWidget);
      expect(find.text('要点与重点成分对比'), findsOneWidget);
    });

    testWidgets(
        'CorrectionScreen pre-fills raw data and supports adding/removing rows',
        (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sample = SampleData.buildStarterRecord();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: CorrectionScreen(record: sample),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('识别纠错与重算'), findsOneWidget);
      expect(find.text('2310 kJ'), findsOneWidget);

      final initialDeleteIcons =
          tester.widgetList(find.byIcon(Icons.remove_circle_outline)).length;
      await tester.drag(find.byType(ListView), const Offset(0, -450));
      await tester.pumpAndSettle();

      await tester.tap(find.text('添加营养项'));
      await tester.pumpAndSettle();
      expect(
        tester.widgetList(find.byIcon(Icons.remove_circle_outline)).length,
        initialDeleteIcons + 1,
      );
      expect(find.text('按修正内容重新 AI 分析'), findsOneWidget);
    });

    testWidgets('AdditiveWikiScreen searches offline entries by alias cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: const AdditiveWikiScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('离线添加剂速查'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '小苏打');
      await tester.pumpAndSettle();
      expect(find.text('碳酸氢钠'), findsOneWidget);
    });

    testWidgets('DiscoverScreen renders setup card cleanly when unconfigured',
        (tester) async {
      SharedPreferences.setMockInitialValues({'community_server_url_v1': ''});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: const DiscoverScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('发现榜单'), findsOneWidget);
      expect(find.text('连接你的社区榜单服务器'), findsOneWidget);
      expect(find.text('配置 VPS 服务器地址'), findsOneWidget);
    });
  });
}
