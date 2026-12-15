import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../../business_logic/rules/ai_note_parser.dart';
import '../../business_logic/rules/allergy_evaluator.dart';
import '../../data/local/db_helper.dart';
import '../../data/models/food.dart';
import '../../data/models/user_profile.dart';
import '../utils/profile_labels.dart';

class AiIngredientOcrResult {
  final String? productName;
  final String? ingredientsText;
  final String? servingSize;
  final double? sugarsPer100g;
  final double? saltPer100g;
  final double? caloriesPer100g;
  final double? proteinPer100g;
  final double? fatPer100g;
  final double? fiberPer100g;
  final bool isFromCloudAi;

  const AiIngredientOcrResult({
    this.productName,
    this.ingredientsText,
    this.servingSize,
    this.sugarsPer100g,
    this.saltPer100g,
    this.caloriesPer100g,
    this.proteinPer100g,
    this.fatPer100g,
    this.fiberPer100g,
    required this.isFromCloudAi,
  });
}

class AiChatReply {
  final String text;
  final bool isFromCloudAi;
  final String providerName;

  AiChatReply({
    required this.text,
    required this.isFromCloudAi,
    required this.providerName,
  });
}

class AiServiceResult {
  final List<ExtractedCriterion> criteria;
  final bool isFromCloudAi;
  final String providerName;

  AiServiceResult({
    required this.criteria,
    required this.isFromCloudAi,
    required this.providerName,
  });
}

class AiService {
  static const String _defaultModel = 'gemini-2.5-flash';
  static const String _apiKeySetting = 'gemini_api_key';
  static const String _consentSetting = 'ai_cloud_consent';
  static String? userApiKey;
  static bool cloudAiConsent = true;

  static Future<void> loadSavedSettings({DatabaseHelper? dbHelper}) async {
    try {
      final db = dbHelper ?? DatabaseHelper.instance;
      final savedKey = await db.getSetting(_apiKeySetting);
      if (savedKey != null && savedKey.trim().isNotEmpty) {
        userApiKey = savedKey.trim();
      }
      final savedConsent = await db.getSetting(_consentSetting);
      if (savedConsent != null) {
        cloudAiConsent = savedConsent == 'true';
      }
    } catch (_) {}
  }

  static Future<void> saveUserApiKey(
    String? apiKey, {
    DatabaseHelper? dbHelper,
  }) async {
    final trimmed = apiKey?.trim();
    userApiKey = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    try {
      final db = dbHelper ?? DatabaseHelper.instance;
      await db.setSetting(_apiKeySetting, userApiKey);
    } catch (_) {}
  }

  static Future<void> saveCloudAiConsent(
    bool consent, {
    DatabaseHelper? dbHelper,
  }) async {
    cloudAiConsent = consent;
    try {
      final db = dbHelper ?? DatabaseHelper.instance;
      await db.setSetting(_consentSetting, consent.toString());
    } catch (_) {}
  }

  static String get activeApiKey {
    if (userApiKey != null && userApiKey!.trim().isNotEmpty) {
      return userApiKey!.trim();
    }
    const envKey = String.fromEnvironment('GEMINI_API_KEY');
    return envKey;
  }

