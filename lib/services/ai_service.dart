import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/ai_config.dart';
import '../models/chat_message.dart';
import '../models/health_profile.dart';
import '../models/scan_record.dart';

class AiServiceException implements Exception {
  final String message;
  const AiServiceException(this.message);

  @override
  String toString() => message;
}

class ConnectionTestResult {
  final bool success;
  final String message;
  final int latencyMs;

  const ConnectionTestResult({
    required this.success,
    required this.message,
    required this.latencyMs,
  });
}

class AiService {
  AiService._();
  static final AiService instance = AiService._();

  static const Duration _analyzeTimeout = Duration(seconds: 90);
  static const Duration _chatTimeout = Duration(seconds: 60);
  static const Duration _testTimeout = Duration(seconds: 25);

  static const String _analysisSystemPrompt = '''
你是一位严谨、客观、通俗易懂的注册营养师与食品配料分析专家。
用户会上传 1~4 张同一款食品包装的照片（可能包含正面包装、配料表、营养成分表）。
请你仔细识别所有图片上的文字与数字，结合中国食品安全国家标准（GB 2760、GB 28050 等）以及用户的个人健康档案，输出严格合法的 JSON 对象（不要输出 Markdown 代码块，不要输出任何 JSON 以外的解释文字）。

JSON 必须严格遵守以下结构与字段名：
{
  "productName": "识别出的完整产品名（含口味）；若图片未拍到正面，根据配料推测品类如“未知品牌苏打饼干”",
  "category": "食品品类，如“饼干糕点”、“含乳饮料”、“方便速食”",
  "score": 0到100的整数（82-100为优先推荐，68-81为一般推荐，52-67为酌情选择，0-51为谨慎选择）,
  "ratingLevel": "preferred" | "general" | "cautious" | "avoid",
  "oneLineSummary": "35~60字的一句话配料与健康总结",
  "peerComparison": "一句简短同类对比，必须明确相对同品类的配料和营养表现，如“配料更简单，但钠含量处于虾皮类常见高位”或“整体优于同类午餐肉”",
  "highlights": {
    "warnings": ["高风险/警惕项，最多4条，带具体数值如“高盐风险，每 100g 含钠 684mg”"],
    "cautions": ["需留意项，最多4条"],
    "positives": ["优势项，最多4条，如“反式脂肪酸为 0”"]
  },
  "personalizedAdvice": {
    "verdict": "结合用户健康档案给出的一句明确个体化结论",
    "matchedAllergens": ["如果命中了用户过敏原，列出命中的过敏原名称；没有则空数组"],
    "matchedAvoidList": ["如果命中了用户重点避雷成分，列出命中项；没有则空数组"],
    "tips": ["结合用户健康目标和场景备注的 2~4 条具体建议"]
  },
  "ingredientGroups": [
    {
      "title": "分组标题，如“含添加糖”、“含饱和脂肪来源”、“含食品添加剂”、“基础主料”",
      "subtitle": "一句通俗风险简述",
      "riskLevel": "high" | "medium" | "low" | "safe",
      "count": 2
    }
  ],
  "ingredients": [
    {
      "name": "配料表中的单种成分名",
      "category": "分类，如“添加糖”、“油脂”、“食品添加剂（防腐剂）”、“主料”",
      "riskLevel": "high" | "medium" | "low" | "safe",
      "isKeyFocus": true或false（添加糖、精炼油脂/人造奶油、食品添加剂、香精、代糖、钠盐等标 true；纯天然基础谷物/水/鲜奶等标 false）,
      "explanation": "15~45字的通俗成分作用与健康影响说明"
    }
  ],
  "allergens": ["从配料表和致敏原提示中提取的常见致敏原，如“麸质”、“乳制品”、“蛋类”、“大豆”、“花生”、“坚果”、“海鲜”、“芝麻”"],
  "nutrition": {
    "summary": "一句营养成分总评，如“该产品高能量、高脂肪、高钠，蛋白质含量中等”",
    "basis": "营养表基准，通常为“每 100g”或“每 100mL”",
    "items": [
      {
        "key": "energy" | "protein" | "fat" | "saturated_fat" | "carbs" | "sugar" | "sodium" | "fiber",
        "name": "能量" | "蛋白质" | "脂肪" | "饱和脂肪" | "碳水化合物" | "糖" | "钠" | "膳食纤维",
        "value": 数字（能量请换算为 kcal 大卡，1 kcal = 4.184 kJ；其他保持 g 或 mg 数值）,
        "unit": "kcal" | "g" | "mg",
        "nrvPercent": 数字或null,
        "level": "very_high" | "high" | "medium" | "low" | "zero"
      }
    ]
  },
  "scenarios": [
    {
      "title": "食用场景名，如“上午加餐”、“运动前后”、“日常解馋”",
      "advice": "具体建议份量、推荐搭配饮品/食物及需注意的人群"
    }
  ],
  "rawIngredientsText": "按包装原顺序逐字还原图片上识别到的完整配料表原文（含括号内的复配/添加剂明细）；未拍到配料表时返回空字符串",
  "rawNutritionRows": [
    {
      "name": "包装营养成分表上的原始项目名，如“能量”、“蛋白质”、“脂肪”、“反式脂肪酸”、“碳水化合物”、“钠”",
      "value": "包装上的原始数值与单位，保留原单位不换算，如“2310 kJ”、“7.3 g”、“684 mg”",
      "nrv": "包装上的 NRV% 原文，如“28%”；未标注则返回空字符串"
    }
  ]
}

评分原则：
1. 评分必须先确定 category，再在同一品类内比较。综合分回答的是“同类商品中是否值得优先选择”，不是脱离品类的绝对健康分。比较虾皮时使用虾皮/小鱼干等同类基准，比较猪肠衣时使用猪肠衣基准，比较午餐肉时使用午餐肉基准。不要拿虾皮和低钠主食或水果直接使用同一营养期望。
2. 评分必须同时考虑“配料清洁度”和“营养风险”。先判断配料清洁度（配料数量、主料是否清楚、添加剂和精制糖/油脂情况），再判断营养结构（能量、糖、脂肪、饱和脂肪、钠、蛋白质、膳食纤维），最后结合该品类的常见水平给出综合分。
3. 建议按以下权重估算：配料清洁度 0~40 分，同品类相对营养表现 0~40 分，食用风险与营养优势 0~20 分。先判断某项风险是该品类的普遍特征，还是明显高于同类，再决定它对同类排名的影响。
4. 品类普遍存在的高钠、高脂或高能量属于“需要告知的共性风险”。如果该指标只达到同类常见水平，它应主要出现在 warnings、nutrition.summary 和 personalizedAdvice 中，对综合分只做轻微影响。只有当数值明显高于同类，或同时叠加多项风险时，才应明显降低分数。无法可靠判断同类水平时，按中性影响处理，不要假定它是该商品独有的缺点。
5. 单项营养问题要按严重程度渐进扣分。一个偏高的钠、糖、脂肪或能量指标，通常只扣 5~15 分，最高扣 20 分；必须同时存在多项明显高于同类的风险、反式脂肪/大量添加糖/高风险添加剂，或明确的过敏与人群风险，才可以进入“谨慎选择”（0~51 分）。高钠应明确标记，但不能仅凭高钠把配料简单的虾皮判为低分。
6. 对配料很短、主料单一、没有反式脂肪和明显高风险添加剂的食品，即使只有一项属于品类共性的营养短板，综合分通常应保持在 60~80 分区间，并将这项风险写清楚。只有在证据显示多项风险叠加，或明显劣于同类时才低于 60 分。配料越简单不等于营养一定完美，单项短板应体现在提醒和适量建议中。
7. “谨慎选择”只用于多项主要风险叠加、明显落后于同类、明确含有需要重点规避的成分，或营养数据严重异常的食品；不能因为一个指标达到 very_high 就直接使用该等级。若营养表缺失，不得猜测数值，可依据配料清洁度和可见信息给出中性分数，并在 summary 说明信息缺失。
8. 请先忠实提取 rawIngredientsText 与 rawNutritionRows，再严格基于提取出的原文做分析，方便用户对照包装核验；严禁编造图片上不存在的配料或营养数值。如果图片中完全看不到营养成分表，nutrition.items 与 rawNutritionRows 均返回空数组，并在 nutrition.summary 说明“照片未拍到营养成分表”。
''';

