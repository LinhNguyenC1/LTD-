import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../models/cached_product.dart';
import '../models/product_nutrition.dart';

enum OffStatus { success, notFound, networkError, formatError }

class OffApiResponse {
  final OffStatus status;
  final CachedProduct? product;
  final ProductNutrition? nutrition;
  final String? errorMessage;

  OffApiResponse({
    required this.status,
    this.product,
    this.nutrition,
    this.errorMessage,
  });

  bool get isSuccess => status == OffStatus.success;
  bool get isNotFound => status == OffStatus.notFound;
  bool get isNetworkError => status == OffStatus.networkError;
  bool get isFormatError => status == OffStatus.formatError;

  factory OffApiResponse.success({
    required CachedProduct product,
    ProductNutrition? nutrition,
  }) {
    return OffApiResponse(
      status: OffStatus.success,
      product: product,
      nutrition: nutrition,
    );
  }

  factory OffApiResponse.notFound({String? message}) {
    return OffApiResponse(
      status: OffStatus.notFound,
      errorMessage: message ?? 'Sản phẩm không tìm thấy trên hệ thống.',
    );
  }

  factory OffApiResponse.networkError({String? message}) {
    return OffApiResponse(
      status: OffStatus.networkError,
      errorMessage: message ?? 'Lỗi kết nối mạng, vui lòng thử lại sau.',
    );
  }

  factory OffApiResponse.formatError({String? message}) {
    return OffApiResponse(
      status: OffStatus.formatError,
      errorMessage: message ?? 'Dữ liệu phản hồi từ máy chủ không hợp lệ.',
    );
  }
}

class OffSearchItem {
  final CachedProduct product;
  final ProductNutrition? nutrition;

  const OffSearchItem({
    required this.product,
    this.nutrition,
  });
}

class OffSearchResult {
  final List<OffSearchItem> items;
  final String? errorMessage;

  const OffSearchResult({
    required this.items,
    this.errorMessage,
  });

  bool get hasError => errorMessage != null;
}

typedef ApiResponse<T> = OffApiResponse;
typedef OpenFoodFactsClient = OpenFoodFactsApi;

class OpenFoodFactsApi {
  final http.Client _client;
  final Duration timeout;

  OpenFoodFactsApi({
    http.Client? client,
    Duration? timeout,
  })  : _client = client ?? http.Client(),
        timeout = timeout ?? ApiConstants.defaultTimeout;

  static String? _firstNonEmpty(List<dynamic> candidates) {
    for (final item in candidates) {
      if (item is String && item.trim().isNotEmpty) {
        return item.trim();
      }
    }
    return null;
  }

  static String? _extractBrand(dynamic rawBrands) {
    if (rawBrands is String) {
      final s = rawBrands.trim();
      return s.isNotEmpty ? s : null;
    }
    if (rawBrands is List) {
      final cleaned = rawBrands
          .map((e) {
            var s = e.toString().trim();
            final colon = s.indexOf(':');
            if (colon > 0 && colon <= 4) {
              s = s.substring(colon + 1).trim();
            }
            return s;
          })
          .where((s) => s.isNotEmpty)
          .toList();
      return cleaned.isNotEmpty ? cleaned.join(', ') : null;
    }
    return null;
  }

