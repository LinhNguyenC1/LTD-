import 'dart:convert';
import 'food.dart';

class ScanHistoryItem {
  final int? id;
  final int? userId;
  final int productId;
  final String evaluationStatus;
  final String? violationReasons;
  final String scannedAt;

  final String? productName;
  final String? brand;
  final String? imageUrl;
  final String? barcode;
  final String? ingredientsText;
  final String? servingSize;
  final String? nutriscoreGrade;
  final String? novaGroup;
  final String? ecoscoreGrade;
  final List<String> allergensTags;
  final bool isIncomplete;
  final List<String> missingFields;
  final Map<String, dynamic>? nutritionData;

  ScanHistoryItem({
    this.id,
    this.userId,
    required this.productId,
    required this.evaluationStatus,
    this.violationReasons,
    required this.scannedAt,
    this.productName,
    this.brand,
    this.imageUrl,
    this.barcode,
    this.ingredientsText,
    this.servingSize,
    this.nutriscoreGrade,
    this.novaGroup,
    this.ecoscoreGrade,
    this.allergensTags = const [],
    this.isIncomplete = false,
    this.missingFields = const [],
    this.nutritionData,
  });

  Result get evaluationResult {
    final status = evaluationStatus.trim().toUpperCase();
    if (status == 'VIOLATION') return Result.bad;
    if (status == 'WARNING' || status == 'WARN') return Result.warn;
    if (status == 'INSUFFICIENT_DATA' || isIncomplete) return Result.unknown;
    return Result.good;
  }

  String _formatNutritionValue(List<String> keys, {String unit = 'g'}) {
    final data = nutritionData;
    if (data == null || data.isEmpty) return 'Chưa có dữ liệu';

    for (final key in keys) {
      final raw = data[key];
      if (raw is num && raw.isFinite) {
        final formatted = raw % 1 == 0
            ? raw.toInt().toString()
            : raw.toString().replaceAll('.', ',');
        return '$formatted $unit';
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final parsed = num.tryParse(raw.trim().replaceAll(',', '.'));
        if (parsed != null && parsed.isFinite) {
          final formatted = parsed % 1 == 0
              ? parsed.toInt().toString()
              : parsed.toString().replaceAll('.', ',');
          return '$formatted $unit';
        }
      }
    }
    return 'Chưa có dữ liệu';
  }

  String formatScanDate({DateTime? now}) {
    final parsed = DateTime.tryParse(scannedAt)?.toLocal();
    if (parsed == null) return scannedAt;

    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final scanDay = DateTime(parsed.year, parsed.month, parsed.day);
    final diffDays = today.difference(scanDay).inDays;

    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');

    if (diffDays == 0) {
      return 'Hôm nay, $hh:$mm';
    }
    if (diffDays == 1) {
      return 'Hôm qua, $hh:$mm';
    }
    final dd = parsed.day.toString().padLeft(2, '0');
    final mo = parsed.month.toString().padLeft(2, '0');
    return '$dd/$mo/${parsed.year}, $hh:$mm';
  }

  Food toFood({DateTime? now}) {
    final res = evaluationResult;
    final String tone;
    switch (res) {
      case Result.good:
        tone = 'green';
        break;
      case Result.warn:
        tone = 'gold';
        break;
      case Result.bad:
        tone = 'brown';
        break;
      case Result.unknown:
        tone = 'slate';
        break;
    }

    final sugarText = _formatNutritionValue(['sugars', 'sugars_100g']);
    final saltText =
        _formatNutritionValue(['sodium', 'sodium_100g', 'salt', 'salt_100g']);
    final novaVal = (novaGroup != null && novaGroup!.trim().isNotEmpty)
        ? novaGroup!.trim()
        : (nutritionData?['nova-group'] ?? nutritionData?['nova']);
    final novaText =
        novaVal != null ? novaVal.toString() : 'Chưa có dữ liệu';
    final ecoText = (ecoscoreGrade != null && ecoscoreGrade!.trim().isNotEmpty)
        ? ecoscoreGrade!.trim().toUpperCase()
        : 'Chưa có dữ liệu';
    final reasonText = (violationReasons != null &&
            violationReasons!.trim().isNotEmpty)
        ? violationReasons!.trim()
        : (res == Result.unknown
            ? 'Sản phẩm chưa đủ dữ liệu chi tiết'
            : 'Đủ dữ liệu, không ghi nhận vi phạm tiêu chí trong hồ sơ.');

    return Food(
      id: barcode ?? productId.toString(),
      brand: (brand != null && brand!.trim().isNotEmpty)
          ? brand!.trim()
          : 'Chưa rõ thương hiệu',
      name: (productName != null && productName!.trim().isNotEmpty)
          ? productName!.trim()
          : 'Sản phẩm #$productId',
      weight: (servingSize != null && servingSize!.trim().isNotEmpty)
          ? servingSize!.trim()
          : '100 g',
      barcode: barcode ?? '',
      tone: tone,
      result: res,
      sugar: sugarText,
      salt: saltText,
      nova: novaText,
      nutriScore: (nutriscoreGrade != null && nutriscoreGrade!.trim().isNotEmpty)
          ? nutriscoreGrade!.trim().toUpperCase()
          : 'Chưa có dữ liệu',
      ecoScore: ecoText,
      reason: reasonText,
      ingredients: (ingredientsText != null &&
              ingredientsText!.trim().isNotEmpty)
          ? ingredientsText!.trim()
          : 'Chưa có dữ liệu',
      allergenWarning: res == Result.bad
          ? reasonText
          : (res == Result.unknown
              ? 'Chưa có dữ liệu'
              : 'Không ghi nhận chất gây dị ứng theo hồ sơ.'),
      scanDate: formatScanDate(now: now),
      summaryTags: reasonText,
      imageUrl: imageUrl,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'product_id': productId,
      'evaluation_status': evaluationStatus,
      'violation_reasons': violationReasons,
      'scanned_at': scannedAt,
    };
  }

  static List<String> _parseStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final clean = raw.trim();
      try {
        final decoded = jsonDecode(clean);
        if (decoded is List) {
          return decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      } catch (_) {}
      return clean
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  factory ScanHistoryItem.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic>? parsedNutrition;
    final rawNutrition = map['nutrition_data'];
    if (rawNutrition is String && rawNutrition.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawNutrition);
        if (decoded is Map<String, dynamic>) {
          parsedNutrition = decoded;
        }
      } catch (_) {
        parsedNutrition = null;
      }
    }

    final rawNova = map['nova_group']?.toString().trim();

    return ScanHistoryItem(
      id: map['id'] as int?,
      userId: map['user_id'] as int?,
      productId: map['product_id'] as int,
      evaluationStatus: map['evaluation_status'] as String,
      violationReasons: map['violation_reasons'] as String?,
      scannedAt: map['scanned_at'] as String,
      productName: map['product_name'] as String?,
      brand: map['brand'] as String?,
      imageUrl: map['image_url'] as String?,
      barcode: map['barcode'] as String?,
      ingredientsText: map['ingredients_text'] as String?,
      servingSize: map['serving_size'] as String?,
      nutriscoreGrade: map['nutriscore_grade'] as String?,
      novaGroup: (rawNova != null && rawNova.isNotEmpty) ? rawNova : null,
      ecoscoreGrade: map['ecoscore_grade'] as String?,
      allergensTags: _parseStringList(map['allergens_tags']),
      isIncomplete: (map['is_incomplete'] as int? ?? 0) == 1,
      missingFields: _parseStringList(map['missing_fields']),
      nutritionData: parsedNutrition,
    );
  }
}