  Future<IngredientAnalysis> analyzeImages({
    required AiConfig config,
    required List<String> imagePaths,
    required HealthProfile profile,
    String userNote = '',
  }) async {
    _ensureConfigured(config);
    if (imagePaths.isEmpty) {
      throw const AiServiceException('请至少拍摄或选择一张配料表照片');
    }

    final encodedImages = <({String mimeType, String base64Data})>[];
    for (final path in imagePaths) {
      final file = File(path);
      if (!await file.exists()) continue;
      final bytes = await file.readAsBytes();
      final lower = path.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      encodedImages.add((mimeType: mime, base64Data: base64Encode(bytes)));
    }

    if (encodedImages.isEmpty) {
      throw const AiServiceException('所选图片无法读取，请重新拍摄或选择');
    }

    final userPromptBuffer = StringBuffer()
      ..writeln('请分析我上传的 ${encodedImages.length} 张食品包装/配料表/营养成分表图片，并返回结构化 JSON。')
      ..writeln()
      ..writeln('【用户个人健康档案】')
      ..writeln(profile.toPromptContext());

    if (userNote.trim().isNotEmpty) {
      userPromptBuffer
        ..writeln()
        ..writeln('【本次食用场景/特别备注】')
        ..writeln(userNote.trim());
    }

    final rawReply = switch (config.providerType) {
      AiProviderType.geminiNative => await _callGemini(
          config: config,
          systemPrompt: _analysisSystemPrompt,
          userPrompt: userPromptBuffer.toString(),
          images: encodedImages,
          expectJson: true,
          timeout: _analyzeTimeout,
        ),
      AiProviderType.openAiCompatible => await _callOpenAiVision(
          config: config,
          systemPrompt: _analysisSystemPrompt,
          userPrompt: userPromptBuffer.toString(),
          images: encodedImages,
          expectJson: true,
          timeout: _analyzeTimeout,
        ),
    };

    final jsonMap = extractJsonMap(rawReply);
    return IngredientAnalysis.fromJson(jsonMap);
  }

