class ApiConstants {
  static const String baseUrl = 'https://world.openfoodfacts.org';
  static const String productEndpoint = '/api/v2/product';
  static const String searchEndpoint = '/cgi/search.pl';
  static const String searchFallbackUrl =
      'https://search.openfoodfacts.org/search';
  static const String defaultFields =
      'code,product_name,product_name_vi,brands,image_url,image_front_url,ingredients_text,ingredients_text_vi,serving_size,nutriscore_grade,nova_group,ecoscore_grade,nutriments,allergens_tags';
  static const String userAgentHeader =
      'AnLanhApp - Dart/Flutter - Version 1.0.0';
  static const String acceptHeader = 'application/json';
  static const Duration defaultTimeout = Duration(seconds: 10);
}
