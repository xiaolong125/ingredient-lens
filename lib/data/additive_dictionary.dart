class AdditiveEntry {
  final String name;
  final List<String> aliases;
  final String category;
  final String riskLevel; // high, medium, low, safe
  final String functionDesc;
  final String advice;

  const AdditiveEntry({
    required this.name,
    this.aliases = const [],
    required this.category,
    required this.riskLevel,
    required this.functionDesc,
    required this.advice,
  });

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q)) return true;
    if (category.toLowerCase().contains(q)) return true;
    if (functionDesc.toLowerCase().contains(q)) return true;
    for (final a in aliases) {
      if (a.toLowerCase().contains(q)) return true;
    }
    return false;
  }
}

class AdditiveDictionary {
  static const List<String> categories = [
    '全部',
    '防腐剂',
    '甜味剂',
    '油脂与乳化',
    '增稠稳定',
    '膨松与酸度',
    '着色剂',
    '抗氧化剂',
    '增味与香精',
  ];

  static const List<AdditiveEntry> entries = [
    // 防腐剂
    AdditiveEntry(
      name: '脱氢乙酸钠',
      aliases: ['脱氢醋酸钠'],
      category: '防腐剂',
      riskLevel: 'high',
      functionDesc: '广谱防霉防腐剂，曾常用于面包、糕点、腌渍蔬菜。',
      advice: '新国标 GB 2760-2024 已禁止用于面包、糕点等 7 类食品，选购烘焙零食时建议避开。',
    ),
    AdditiveEntry(
      name: '亚硝酸钠',
      aliases: ['亚硝酸盐'],
      category: '防腐剂',
      riskLevel: 'high',
      functionDesc: '护色剂兼防腐剂，常用于火腿肠、培根、腊肉等加工肉制品。',
      advice: '过量摄入或在高温煎炸条件下可能生成亚硝胺类致癌物，儿童与孕妇应尽量少吃含此成分的加工肉。',
    ),
    AdditiveEntry(
      name: '苯甲酸钠',
      aliases: ['安息香酸钠'],
      category: '防腐剂',
      riskLevel: 'medium',
      functionDesc: '常见酸性食品防腐剂，用于酱油、碳酸饮料、果酱等。',
      advice: '在国标限量内合规，但相比山梨酸钾代谢负担略高，儿童零食建议优先选无添加或山梨酸钾替代品。',
    ),
    AdditiveEntry(
      name: '焦亚硫酸钠',
      aliases: ['偏重亚硫酸钠', '二氧化硫'],
      category: '防腐剂',
      riskLevel: 'medium',
      functionDesc: '漂白剂、防腐剂与抗氧化剂，常见于果脯、蜜饯、干果、饼干。',
      advice: '亚硫酸盐类对哮喘或敏感人群可能诱发不适，建议控制摄入频次。',
    ),
    AdditiveEntry(
      name: '山梨酸钾',
      aliases: ['山梨酸'],
      category: '防腐剂',
      riskLevel: 'low',
      functionDesc: '广泛使用的低毒高效防腐剂，抑制霉菌和酵母菌生长。',
      advice: '人体可将其参与正常脂肪酸代谢，是相对温和的常见防腐剂，合规使用安全性高。',
    ),
    AdditiveEntry(
      name: '丙酸钙',
      aliases: ['丙酸钠'],
      category: '防腐剂',
      riskLevel: 'low',
      functionDesc: '面包、糕点常用防霉剂，对霉菌抑制效果好。',
      advice: '安全性较高，人体可正常代谢，但仍建议优先选择短保质期、配料简洁的烘焙产品。',
    ),
    AdditiveEntry(
      name: '双乙酸钠',
      aliases: ['二乙酸钠'],
      category: '防腐剂',
      riskLevel: 'low',
      functionDesc: '防霉防腐剂兼酸味剂，常见于豆干、酱卤肉、调味面制品。',
      advice: '合规限量内安全性较好，但常伴随高盐高油零食出现，需关注整体钠含量。',
    ),
    AdditiveEntry(
      name: '乳酸链球菌素',
      aliases: ['Nisin', '尼辛'],
      category: '防腐剂',
      riskLevel: 'safe',
      functionDesc: '天然生物抗菌肽，用于乳制品、肉制品、罐头抑菌。',
      advice: '进入消化道后会被蛋白酶分解为氨基酸，属于安全性很高的天然生物防腐剂。',
    ),

    // 甜味剂
    AdditiveEntry(
      name: '果葡糖浆',
      aliases: ['高果糖玉米糖浆', 'HFCS'],
      category: '甜味剂',
      riskLevel: 'high',
      functionDesc: '廉价液态精制糖，甜度高且口感清爽，常见于含糖饮料、奶茶、糕点。',
      advice: '果糖比例高，过量摄入易促进内脏脂肪合成与尿酸升高，控糖、减脂及高尿酸人群重点避雷。',
    ),
    AdditiveEntry(
      name: '甜蜜素',
      aliases: ['环己基氨基磺酸钠'],
      category: '甜味剂',
      riskLevel: 'high',
      functionDesc: '高倍人工合成甜味剂，甜度约为蔗糖 30~50 倍，常见于廉价蜜饯、饮料。',
      advice: '部分国家已限制使用，儿童与孕妇建议尽量避免含有甜蜜素的零食。',
    ),
    AdditiveEntry(
      name: '糖精钠',
      aliases: ['邻苯甲酰磺酰亚胺钠'],
      category: '甜味剂',
      riskLevel: 'high',
      functionDesc: '最早的人工合成甜味剂之一，甜度约为蔗糖 300~500 倍，后味略苦。',
      advice: '常见于低价瓜子、蜜饯等，日常零食建议优先避开。',
    ),
    AdditiveEntry(
      name: '阿斯巴甜',
      aliases: ['天门冬酰苯丙氨酸甲酯'],
      category: '甜味剂',
      riskLevel: 'medium',
      functionDesc: '高倍人工代糖，甜度约为蔗糖 200 倍，广泛用于无糖汽水、口香糖。',
      advice: '苯丙酮尿症（PKU）患者严禁食用；WHO 将其列为 2B 类可能致癌物（正常饮用远低于每日上限），介意者可选赤藓糖醇/甜菊糖替代。',
    ),
    AdditiveEntry(
      name: '安赛蜜',
      aliases: ['乙酰磺胺酸钾', 'AK糖'],
      category: '甜味剂',
      riskLevel: 'medium',
      functionDesc: '人工合成代糖，耐高温，常与阿斯巴甜或三氯蔗糖复配使用。',
      advice: '不参与人体代谢、不提供热量，合规使用安全，但长期大量摄入人工代糖可能影响甜味偏好。',
    ),
    AdditiveEntry(
      name: '三氯蔗糖',
      aliases: ['蔗糖素'],
      category: '甜味剂',
      riskLevel: 'low',
      functionDesc: '以蔗糖为原料合成的高倍代糖，甜度约 600 倍，口感接近白糖且耐高温。',
      advice: '几乎不被人体吸收，对血糖影响极小，控糖人群适量食用相对友好。',
    ),
    AdditiveEntry(
      name: '赤藓糖醇',
      aliases: ['赤藻糖醇'],
      category: '甜味剂',
      riskLevel: 'low',
      functionDesc: '天然发酵来源的糖醇类代糖，几乎零热量、不升血糖、不致龋齿。',
      advice: '耐受度高于木糖醇，但单次过量食用仍可能引起轻微腹胀；近期有研究提示高血栓风险人群宜适量。',
    ),
    AdditiveEntry(
      name: '木糖醇',
      aliases: ['戊五醇'],
      category: '甜味剂',
      riskLevel: 'safe',
      functionDesc: '植物来源糖醇，升糖指数极低且有助于预防蛀牙，常用于口香糖与无糖糕点。',
      advice: '单次摄入过多（如超过 30~50g）可能引起轻度腹泻；注意宠物狗误食有剧毒。',
    ),
    AdditiveEntry(
      name: '甜菊糖苷',
      aliases: ['甜叶菊提取物', '莱鲍迪苷A'],
      category: '甜味剂',
      riskLevel: 'safe',
      functionDesc: '从甜叶菊叶片提取的天然植物高倍甜味剂，零热量不升血糖。',
      advice: '天然来源、安全性高，适合控糖及减脂人群替代精制添加糖。',
    ),
    AdditiveEntry(
      name: '低聚异麦芽糖',
      aliases: ['异麦芽低聚糖', '益生元'],
      category: '甜味剂',
      riskLevel: 'safe',
      functionDesc: '功能性低聚糖，甜度温和，可促进肠道双歧杆菌增殖。',
      advice: '相比白砂糖升糖平缓，但仍含一定热量，控糖人士需留意总碳水含量。',
    ),

    // 油脂与乳化
    AdditiveEntry(
      name: '氢化植物油',
      aliases: ['部分氢化植物油', '反式脂肪酸来源'],
      category: '油脂与乳化',
      riskLevel: 'high',
      functionDesc: '将液态植物油加氢固化以延长保质期、提升酥脆口感。',
      advice: '部分氢化植物油是反式脂肪酸的主要来源，会升高坏胆固醇、增加心血管风险，建议重点避雷。',
    ),
    AdditiveEntry(
      name: '代可可脂',
      aliases: ['非可可脂'],
      category: '油脂与乳化',
      riskLevel: 'high',
      functionDesc: '以精炼棕榈油或氢化油制成的可可脂替代品，成本低、耐高温不易融化。',
      advice: '饱和脂肪高且可能残留反式脂肪，选购巧克力与涂层饼干时优先选「纯可可脂」。',
    ),
    AdditiveEntry(
      name: '植脂末',
      aliases: ['奶精', '咖啡伴侣'],
      category: '油脂与乳化',
      riskLevel: 'high',
      functionDesc: '主要由葡萄糖浆、精炼植物油（常为氢化油/棕榈油）和乳化剂喷雾干燥而成。',
      advice: '几乎不含真正牛奶蛋白，高糖高饱和脂肪且可能含反式脂肪，速溶奶茶/咖啡建议选纯乳粉配方。',
    ),
    AdditiveEntry(
      name: '人造奶油',
      aliases: ['玛琪琳', '植物黄油', '人造黄油'],
      category: '油脂与乳化',
      riskLevel: 'medium',
      functionDesc: '由精炼植物油、水、乳化剂等制成，用于替代天然动物黄油降低成本。',
      advice: '即使标称 0 反式脂肪，饱和脂肪酸比例通常仍较高，建议控制食用量或优先选稀奶油/天然黄油。',
    ),
    AdditiveEntry(
      name: '起酥油',
      aliases: ['酥油', '特种油脂'],
      category: '油脂与乳化',
      riskLevel: 'medium',
      functionDesc: '烘焙专用固态加工油脂，让饼干、蛋挞皮、面包层次更酥松。',
      advice: '高热量、高饱和脂肪，减脂与心血管重点关注人群建议少选。',
    ),
    AdditiveEntry(
      name: '棕榈油',
      aliases: ['精炼棕榈油', '棕榈液油'],
      category: '油脂与乳化',
      riskLevel: 'low',
      functionDesc: '耐高温油炸的常见植物油，广泛用于方便面、薯片、饼干。',
      advice: '不含反式脂肪，但饱和脂肪酸占比约 50%（高于橄榄油/菜籽油），高血脂人群不宜过量摄入。',
    ),
    AdditiveEntry(
      name: '单，双甘油脂肪酸酯',
      aliases: ['单双甘油脂肪酸酯', '单甘酯'],
      category: '油脂与乳化',
      riskLevel: 'safe',
      functionDesc: '最常用的食品乳化剂，让油水均匀混合、延缓面包老化。',
      advice: '与人体消化脂肪时的中间产物类似，可被正常代谢，安全性很高。',
    ),
    AdditiveEntry(
      name: '大豆磷脂',
      aliases: ['卵磷脂', '磷脂'],
      category: '油脂与乳化',
      riskLevel: 'safe',
      functionDesc: '天然来源乳化剂，常用于巧克力、乳饮、烘焙食品改善顺滑度。',
      advice: '安全性高且富含磷脂成分，仅重度大豆过敏者需留意。',
    ),

    // 增稠稳定
    AdditiveEntry(
      name: '卡拉胶',
      aliases: ['鹿角菜胶'],
      category: '增稠稳定',
      riskLevel: 'low',
      functionDesc: '从红藻提取的天然多糖增稠剂，常用于果冻、布丁、含乳饮料和火腿。',
      advice: '食品级卡拉胶合规使用安全，但部分肠胃敏感人群大量摄入后可能有轻微腹胀。',
    ),
    AdditiveEntry(
      name: '黄原胶',
      aliases: ['汉生胶'],
      category: '增稠稳定',
      riskLevel: 'safe',
      functionDesc: '微生物发酵制成的增稠稳定剂，防止酱料、饮料分层沉淀。',
      advice: '属于可溶性膳食纤维类多糖，安全性很高，正常食用无明显健康风险。',
    ),
    AdditiveEntry(
      name: '瓜尔胶',
      aliases: ['胍尔豆胶'],
      category: '增稠稳定',
      riskLevel: 'safe',
      functionDesc: '从瓜尔豆提取的植物胶，常用于冰淇淋、酸奶、酱料增稠。',
      advice: '天然植物来源可溶性膳食纤维，合规使用安全。',
    ),
    AdditiveEntry(
      name: '果胶',
      aliases: ['苹果果胶', '柑橘果胶'],
      category: '增稠稳定',
      riskLevel: 'safe',
      functionDesc: '广泛存在于水果果皮中的天然凝胶剂，用于果酱、酸奶、软糖。',
      advice: '天然膳食纤维，安全性极高。',
    ),
    AdditiveEntry(
      name: '羧甲基纤维素钠',
      aliases: ['CMC', 'CMC-Na'],
      category: '增稠稳定',
      riskLevel: 'low',
      functionDesc: '改性植物纤维素增稠剂，用于乳酸菌饮料、冰淇淋、面制品改善口感。',
      advice: '人体基本不吸收，合规用量下安全，肠胃极敏感人群适量即可。',
    ),
    AdditiveEntry(
      name: '羟丙基二淀粉磷酸酯',
      aliases: ['变性淀粉', '改性淀粉'],
      category: '增稠稳定',
      riskLevel: 'safe',
      functionDesc: '食品级改性淀粉，让酸奶更浓稠、酱汁耐冻融、面条更劲道。',
      advice: '本质仍为淀粉，安全性高，但会贡献少量碳水化合物热量。',
    ),

    // 膨松与酸度
    AdditiveEntry(
      name: '硫酸铝钾',
      aliases: ['明矾', '钾明矾', '硫酸铝铵'],
      category: '膨松与酸度',
      riskLevel: 'high',
      functionDesc: '含铝膨松剂，曾用于油条、粉丝、膨化食品。',
      advice: '铝元素在体内蓄积可能影响神经系统与骨骼健康，选购油条、粉条、烘焙食品时建议优先选「无铝膨松剂」。',
    ),
    AdditiveEntry(
      name: '碳酸氢钠',
      aliases: ['小苏打'],
      category: '膨松与酸度',
      riskLevel: 'low',
      functionDesc: '最常见的安全膨松剂与酸度调节剂，用于苏打饼干、蛋糕、面点。',
      advice: '本身安全性极高，但会增加食品中的钠含量，控盐人群需结合营养表钠数值判断。',
    ),
    AdditiveEntry(
      name: '碳酸氢铵',
      aliases: ['臭粉', '食粉'],
      category: '膨松与酸度',
      riskLevel: 'safe',
      functionDesc: '烘焙膨松剂，受热后分解为二氧化碳、氨气和水挥发，使饼干酥脆。',
      advice: '烘焙完成后基本无残留，正规食品中使用安全性高。',
    ),
    AdditiveEntry(
      name: '磷酸氢钙',
      aliases: ['磷酸二钙'],
      category: '膨松与酸度',
      riskLevel: 'safe',
      functionDesc: '常见无铝膨松剂成分及钙强化剂，用于饼干、蛋糕。',
      advice: '合规使用安全性高，同时可提供少量钙和磷。',
    ),
    AdditiveEntry(
      name: '六偏磷酸钠',
      aliases: ['三聚磷酸钠', '焦磷酸钠', '水分保持剂'],
      category: '膨松与酸度',
      riskLevel: 'low',
      functionDesc: '磷酸盐类水分保持剂与品质改良剂，常用于肉丸、香肠、茶饮料。',
      advice: '正常摄入安全，但过量无机磷会增加肾脏负担并影响钙吸收，肾功能异常人群需注意控制。',
    ),
    AdditiveEntry(
      name: '柠檬酸',
      aliases: ['枸橼酸', '柠檬酸钠'],
      category: '膨松与酸度',
      riskLevel: 'safe',
      functionDesc: '常见有机酸度调节剂，赋予饮料、糖果、果酱清爽酸味并辅助保鲜。',
      advice: '人体三羧酸循环的天然代谢物，安全性极高；酸性饮料饮用后注意漱口护牙。',
    ),

    // 着色剂
    AdditiveEntry(
      name: '柠檬黄',
      aliases: ['日落黄', '诱惑红', '亮蓝', '胭脂红'],
      category: '着色剂',
      riskLevel: 'medium',
      functionDesc: '常见人工合成色素，用于糖果、果冻、饮料、蜜饯调色。',
      advice: '无任何营养价值，部分研究提示过量摄入合成色素可能与儿童注意力波动相关，给孩子买零食建议尽量选无人工色素款。',
    ),
    AdditiveEntry(
      name: '焦糖色',
      aliases: ['酱色'],
      category: '着色剂',
      riskLevel: 'low',
      functionDesc: '可乐、酱油、卤味中常见的棕褐色着色剂。',
      advice: '正规合格产品符合限量标准；但若追求更纯净配方，酱油可优先选「配料仅含水、大豆、小麦、盐」的零添加款。',
    ),
    AdditiveEntry(
      name: 'β-胡萝卜素',
      aliases: ['胡萝卜素', '红曲红', '栀子黄'],
      category: '着色剂',
      riskLevel: 'safe',
      functionDesc: '天然来源着色剂，同时具备一定抗氧化或维生素 A 前体作用。',
      advice: '相比人工合成色素更温和安全，是更推荐的着色选择。',
    ),
    AdditiveEntry(
      name: '二氧化钛',
      aliases: ['钛白粉'],
      category: '着色剂',
      riskLevel: 'medium',
      functionDesc: '白色着色剂，用于糖果糖衣、口香糖、果冻增白。',
      advice: '欧盟已禁用作食品添加剂，我国虽仍合规限量使用，但非必需成分，儿童糖果建议尽量避开。',
    ),

    // 抗氧化剂
    AdditiveEntry(
      name: '特丁基对苯二酚',
      aliases: ['TBHQ'],
      category: '抗氧化剂',
      riskLevel: 'medium',
      functionDesc: '合成油溶性抗氧化剂，常用于食用油、方便面、薯片、坚果防止油脂哈败。',
      advice: '合规限量内安全，但属于人工合成抗氧化剂，频繁吃油炸膨化零食时易叠加摄入，建议优先选茶多酚/维生素 E 抗氧化产品。',
    ),
    AdditiveEntry(
      name: '二丁基羟基甲苯',
      aliases: ['BHT', 'BHA', '丁基羟基茴香醚'],
      category: '抗氧化剂',
      riskLevel: 'medium',
      functionDesc: '合成抗氧化剂，防止油脂和含油零食氧化变质。',
      advice: '争议性略高于天然抗氧化剂，日常零食可优先选择无 BHT/BHA 的产品。',
    ),
    AdditiveEntry(
      name: '抗坏血酸',
      aliases: ['维生素C', 'L-抗坏血酸', '异抗坏血酸钠'],
      category: '抗氧化剂',
      riskLevel: 'safe',
      functionDesc: '水溶性抗氧化剂与护色剂，广泛用于果汁、茶饮、肉制品防止氧化变色。',
      advice: '安全性极高（抗坏血酸即维生素 C），属于非常友好的常见添加剂。',
    ),
    AdditiveEntry(
      name: '茶多酚',
      aliases: ['生育酚', '维生素E', '迷迭香提取物'],
      category: '抗氧化剂',
      riskLevel: 'safe',
      functionDesc: '植物提取天然抗氧化剂，延缓油脂酸败。',
      advice: '天然安全，是非常理想的抗氧化剂替代方案。',
    ),

    // 增味与香精
    AdditiveEntry(
      name: '谷氨酸钠',
      aliases: ['味精', 'MSG'],
      category: '增味与香精',
      riskLevel: 'low',
      functionDesc: '粮食发酵制成的经典鲜味剂，广泛用于调味品、方便面、膨化零食。',
      advice: '本身并无致癌风险，但含有钠（约 12% 钠），控盐、高血压人群应计入总钠摄入。',
    ),
    AdditiveEntry(
      name: '呈味核苷酸二钠',
      aliases: ['5\'-呈味核苷酸二钠', 'I+G'],
      category: '增味与香精',
      riskLevel: 'low',
      functionDesc: '强效增鲜剂，与谷氨酸钠协同可数倍放大鲜味。',
      advice: '常规食用量安全性高；属于嘌呤类物质，但单次添加量极微，痛风急性期人群可适当减少高鲜味加工零食。',
    ),
    AdditiveEntry(
      name: '酵母抽提物',
      aliases: ['酵母提取物'],
      category: '增味与香精',
      riskLevel: 'safe',
      functionDesc: '从食用酵母中提取的天然复合鲜味配料，富含氨基酸与多肽。',
      advice: '常作为味精替代品出现在「零添加」酱油和零食中，安全性高，但同样常伴随高盐配方。',
    ),
    AdditiveEntry(
      name: '食用香精',
      aliases: ['食品用香精', '食用香料', '乙基麦芽酚'],
      category: '增味与香精',
      riskLevel: 'low',
      functionDesc: '用于增强奶香、果香、肉香等风味，弥补加工过程中的风味损失。',
      advice: '合规用量安全，但过度依赖香精的零食往往真材实料比例低，且易诱导儿童重口嗜甜。',
    ),
  ];
}