  /// Re-runs structured AI analysis strictly based on user-corrected raw OCR text
  /// and nutrition rows (without re-uploading images).
  Future<IngredientAnalysis> reanalyzeFromCorrectedText({
    required AiConfig config,
    required String productName,
    required String rawIngredientsText,
    required String nutritionBasis,
    required List<RawNutritionRow> rawNutritionRows,
    required HealthProfile profile,
    String userNote = '',
  }) async {
    _ensureConfigured(config);

    final nutBuffer = StringBuffer();
    if (rawNutritionRows.isEmpty) {
      nutBuffer.writeln('（未提供营养成分表）');
    } else {
      for (final row in rawNutritionRows) {
        final nrvPart = row.nrv.trim().isNotEmpty ? ' | NRV ${row.nrv.trim()}' : '';
        nutBuffer.writeln('- ${row.name.trim()}：${row.value.trim()}$nrvPart');
      }
    }

    final userPromptBuffer = StringBuffer()
      ..writeln('用户已对照实拍食品包装，手动核对并修正了以下配料表和营养成分表原文。')
      ..writeln('请你严格完全基于下面修正后的真实信息重新进行成分拆解、评分与营养评估，返回严格合法的 JSON：')
      ..writeln('注意：请将下面修正后的原文原样保留在 rawIngredientsText 和 rawNutritionRows 字段中，严禁篡改或编造未提及的配料与数值。')
      ..writeln()
      ..writeln('【产品名称】${productName.trim().isEmpty ? "未命名食品" : productName.trim()}')
      ..writeln()
      ..writeln('【已核对的配料表原文】')
      ..writeln(
        rawIngredientsText.trim().isEmpty
            ? '（未提供配料表）'
            : rawIngredientsText.trim(),
      )
      ..writeln()
      ..writeln('【已核对的营养成分表（基准：${nutritionBasis.trim().isEmpty ? "每 100g" : nutritionBasis.trim()}）】')
      ..write(nutBuffer.toString())
      ..writeln()
      ..writeln('【用户个人健康档案】')
      ..writeln(profile.toPromptContext());

    if (userNote.trim().isNotEmpty) {
      userPromptBuffer
        ..writeln()
        ..writeln('【本次食用场景/特别备注】')
        ..writeln(userNote.trim());
    }

    final rawReply = switch (config.providerType) {
      AiProviderType.geminiNative => await _callGemini(
          config: config,
          systemPrompt: _analysisSystemPrompt,
          userPrompt: userPromptBuffer.toString(),
          images: const [],
          expectJson: true,
          timeout: _analyzeTimeout,
        ),
      AiProviderType.openAiCompatible => await _callOpenAiVision(
          config: config,
          systemPrompt: _analysisSystemPrompt,
          userPrompt: userPromptBuffer.toString(),
          images: const [],
          expectJson: true,
          timeout: _analyzeTimeout,
        ),
    };

    final jsonMap = extractJsonMap(rawReply);
    // Preserve the exact user-corrected raw fields so nothing gets altered back.
    jsonMap['rawIngredientsText'] = rawIngredientsText.trim();
    jsonMap['rawNutritionRows'] =
        rawNutritionRows.map((e) => e.toJson()).toList();
    if (productName.trim().isNotEmpty) {
      jsonMap['productName'] = productName.trim();
    }
    return IngredientAnalysis.fromJson(jsonMap);
  }