  static Future<AiServiceResult> analyzeNote(
    String noteText, {
    bool aiConsent = true,
    http.Client? client,
    String? customApiKey,
  }) async {
    final trimmedNote = noteText.trim();
    if (trimmedNote.isEmpty) {
      return AiServiceResult(
        criteria: [],
        isFromCloudAi: false,
        providerName: 'Không có nội dung',
      );
    }

    final key = (customApiKey != null && customApiKey.trim().isNotEmpty)
        ? customApiKey.trim()
        : activeApiKey;

    // Privacy Protection: If user did NOT consent to cloud AI sharing, or no API key, use Offline Rule Parser
    if (!aiConsent || key.isEmpty) {
      final localCriteria = AiNoteParser.parse(trimmedNote);
      return AiServiceResult(
        criteria: localCriteria,
        isFromCloudAi: false,
        providerName: 'Phân tích tự động (Offline)',
      );
    }

    final httpClient = client ?? http.Client();
    try {
      final endpoint = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_defaultModel:generateContent?key=$key',
      );

      final prompt = '''
Bạn là chuyên gia phân tích dị ứng và tiêu chuẩn dinh dưỡng thực phẩm.
Phân tích ghi chú người dùng sau: "$trimmedNote"

Hãy trả về duy nhất chuỗi JSON hợp lệ (không kèm markdown ```) theo cấu trúc:
{
  "allergens": [
    {
      "key": "mã_dị_ứng_ngắn_gọn (vd: milk, peanut, orange, apple, shrimp, egg, seafood...)",
      "title": "Tên chất dị ứng",
      "quote": "từ trích dẫn nguyên văn trong ghi chú"
    }
  ],
  "nutrition": [
    {
      "key": "mã_chỉ_số (vd: sugars, sodium, total_fat, protein_min, calories, fiber)",
      "title": "Tên tiêu chí dinh dưỡng / mục tiêu",
      "limit": số_thực_ngưỡng_gợi_ý,
      "quote": "từ trích dẫn nguyên văn trong ghi chú"
    }
  ]
}
Nếu ghi chú không chứa tiêu chí ăn uống/dị ứng/dinh dưỡng nào, trả về: {"allergens": [], "nutrition": []}.
''';

      final response = await httpClient
          .post(
            endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'temperature': 0.1,
                'responseMimeType': 'application/json',
              }
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final candidates = body['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final content = candidates.first['content'];
          final parts = content?['parts'] as List?;
          if (parts != null && parts.isNotEmpty) {
            final rawText = parts.first['text'] as String?;
            if (rawText != null && rawText.trim().isNotEmpty) {
              final parsedCriteria = _parseGeminiJson(rawText.trim());
              return AiServiceResult(
                criteria: parsedCriteria,
                isFromCloudAi: true,
                providerName: 'Google Gemini 2.5 Flash',
              );
            }
          }
        }
      }
    } catch (_) {
      // Fallback smoothly on network error, timeout, or invalid API key
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }

    final localCriteria = AiNoteParser.parse(trimmedNote);
    return AiServiceResult(
      criteria: localCriteria,
      isFromCloudAi: false,
      providerName: 'Phân tích tự động (Offline)',
    );
  }

  static List<ExtractedCriterion> _parseGeminiJson(String jsonText) {
    try {
      var clean = jsonText.trim();
      if (clean.startsWith('```json')) {
        clean = clean.substring(7);
      }
      if (clean.startsWith('```')) {
        clean = clean.substring(3);
      }
      if (clean.endsWith('```')) {
        clean = clean.substring(0, clean.length - 3);
      }
      clean = clean.trim();

      final data = jsonDecode(clean);
      final List<ExtractedCriterion> list = [];

      if (data is Map) {
        if (data['allergens'] is List) {
          for (final a in data['allergens']) {
            if (a is Map) {
              final key = a['key']?.toString().toLowerCase().trim() ?? '';
              final title = a['title']?.toString() ?? 'Dị ứng $key';
              final quote = a['quote']?.toString() ?? key;
              if (key.isNotEmpty) {
                list.add(ExtractedCriterion(
                  id: 'allergen_$key',
                  title: title,
                  subtitle: 'Gợi ý từ Gemini AI · Tránh $title',
                  quote: quote,
                  type: 'allergen',
                  allergenKey: key,
                ));
              }
            }
          }
        }

        if (data['nutrition'] is List) {
          for (final n in data['nutrition']) {
            if (n is Map) {
              final key = n['key']?.toString().toLowerCase().trim() ?? '';
              final title = n['title']?.toString() ?? 'Chỉ số $key';
              final limit = (n['limit'] as num?)?.toDouble() ?? 10.0;
              final quote = n['quote']?.toString() ?? key;
              if (key.isNotEmpty) {
                list.add(ExtractedCriterion(
                  id: 'nutrition_$key',
                  title: title,
                  subtitle: 'Mức Gemini AI gợi ý: ≤ $limit',
                  quote: quote,
                  type: 'nutrition',
                  nutritionKey: key,
                  targetValue: limit,
                ));
              }
            }
          }
        }
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<AiChatReply> askAboutProduct({
    required Food food,
    required String question,
    UserProfile? profile,
    bool aiConsent = true,
    http.Client? client,
    String? customApiKey,
  }) async {
    final cleanQuestion = question.trim();
    final key = (customApiKey != null && customApiKey.trim().isNotEmpty)
        ? customApiKey.trim()
        : activeApiKey;

    if (!aiConsent || key.isEmpty || cleanQuestion.isEmpty) {
      return AiChatReply(
        text: _buildOfflineProductAnswer(
          food: food,
          question: cleanQuestion,
          profile: profile,
        ),
        isFromCloudAi: false,
        providerName: 'Trợ lý Ăn Lành (Offline)',
      );
    }

    final allergenList = (profile?.allergens ?? const <String>[])
        .map(ProfileLabels.allergenLabel)
        .join(', ');
    final targetSummary = ProfileLabels.summarizeTargets(
      profile?.nutritionTargets ?? const <String, double>{},
    );

    final prompt = '''
Bạn là trợ lý dinh dưỡng của ứng dụng Ăn Lành. Hãy trả lời ngắn gọn bằng tiếng Việt (3-5 câu), chỉ dựa trên thông tin sản phẩm và hồ sơ người dùng dưới đây, không bịa đặt số liệu.

Sản phẩm: ${food.name} (${food.brand}, mã vạch: ${food.barcode})
Thành phần: ${food.ingredients}
Đường /100g: ${food.sugar}
Muối /100g: ${food.salt}
NOVA: ${food.nova} | Nutri-Score: ${food.nutriScore} | Eco-Score: ${food.ecoScore}
Kết luận hiện tại: ${food.reason}

Hồ sơ người dùng:
- Dị ứng cần tránh: ${allergenList.isEmpty ? 'Không có' : allergenList}
- Ngưỡng dinh dưỡng: $targetSummary

Câu hỏi: "$cleanQuestion"
''';

    final httpClient = client ?? http.Client();
    try {
      final endpoint = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_defaultModel:generateContent?key=$key',
      );
      final response = await httpClient
          .post(
            endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'temperature': 0.2,
              }
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final candidates = body['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final content = candidates.first['content'];
          final parts = content?['parts'] as List?;
          if (parts != null && parts.isNotEmpty) {
            final rawText = parts.first['text'] as String?;
            if (rawText != null && rawText.trim().isNotEmpty) {
              return AiChatReply(
                text: rawText.trim(),
                isFromCloudAi: true,
                providerName: 'Google Gemini 2.5 Flash',
              );
            }
          }
        }
      }
    } catch (_) {
      // Fallback smoothly on network error, timeout, or invalid API key
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }

    return AiChatReply(
      text: _buildOfflineProductAnswer(
        food: food,
        question: cleanQuestion,
        profile: profile,
      ),
      isFromCloudAi: false,
      providerName: 'Trợ lý Ăn Lành (Offline)',
    );
  }

  static double? _tryParseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final d = value.toDouble();
      return (d.isFinite && d >= 0) ? d : null;
    }
    if (value is String) {
      final match = RegExp(r'[0-9]+([.,][0-9]+)?').firstMatch(value);
      if (match == null) return null;
      final parsed = double.tryParse(match.group(0)!.replaceAll(',', '.'));
      return (parsed != null && parsed.isFinite && parsed >= 0) ? parsed : null;
    }
    return null;
  }

  static Future<AiIngredientOcrResult> extractIngredientsFromImage(
    File imageFile, {
    bool aiConsent = true,
    http.Client? client,
    String? customApiKey,
  }) async {
    final key = (customApiKey != null && customApiKey.trim().isNotEmpty)
        ? customApiKey.trim()
        : activeApiKey;
    if (!aiConsent || key.isEmpty || !await imageFile.exists()) {
      return const AiIngredientOcrResult(isFromCloudAi: false);
    }

    final httpClient = client ?? http.Client();
    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);
      final endpoint = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_defaultModel:generateContent?key=$key',
      );
      const prompt = '''
Đọc ảnh nhãn bao bì thực phẩm này (có thể gồm cả bảng thành phần lẫn bảng giá trị dinh dưỡng).
Trích xuất cả hai phần trong một lần và quy đổi các chỉ số dinh dưỡng về trên 100 g hoặc 100 ml nếu có thể. Nếu nhãn chỉ ghi Natri/Sodium (mg), tự quy đổi sang muối bằng công thức salt_g = sodium_mg / 1000 * 2.5.
Trả về duy nhất JSON hợp lệ không kèm markdown:
{
  "product_name": "tên sản phẩm nếu thấy hoặc chuỗi rỗng",
  "ingredients_text": "toàn bộ văn bản thành phần đọc được từ nhãn hoặc chuỗi rỗng",
  "serving_size": "khẩu phần ghi trên nhãn (VD: 100 g, 30 g) hoặc chuỗi rỗng",
  "sugars_g_100g": số thực hoặc null,
  "salt_g_100g": số thực hoặc null,
  "calories_kcal_100g": số thực hoặc null,
  "protein_g_100g": số thực hoặc null,
  "fat_g_100g": số thực hoặc null,
  "fiber_g_100g": số thực hoặc null
}
''';

      final response = await httpClient
          .post(
            endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                    {
                      'inlineData': {
                        'mimeType': 'image/jpeg',
                        'data': base64Image,
                      }
                    }
                  ]
                }
              ],
              'generationConfig': {
                'temperature': 0.1,
                'responseMimeType': 'application/json',
              }
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final candidates = body['candidates'] as List?;
        final parts = candidates?.firstOrNull?['content']?['parts'] as List?;
        final rawText = parts?.firstOrNull?['text'] as String?;
        if (rawText != null && rawText.trim().isNotEmpty) {
          var clean = rawText.trim();
          if (clean.startsWith('```json')) clean = clean.substring(7);
          if (clean.startsWith('```')) clean = clean.substring(3);
          if (clean.endsWith('```')) clean = clean.substring(0, clean.length - 3);
          final parsed = jsonDecode(clean.trim());
          if (parsed is Map) {
            final name = parsed['product_name']?.toString().trim();
            final ing = parsed['ingredients_text']?.toString().trim();
            final serving = parsed['serving_size']?.toString().trim();
            return AiIngredientOcrResult(
              productName: (name != null && name.isNotEmpty) ? name : null,
              ingredientsText: (ing != null && ing.isNotEmpty) ? ing : null,
              servingSize:
                  (serving != null && serving.isNotEmpty) ? serving : null,
              sugarsPer100g: _tryParseDouble(parsed['sugars_g_100g']),
              saltPer100g: _tryParseDouble(parsed['salt_g_100g']),
              caloriesPer100g: _tryParseDouble(parsed['calories_kcal_100g']),
              proteinPer100g: _tryParseDouble(parsed['protein_g_100g']),
              fatPer100g: _tryParseDouble(parsed['fat_g_100g']),
              fiberPer100g: _tryParseDouble(parsed['fiber_g_100g']),
              isFromCloudAi: true,
            );
          }
        }
      }
    } catch (_) {
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }
    return const AiIngredientOcrResult(isFromCloudAi: false);
  }

  static String _buildOfflineProductAnswer({
    required Food food,
    required String question,
    UserProfile? profile,
  }) {
    final lower = question.toLowerCase();
    final allergens = profile?.allergens ?? const <String>[];
    final targets = profile?.nutritionTargets ?? const <String, double>{};
    final hasIngredients = !ProfileLabels.isMissing(food.ingredients);
    final matchedAllergens = hasIngredients
        ? AllergyEvaluator.evaluate(
            userAllergens: allergens,
            ingredientsText: food.ingredients,
          )
        : const <String>[];

    final sugarVal = ProfileLabels.parseMetricNumber(food.sugar);
    final saltVal = ProfileLabels.parseMetricNumber(food.salt);
    final sugarLimit = targets['sugars'];
    final saltLimit = targets['sodium'];

    final List<String> notes = [];
    if (matchedAllergens.isNotEmpty) {
      notes.add(
        'phát hiện ${matchedAllergens.map(ProfileLabels.allergenLabel).join(', ')}',
      );
    } else if (!hasIngredients) {
      notes.add('chưa có dữ liệu thành phần để kiểm tra dị ứng');
    }

    if (sugarVal != null && sugarLimit != null && sugarVal > sugarLimit) {
      notes.add(
        'đường ${food.sugar}/100 g vượt mức cá nhân (≤ ${ProfileLabels.formatNumber(sugarLimit)} g)',
      );
    }
    if (saltVal != null && saltLimit != null && saltVal > saltLimit) {
      notes.add(
        'muối ${food.salt}/100 g vượt mức cá nhân (≤ ${ProfileLabels.formatNumber(saltLimit)} g)',
      );
    }
    if (food.nova.trim() == '4') {
      notes.add('thuộc nhóm siêu chế biến NOVA 4');
    }

    final summaryDetail = notes.isNotEmpty
        ? 'Điểm cần lưu ý: ${notes.join('; ')}.'
        : (food.result == Result.unknown
            ? 'Sản phẩm còn thiếu một số trường dữ liệu nên cần xem thêm nhãn bao bì.'
            : 'Chưa ghi nhận vi phạm với hồ sơ hiện tại của bạn.');

    if (lower.contains('gym') || lower.contains('tập')) {
      final sugarInfo = ProfileLabels.isMissing(food.sugar)
          ? 'chưa có số liệu đường'
          : 'có ${food.sugar} đường/100 g';
      return 'Đối chiếu cho mục tiêu tập luyện với ${food.name} (${food.brand}): sản phẩm $sugarInfo, muối ${food.salt}, NOVA ${food.nova}. $summaryDetail';
    }
    if (lower.contains('trẻ em') || lower.contains('trẻ')) {
      return 'Với trẻ em khi dùng ${food.name} (${food.brand}): đường ${food.sugar}/100 g, muối ${food.salt}/100 g, Nutri-Score ${food.nutriScore}. $summaryDetail';
    }
    if (lower.contains('thành phần') || lower.contains('dị ứng') || lower.contains('lưu ý')) {
      return 'Thành phần của ${food.name}: ${food.ingredients}. $summaryDetail';
    }

    return 'Đánh giá nhanh cho ${food.name} (${food.brand}): đường ${food.sugar}, muối ${food.salt}, NOVA ${food.nova}, Nutri-Score ${food.nutriScore}. $summaryDetail';
  }
}