  ({CachedProduct product, ProductNutrition? nutrition}) _parseProductMap(
    String barcode,
    Map<String, dynamic> productMap,
  ) {
    final now = DateTime.now().toIso8601String();
    final productName = _firstNonEmpty([
          productMap['product_name_vi'],
          productMap['product_name'],
        ]) ??
        'Sản phẩm không tên';
    final brand = _extractBrand(productMap['brands']);
    final imageUrl = _firstNonEmpty([
      productMap['image_url'],
      productMap['image_front_url'],
    ]);
    final ingredientsText = _firstNonEmpty([
      productMap['ingredients_text_vi'],
      productMap['ingredients_text'],
    ]);
    final servingSize = _firstNonEmpty([productMap['serving_size']]);
    final nutriscoreGrade = _firstNonEmpty([productMap['nutriscore_grade']]);

    final rawNova =
        (productMap['nova_group'] ?? productMap['nova_groups'])?.toString().trim();
    final novaGroup = (rawNova != null && rawNova.isNotEmpty) ? rawNova : null;

    final rawEco = (productMap['ecoscore_grade'] as String?)?.trim().toLowerCase();
    final ecoscoreGrade = (rawEco != null &&
            rawEco.isNotEmpty &&
            rawEco != 'unknown' &&
            rawEco != 'not-applicable')
        ? rawEco
        : null;

    final rawAllergens = productMap['allergens_tags'];
    final List<String> allergensTags = rawAllergens is List
        ? rawAllergens
            .map((e) => e.toString().trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final List<String> missingFields = [];
    if (ingredientsText == null || ingredientsText.isEmpty) {
      missingFields.add('ingredients_text');
    }

    final rawNutriments = productMap['nutriments'] as Map<String, dynamic>?;
    Map<String, dynamic>? nutriments;

    if (rawNutriments != null && rawNutriments.isNotEmpty) {
      nutriments = <String, dynamic>{};
      for (final entry in rawNutriments.entries) {
        final val = entry.value;
        if (val is num) {
          nutriments[entry.key] = val;
        } else if (val is String) {
          final parsed = num.tryParse(val.trim());
          nutriments[entry.key] = parsed ?? val;
        } else {
          nutriments[entry.key] = val;
        }
      }

      void syncNutrient(String shortKey, String fullKey) {
        if (nutriments!.containsKey(fullKey) && !nutriments.containsKey(shortKey)) {
          nutriments[shortKey] = nutriments[fullKey];
        } else if (nutriments.containsKey(shortKey) && !nutriments.containsKey(fullKey)) {
          nutriments[fullKey] = nutriments[shortKey];
        }
      }

      syncNutrient('energy_kcal', 'energy-kcal_100g');
      syncNutrient('sugars', 'sugars_100g');
      syncNutrient('fat', 'fat_100g');
      syncNutrient('saturated_fat', 'saturated-fat_100g');
      syncNutrient('protein', 'proteins_100g');
      syncNutrient('salt', 'salt_100g');
      syncNutrient('sodium', 'sodium_100g');
      syncNutrient('carbohydrate', 'carbohydrates_100g');
      syncNutrient('fiber', 'fiber_100g');
      syncNutrient('trans_fat', 'trans-fat_100g');
      syncNutrient('cholesterol', 'cholesterol_100g');
      syncNutrient('calcium', 'calcium_100g');
      syncNutrient('iron', 'iron_100g');
      syncNutrient('potassium', 'potassium_100g');
      syncNutrient('vitamin_c', 'vitamin-c_100g');
    }

    if (nutriments == null || nutriments.isEmpty) {
      missingFields.add('nutriments');
    }

    final cachedProduct = CachedProduct(
      barcode: barcode,
      productName: productName,
      brand: brand,
      imageUrl: imageUrl,
      ingredientsText: ingredientsText,
      servingSize: servingSize,
      nutriscoreGrade: nutriscoreGrade,
      novaGroup: novaGroup,
      ecoscoreGrade: ecoscoreGrade,
      allergensTags: allergensTags,
      isIncomplete: missingFields.isNotEmpty,
      missingFields: missingFields,
      cachedAt: now,
    );

    final ProductNutrition? nutrition =
        (nutriments != null && nutriments.isNotEmpty)
            ? ProductNutrition(productId: 0, nutritionData: nutriments)
            : null;

    return (product: cachedProduct, nutrition: nutrition);
  }

  Future<OffApiResponse> fetchProduct(String barcode) async {
    final cleanBarcode = barcode.trim();
    if (cleanBarcode.isEmpty) {
      return OffApiResponse.formatError(message: 'Mã vạch không được để trống.');
    }

    final url = Uri.parse(
      '${ApiConstants.baseUrl}${ApiConstants.productEndpoint}/$cleanBarcode.json?fields=${ApiConstants.defaultFields}',
    );

    try {
      final response = await _client.get(
        url,
        headers: {
          'User-Agent': ApiConstants.userAgentHeader,
          'Accept': ApiConstants.acceptHeader,
        },
      ).timeout(timeout);

      if (response.statusCode == 404) {
        return OffApiResponse.notFound();
      }
      if (response.statusCode >= 500) {
        return OffApiResponse.networkError(
          message:
              'Máy chủ phản hồi lỗi (${response.statusCode}). Vui lòng thử lại sau.',
        );
      }
      if (response.statusCode >= 400 && response.statusCode != 404) {
        return OffApiResponse.formatError(
          message: 'Yêu cầu không hợp lệ (${response.statusCode}).',
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      if (!contentType.contains('json') && !response.body.trim().startsWith('{')) {
        return OffApiResponse.formatError(
          message: 'Phản hồi không phải định dạng JSON hợp lệ.',
        );
      }

      Map<String, dynamic> json;
      try {
        json = jsonDecode(response.body) as Map<String, dynamic>;
      } on FormatException {
        return OffApiResponse.formatError();
      }

      final statusNum = json['status'] as int? ?? 0;
      if (statusNum == 0 || json['product'] == null) {
        return OffApiResponse.notFound();
      }

      final productMap = json['product'] as Map<String, dynamic>;
      final parsed = _parseProductMap(cleanBarcode, productMap);
      return OffApiResponse.success(
        product: parsed.product,
        nutrition: parsed.nutrition,
      );
    } on SocketException {
      return OffApiResponse.networkError();
    } on TimeoutException {
      return OffApiResponse.networkError(
        message: 'Hết thời gian chờ kết nối (Timeout).',
      );
    } on http.ClientException {
      return OffApiResponse.networkError();
    } catch (e) {
      return OffApiResponse.formatError(message: 'Lỗi xử lý: $e');
    }
  }

  Future<OffSearchResult> searchProducts(
    String query, {
    int pageSize = 15,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      return const OffSearchResult(items: []);
    }

    final primaryUrl =
        Uri.parse('${ApiConstants.baseUrl}${ApiConstants.searchEndpoint}')
            .replace(
      queryParameters: {
        'search_terms': cleanQuery,
        'search_simple': '1',
        'action': 'process',
        'json': '1',
        'page_size': '$pageSize',
        'fields': ApiConstants.defaultFields,
      },
    );

    final fallbackUrl = Uri.parse(ApiConstants.searchFallbackUrl).replace(
      queryParameters: {
        'q': cleanQuery,
        'page_size': '$pageSize',
        'fields': ApiConstants.defaultFields,
      },
    );

    try {
      http.Response? response;
      try {
        response = await _client.get(
          primaryUrl,
          headers: {
            'User-Agent': ApiConstants.userAgentHeader,
            'Accept': ApiConstants.acceptHeader,
          },
        ).timeout(timeout);
      } on TimeoutException {
        response = null;
      }

      if (response == null ||
          response.statusCode == 429 ||
          response.statusCode >= 500) {
        final fallbackResponse = await _client.get(
          fallbackUrl,
          headers: {
            'User-Agent': ApiConstants.userAgentHeader,
            'Accept': ApiConstants.acceptHeader,
          },
        ).timeout(timeout);
        response = fallbackResponse;
      }

      if (response.statusCode >= 500) {
        return OffSearchResult(
          items: const [],
          errorMessage:
              'Máy chủ Open Food Facts đang bận (${response.statusCode}).',
        );
      }
      if (response.statusCode >= 400) {
        return OffSearchResult(
          items: const [],
          errorMessage: 'Không thể tìm kiếm trực tuyến (${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const OffSearchResult(
          items: [],
          errorMessage: 'Dữ liệu tìm kiếm không hợp lệ.',
        );
      }

      final rawProducts = decoded['products'] ?? decoded['hits'];
      if (rawProducts is! List) {
        return const OffSearchResult(items: []);
      }

      final List<OffSearchItem> items = [];
      for (final raw in rawProducts) {
        if (raw is! Map<String, dynamic>) continue;
        final code = (raw['code'] ?? '').toString().trim();
        if (code.isEmpty) continue;
        final parsed = _parseProductMap(code, raw);
        items.add(
          OffSearchItem(
            product: parsed.product,
            nutrition: parsed.nutrition,
          ),
        );
      }
      return OffSearchResult(items: items);
    } on SocketException {
      return const OffSearchResult(
        items: [],
        errorMessage: 'Không có kết nối mạng để tìm kiếm trực tuyến.',
      );
    } on TimeoutException {
      return const OffSearchResult(
        items: [],
        errorMessage: 'Hết thời gian chờ khi tìm trên Open Food Facts.',
      );
    } on http.ClientException {
      return const OffSearchResult(
        items: [],
        errorMessage: 'Lỗi kết nối mạng khi tìm kiếm trực tuyến.',
      );
    } catch (_) {
      return const OffSearchResult(
        items: [],
        errorMessage: 'Không thể xử lý kết quả tìm kiếm trực tuyến.',
      );
    }
  }
}