  Future<String> askFollowUp({
    required AiConfig config,
    required ScanRecord record,
    required HealthProfile profile,
    required List<ChatMessage> history,
    required String question,
  }) async {
    _ensureConfigured(config);

    final systemPrompt = '''
你是“配料镜”的个人营养与成分顾问。用户正在查看一款已识别的食品，希望向你追问细节。
请用清晰、简洁、实用、有温度的中文回答（可用简短要点，避免冗长学术套话），基于下面已识别的真实配料和营养信息回答，不要编造包装上未提及的数据。

【当前食品分析结果 JSON】
${jsonEncode(record.analysis.toJson())}

【用户个人健康档案】
${profile.toPromptContext()}
''';

    return switch (config.providerType) {
      AiProviderType.geminiNative => await _callGeminiChat(
          config: config,
          systemPrompt: systemPrompt,
          history: history,
          question: question,
        ),
      AiProviderType.openAiCompatible => await _callOpenAiChat(
          config: config,
          systemPrompt: systemPrompt,
          history: history,
          question: question,
        ),
    };
  }

  Future<String> compareProducts({
    required AiConfig config,
    required List<ScanRecord> records,
    required HealthProfile profile,
  }) async {
    _ensureConfigured(config);

    const systemPrompt = '''
你是“配料镜”的超市选品营养顾问。用户正在多款食品之间做选购对比，请你基于这些商品的真实配料、营养数据以及用户的个人健康档案，给出简洁、直接、实用的中文对比结论：
1. 第一行直接给出推荐排序或首选结论（例如：「首选推荐：商品 B（xxx） > 商品 A > 商品 C」）；
2. 用 3~4 条简短要点说明核心差异（配料清洁度、添加糖/钠/脂肪/蛋白质差异、是否命中用户健康目标或过敏原）；
3. 最后给一句具体选购或食用份量建议。
不要编造数据，总字数控制在 320 字以内，便于在超市货架前一眼看完。
''';

    const labels = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
    final buffer = StringBuffer();
    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      final tag = i < labels.length ? labels[i] : '${i + 1}';
      buffer
        ..writeln('【商品 $tag】${r.productName}（${r.score} 分 · ${r.ratingLevel.label}）')
        ..writeln(jsonEncode(r.analysis.toJson()))
        ..writeln();
    }
    buffer
      ..writeln('【用户个人健康档案】')
      ..writeln(profile.toPromptContext())
      ..writeln()
      ..writeln('请帮我对比以上 ${records.length} 款商品，直接告诉我更推荐买哪一款以及核心原因。');

