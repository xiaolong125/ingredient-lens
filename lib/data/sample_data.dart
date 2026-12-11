import '../models/scan_record.dart';

class SampleData {
  static ScanRecord buildStarterRecord() {
    const analysis = IngredientAnalysis(
      productName: '示例 · 低糖奶盐苏打饼干',
      category: '发酵饼干',
      score: 70,
      ratingLevel: RatingLevel.general,
      oneLineSummary: '配料整体简洁，添加糖极低且反式脂肪为 0，但含人造奶油、脂肪与钠含量偏高。',
      peerComparison: '略高于同类苏打饼干平均得分',
      highlights: Highlights(
        warnings: [
          '高盐风险，每 100g 含钠 684mg（约占每日参考值 34%）',
          '高脂风险，每 100g 含脂肪 33.1g',
          '饱和脂肪含量高，每 100g 含 15.1g，占每日参考值 76%',
        ],
        cautions: [
          '配料以精制小麦粉和油脂为主，营养密度偏低',
          '含人造奶油，建议控制单次食用份量',
        ],
        positives: [
          '反式脂肪酸为 0g',
          '添加糖含量低，每 100g 含糖 1.0g',
          '仅含常规安全膨松剂，无人工色素与防腐剂',
        ],
      ),
      personalizedAdvice: PersonalizedAdvice(
        verdict: '可作为偶尔垫饥的咸口加餐，但高脂高钠，减脂或控盐期不建议整包食用。',
        matchedAllergens: [],
        matchedAvoidList: [],
        tips: [
          '若处于控盐或控脂阶段，单次建议控制在 2~3 片（约 30g）以内。',
          '可在右上角「健康档案」中设置你的过敏原与忌口黑名单，后续拍照会自动高亮提醒。',
        ],
      ),
      ingredientGroups: [
        IngredientGroup(
          title: '含饱和脂肪来源',
          subtitle: '含人造奶油与精炼植物油，过量摄入易增加血脂负担',
          riskLevel: 'medium',
          count: 2,
        ),
        IngredientGroup(
          title: '含常规食品添加剂',
          subtitle: '碳酸氢钠、磷酸氢钙均为国标合规膨松剂，正常食用风险低',
          riskLevel: 'low',
          count: 2,
        ),
        IngredientGroup(
          title: '基础谷物与发酵配料',
          subtitle: '小麦粉、食用盐、干酵母、低聚异麦芽糖等常规基础配料',
          riskLevel: 'safe',
          count: 4,
        ),
      ],
      ingredients: [
        IngredientItem(
          name: '人造奶油',
          category: '油脂',
          riskLevel: 'medium',
          isKeyFocus: true,
          explanation: '赋予饼干酥脆与奶香味，饱和脂肪酸比例较高，需控制摄入量。',
        ),
        IngredientItem(
          name: '食用植物油',
          category: '油脂',
          riskLevel: 'low',
          isKeyFocus: true,
          explanation: '未标注具体油种（可能含棕榈油等饱和脂肪较高的油脂）。',
        ),
        IngredientItem(
          name: '碳酸氢钠',
          category: '食品添加剂（膨松剂）',
          riskLevel: 'low',
          isKeyFocus: true,
          explanation: '俗称小苏打，常见安全膨松剂与酸度调节剂，同时会贡献部分钠含量。',
        ),
        IngredientItem(
          name: '磷酸氢钙',
          category: '食品添加剂（膨松剂）',
          riskLevel: 'low',
          isKeyFocus: true,
          explanation: '合规食品添加剂，用于调节面团酥松度，正常摄入安全性高。',
        ),
        IngredientItem(
          name: '小麦粉',
          category: '主料',
          riskLevel: 'safe',
          isKeyFocus: false,
          explanation: '主要碳水化合物来源，含麸质，精制面粉升糖速度相对较快。',
        ),
        IngredientItem(
          name: '食用盐',
          category: '调味料',
          riskLevel: 'low',
          isKeyFocus: true,
          explanation: '提供奶盐风味，是产品高钠的主要来源之一。',
        ),
        IngredientItem(
          name: '低聚异麦芽糖',
          category: '益生元/代糖',
          riskLevel: 'safe',
          isKeyFocus: false,
          explanation: '甜度温和的功能性低聚糖，有助肠道有益菌增殖，不直接等同于精制白砂糖。',
        ),
        IngredientItem(
          name: '干酵母',
          category: '发酵剂',
          riskLevel: 'safe',
          isKeyFocus: false,
          explanation: '用于面团发酵，提升饼干风味与消化友好度。',
        ),
      ],
      allergens: ['麸质', '乳制品', '大豆', '蛋类'],
      nutrition: NutritionInfo(
        summary: '该产品高能量、高脂肪、高碳水、高钠，蛋白质含量中等，无反式脂肪酸。',
        basis: '每 100g',
        items: [
          NutritionItem(
            key: 'energy',
            name: '能量',
            value: 552,
            unit: 'kcal',
            nrvPercent: 28,
            level: 'very_high',
          ),
          NutritionItem(
            key: 'protein',
            name: '蛋白质',
            value: 7.3,
            unit: 'g',
            nrvPercent: 12,
            level: 'medium',
          ),
          NutritionItem(
            key: 'fat',
            name: '脂肪',
            value: 33.1,
            unit: 'g',
            nrvPercent: 55,
            level: 'very_high',
          ),
          NutritionItem(
            key: 'saturated_fat',
            name: '饱和脂肪',
            value: 15.1,
            unit: 'g',
            nrvPercent: 76,
            level: 'very_high',
          ),
          NutritionItem(
            key: 'carbs',
            name: '碳水化合物',
            value: 56.6,
            unit: 'g',
            nrvPercent: 19,
            level: 'high',
          ),
          NutritionItem(
            key: 'sugar',
            name: '糖',
            value: 1.0,
            unit: 'g',
            level: 'low',
          ),
          NutritionItem(
            key: 'sodium',
            name: '钠',
            value: 684,
            unit: 'mg',
            nrvPercent: 34,
            level: 'very_high',
          ),
        ],
      ),
      scenarios: [
        EatingScenario(
          title: '上午加餐',
          advice: '建议上午 10 点左右吃 2~3 片（约 30g），搭配无糖豆浆或温牛奶，能缓解饥饿感并避免脂肪摄入过多。',
        ),
        EatingScenario(
          title: '加班应急',
          advice: '加班能量不足时可控制在 3~4 片（约 40g），搭配无糖乌龙茶或黑咖啡，不建议长期替代正餐。',
        ),
        EatingScenario(
          title: '户外休闲',
          advice: '外出徒步或通勤可随身携带小包，每次 2~3 片配白开水或淡茶，高血脂及控盐人群需适当减量。',
        ),
      ],
      rawIngredientsText:
          '小麦粉、人造奶油、食用植物油、食用盐、低聚异麦芽糖、干酵母、食品添加剂（碳酸氢钠、磷酸氢钙）',
      rawNutritionRows: [
        RawNutritionRow(name: '能量', value: '2310 kJ', nrv: '28%'),
        RawNutritionRow(name: '蛋白质', value: '7.3 g', nrv: '12%'),
        RawNutritionRow(name: '脂肪', value: '33.1 g', nrv: '55%'),
        RawNutritionRow(name: '— 饱和脂肪酸', value: '15.1 g', nrv: '76%'),
        RawNutritionRow(name: '— 反式脂肪酸', value: '0 g', nrv: ''),
        RawNutritionRow(name: '碳水化合物', value: '56.6 g', nrv: '19%'),
        RawNutritionRow(name: '— 糖', value: '1.0 g', nrv: ''),
        RawNutritionRow(name: '钠', value: '684 mg', nrv: '34%'),
      ],
    );

    return ScanRecord(
      id: 'sample_soda_cracker_001',
      productName: analysis.productName,
      score: analysis.score,
      ratingLevel: analysis.ratingLevel,
      oneLineSummary: analysis.oneLineSummary,
      imagePaths: const [],
      analysis: analysis,
      isFavorite: false,
      createdAt: DateTime.now(),
      userNote: '这是一条内置示例记录，可在首页左滑删除',
    );
  }
}
