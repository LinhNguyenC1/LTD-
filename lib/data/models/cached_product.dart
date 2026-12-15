import 'dart:convert';

class CachedProduct {
  final int? id;
  final String? barcode;
  final String productName;
  final String? brand;
  final String? imageUrl;
  final String? ingredientsText;
  final String? servingSize;
  final String? nutriscoreGrade;
  final String? novaGroup;
  final String? ecoscoreGrade;
  final List<String> allergensTags;
  final bool isIncomplete;
  final List<String> missingFields;
  final String cachedAt;

  CachedProduct({
    this.id,
    this.barcode,
    required this.productName,
    this.brand,
    this.imageUrl,
    this.ingredientsText,
    this.servingSize,
    this.nutriscoreGrade,
    this.novaGroup,
    this.ecoscoreGrade,
    this.allergensTags = const [],
    this.isIncomplete = false,
    this.missingFields = const [],
    required this.cachedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'barcode': barcode,
      'product_name': productName,
      'brand': brand,
      'image_url': imageUrl,
      'ingredients_text': ingredientsText,
      'serving_size': servingSize,
      'nutriscore_grade': nutriscoreGrade,
      'nova_group': novaGroup,
      'ecoscore_grade': ecoscoreGrade,
      'allergens_tags': jsonEncode(allergensTags),
      'is_incomplete': isIncomplete ? 1 : 0,
      'missing_fields': jsonEncode(missingFields),
      'cached_at': cachedAt,
    };
  }

  static List<String> _decodeStringList(dynamic raw) {
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }
    return [];
  }

  factory CachedProduct.fromMap(Map<String, dynamic> map) {
    final parsedMissing = _decodeStringList(map['missing_fields']);
    final parsedAllergens = _decodeStringList(map['allergens_tags']);
    final rawNova = map['nova_group']?.toString().trim();

    return CachedProduct(
      id: map['id'] as int?,
      barcode: map['barcode'] as String?,
      productName: map['product_name'] as String,
      brand: map['brand'] as String?,
      imageUrl: map['image_url'] as String?,
      ingredientsText: map['ingredients_text'] as String?,
      servingSize: map['serving_size'] as String?,
      nutriscoreGrade: map['nutriscore_grade'] as String?,
      novaGroup: (rawNova != null && rawNova.isNotEmpty) ? rawNova : null,
      ecoscoreGrade: map['ecoscore_grade'] as String?,
      allergensTags: parsedAllergens,
      isIncomplete: (map['is_incomplete'] as int? ?? 0) == 1,
      missingFields: parsedMissing,
      cachedAt: map['cached_at'] as String,
    );
  }

  CachedProduct copyWith({
    int? id,
    String? barcode,
    String? productName,
    String? brand,
    String? imageUrl,
    String? ingredientsText,
    String? servingSize,
    String? nutriscoreGrade,
    String? novaGroup,
    String? ecoscoreGrade,
    List<String>? allergensTags,
    bool? isIncomplete,
    List<String>? missingFields,
    String? cachedAt,
  }) {
    return CachedProduct(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      productName: productName ?? this.productName,
      brand: brand ?? this.brand,
      imageUrl: imageUrl ?? this.imageUrl,
      ingredientsText: ingredientsText ?? this.ingredientsText,
      servingSize: servingSize ?? this.servingSize,
      nutriscoreGrade: nutriscoreGrade ?? this.nutriscoreGrade,
      novaGroup: novaGroup ?? this.novaGroup,
      ecoscoreGrade: ecoscoreGrade ?? this.ecoscoreGrade,
      allergensTags: allergensTags ?? this.allergensTags,
      isIncomplete: isIncomplete ?? this.isIncomplete,
      missingFields: missingFields ?? this.missingFields,
      cachedAt: cachedAt ?? this.cachedAt,
    );
  }
}