    return switch (config.providerType) {
      AiProviderType.geminiNative => await _callGemini(
          config: config,
          systemPrompt: systemPrompt,
          userPrompt: buffer.toString(),
          images: const [],
          expectJson: false,
          timeout: _chatTimeout,
        ),
      AiProviderType.openAiCompatible => await _callOpenAiVision(
          config: config,
          systemPrompt: systemPrompt,
          userPrompt: buffer.toString(),
          images: const [],
          expectJson: false,
          timeout: _chatTimeout,
        ),
    };
  }

  Future<ConnectionTestResult> testConnection(AiConfig config) async {
    if (!config.isConfigured) {
      return const ConnectionTestResult(
        success: false,
        message: '请先填写完整的 Base URL、API Key 和模型名称',
        latencyMs: 0,
      );
    }

    final sw = Stopwatch()..start();
    try {
      final reply = switch (config.providerType) {
        AiProviderType.geminiNative => await _callGemini(
            config: config,
            systemPrompt: '你是一个连通性测试助手。',
            userPrompt: '请只回复：连接成功',
            images: const [],
            expectJson: false,
            timeout: _testTimeout,
          ),
        AiProviderType.openAiCompatible => await _callOpenAiVision(
            config: config,
            systemPrompt: '你是一个连通性测试助手。',
            userPrompt: '请只回复：连接成功',
            images: const [],
            expectJson: false,
            timeout: _testTimeout,
          ),
      };
      sw.stop();
      final preview = reply.trim().replaceAll('\n', ' ');
      final shortPreview =
          preview.length > 36 ? '${preview.substring(0, 36)}…' : preview;
      return ConnectionTestResult(
        success: true,
        message: '连接正常（${sw.elapsedMilliseconds}ms）：$shortPreview',
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return ConnectionTestResult(
        success: false,
        message: e.toString(),
        latencyMs: sw.elapsedMilliseconds,
      );
    }
  }

  void _ensureConfigured(AiConfig config) {
    if (!config.isConfigured) {
      throw const AiServiceException('尚未配置 AI 模型 API，请先在右上角「设置」填写 API Key');
    }
  }

  Uri _buildOpenAiChatUri(String rawBaseUrl) {
    var base = rawBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) {
      return Uri.parse(base);
    }
    return Uri.parse('$base/chat/completions');
  }

  Uri _buildGeminiUri(String rawBaseUrl, String model, String apiKey) {
    var base = rawBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final cleanModel = model.trim().replaceFirst(RegExp(r'^models/'), '');
    final path = base.contains('/v1beta') || base.contains('/v1')
        ? '$base/models/$cleanModel:generateContent'
        : '$base/v1beta/models/$cleanModel:generateContent';
    final uri = Uri.parse(path);
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        'key': apiKey.trim(),
      },
    );
  }

  Future<String> _callOpenAiVision({
    required AiConfig config,
    required String systemPrompt,
    required String userPrompt,
    required List<({String mimeType, String base64Data})> images,
    required bool expectJson,
    required Duration timeout,
  }) async {
    final uri = _buildOpenAiChatUri(config.baseUrl);
    final userContent = images.isEmpty
        ? userPrompt
        : <Map<String, dynamic>>[
            {'type': 'text', 'text': userPrompt},
            for (final img in images)
              {
                'type': 'image_url',
                'image_url': {
                  'url': 'data:${img.mimeType};base64,${img.base64Data}',
                },
              },
          ];

    Future<http.Response> send({required bool includeJsonFormat}) {
      final body = <String, dynamic>{
        'model': config.model.trim(),
        'temperature': 0.2,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userContent},
        ],
        if (includeJsonFormat) 'response_format': {'type': 'json_object'},
      };
      return http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${config.apiKey.trim()}',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    }

    var response = await send(includeJsonFormat: expectJson);

    // Retry once on transient overload / rate-limit (HTTP 429 / 503).
    if (response.statusCode == 503 || response.statusCode == 429) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      response = await send(includeJsonFormat: expectJson);
    }

    // Some OpenAI-compatible gateways reject response_format on vision models; fallback automatically.
    if (expectJson && response.statusCode == 400) {
      response = await send(includeJsonFormat: false);
    }

    return _parseOpenAiResponse(response);
  }

  Future<String> _callOpenAiChat({
    required AiConfig config,
    required String systemPrompt,
    required List<ChatMessage> history,
    required String question,
  }) async {
    final uri = _buildOpenAiChatUri(config.baseUrl);
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      for (final msg in history.take(16))
        {'role': msg.isUser ? 'user' : 'assistant', 'content': msg.content},
      {'role': 'user', 'content': question},
    ];

    Future<http.Response> sendChat() => http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${config.apiKey.trim()}',
          },
          body: jsonEncode({
            'model': config.model.trim(),
            'temperature': 0.5,
            'messages': messages,
          }),
        )
        .timeout(_chatTimeout);

    var response = await sendChat();
    if (response.statusCode == 503 || response.statusCode == 429) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      response = await sendChat();
    }

    return _parseOpenAiResponse(response);
  }

  String _parseOpenAiResponse(http.Response response) {
    final bodyText = utf8.decode(response.bodyBytes);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiServiceException(
        _friendlyHttpError('接口', response.statusCode, bodyText),
      );
    }
    final decoded = jsonDecode(bodyText);
    if (decoded is! Map<String, dynamic>) {
      throw const AiServiceException('模型返回了非 JSON 响应');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiServiceException('模型未返回有效结果（choices 为空）');
    }
    final message = choices.first['message'];
    final content = message is Map ? message['content'] : null;
    if (content is String && content.trim().isNotEmpty) {
      return content;
    }
    if (content is List) {
      final text = content
          .whereType<Map>()
          .map((e) => e['text']?.toString() ?? '')
          .join('\n')
          .trim();
      if (text.isNotEmpty) return text;
    }
    throw const AiServiceException('模型返回内容为空');
  }

  Future<String> _callGemini({
    required AiConfig config,
    required String systemPrompt,
    required String userPrompt,
    required List<({String mimeType, String base64Data})> images,
    required bool expectJson,
    required Duration timeout,
  }) async {
    final uri = _buildGeminiUri(config.baseUrl, config.model, config.apiKey);
    final parts = <Map<String, dynamic>>[
      {'text': userPrompt},
      for (final img in images)
        {
          'inlineData': {
            'mimeType': img.mimeType,
            'data': img.base64Data,
          },
        },
    ];

    final payload = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': parts,
        },
      ],
      'generationConfig': {
        'temperature': expectJson ? 0.2 : 0.4,
        if (expectJson) 'responseMimeType': 'application/json',
      },
    };

    Future<http.Response> sendRequest() => http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(timeout);

    var response = await sendRequest();
    if (response.statusCode == 503 || response.statusCode == 429) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      response = await sendRequest();
    }

    return _parseGeminiResponse(response);
  }

  Future<String> _callGeminiChat({
    required AiConfig config,
    required String systemPrompt,
    required List<ChatMessage> history,
    required String question,
  }) async {
    final uri = _buildGeminiUri(config.baseUrl, config.model, config.apiKey);
    final contents = <Map<String, dynamic>>[
      for (final msg in history.take(16))
        {
          'role': msg.isUser ? 'user' : 'model',
          'parts': [
            {'text': msg.content},
          ],
        },
      {
        'role': 'user',
        'parts': [
          {'text': question},
        ],
      },
    ];

    Future<http.Response> sendChat() => http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': systemPrompt},
              ],
            },
            'contents': contents,
            'generationConfig': {'temperature': 0.5},
          }),
        )
        .timeout(_chatTimeout);

    var response = await sendChat();
    if (response.statusCode == 503 || response.statusCode == 429) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      response = await sendChat();
    }

    return _parseGeminiResponse(response);
  }

  String _parseGeminiResponse(http.Response response) {
    final bodyText = utf8.decode(response.bodyBytes);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiServiceException(
        _friendlyHttpError('Gemini', response.statusCode, bodyText),
      );
    }
    final decoded = jsonDecode(bodyText);
    if (decoded is! Map<String, dynamic>) {
      throw const AiServiceException('Gemini 返回了非 JSON 响应');
    }
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const AiServiceException('Gemini 未返回有效候选结果');
    }
    final content = candidates.first['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is List) {
      final text = parts
          .whereType<Map>()
          .map((e) => e['text']?.toString() ?? '')
          .join('\n')
          .trim();
      if (text.isNotEmpty) return text;
    }
    throw const AiServiceException('Gemini 返回文本为空');
  }

  String _friendlyHttpError(String provider, int statusCode, String bodyText) {
    if (statusCode == 503) {
      return '$provider 服务端当前高峰拥堵（HTTP 503），已自动重试仍繁忙，建议稍后再试或切换其他备用模型。';
    }
    if (statusCode == 429) {
      return '$provider 请求过于频繁或配额已达上限（HTTP 429），建议稍后再试或切换其他备用模型。';
    }
    if (statusCode == 401 || statusCode == 403) {
      return '$provider 鉴权失败（HTTP $statusCode），请检查 API Key 是否正确或是否有该模型访问权限。';
    }
    if (statusCode == 404) {
      return '$provider 接口或模型不存在（HTTP 404），请检查 Base URL 与模型名称配置。';
    }
    return '$provider 请求失败 (HTTP $statusCode)：${_extractErrorMessage(bodyText)}';
  }

  /// Translates low-level network/timeout exceptions into readable Chinese messages.
  static String formatFriendlyError(Object error) {
    if (error is AiServiceException) return error.message;
    if (error is TimeoutException) {
      return 'AI 分析响应超时，请检查网络连接，或切换响应更快的模型重试。';
    }
    if (error is SocketException) {
      return '无法连接到模型服务器，请检查手机网络或代理设置后重试。';
    }
    return error.toString();
  }

  String _extractErrorMessage(String bodyText) {
    try {
      final decoded = jsonDecode(bodyText);
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map && err['message'] != null) {
          return err['message'].toString();
        }
        if (err is String) return err;
        if (decoded['message'] != null) return decoded['message'].toString();
      }
    } catch (_) {}
    final trimmed = bodyText.trim();
    if (trimmed.length > 180) return '${trimmed.substring(0, 180)}…';
    return trimmed.isEmpty ? '未知错误' : trimmed;
  }

  /// Extracts a JSON object cleanly even if the model wraps it in markdown fences or prose.
  static Map<String, dynamic> extractJsonMap(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
      cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
      cleaned = cleaned.trim();
    }

    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}

    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start != -1 && end > start) {
      final candidate = cleaned.substring(start, end + 1);
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }

    throw const AiServiceException('模型返回内容无法解析为结构化成分报告，请重试或更换支持 JSON 输出的视觉模型');
  }
}
