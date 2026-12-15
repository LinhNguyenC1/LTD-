import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:an_lanh/data/remote/open_food_facts_api.dart';
import 'package:an_lanh/core/constants/api_constants.dart';

void main() {
  group('OpenFoodFactsApi Remote Client Tests', () {
    test('returns formatError when barcode is empty or whitespace', () async {
      final api = OpenFoodFactsApi();
      final res1 = await api.fetchProduct('');
      expect(res1.isFormatError, isTrue);
      expect(res1.errorMessage, contains('Mã vạch không được để trống'));

      final res2 = await api.fetchProduct('   ');
      expect(res2.isFormatError, isTrue);
    });

    test('parses 200 OK valid product with complete nutriments and fields', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.host, 'world.openfoodfacts.org');
        expect(request.url.path, '${ApiConstants.productEndpoint}/3017620422003.json');
        expect(request.headers['User-Agent'], ApiConstants.userAgentHeader);
        expect(request.headers['Accept'], ApiConstants.acceptHeader);

        final body = jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Nutella B-ready',
            'brands': 'Ferrero',
            'image_url': 'https://images.openfoodfacts.org/nutella.jpg',
            'ingredients_text': 'Đường, dầu cọ, hạt dẻ 13%, sữa bột tách kem 8.7%, cacao',
            'serving_size': '22 g',
            'nutriscore_grade': 'e',
            'nutriments': {
              'energy-kcal_100g': 521,
              'fat_100g': 27.0,
              'saturated-fat_100g': 9.5,
              'sugars_100g': 45.4,
              'proteins_100g': 7.2,
              'salt_100g': 0.53,
              'sodium_100g': 0.21,
            },
          },
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('3017620422003');

      expect(response.isSuccess, isTrue);
      expect(response.product, isNotNull);
      final product = response.product!;
      expect(product.barcode, '3017620422003');
      expect(product.productName, 'Nutella B-ready');
      expect(product.brand, 'Ferrero');
      expect(product.imageUrl, 'https://images.openfoodfacts.org/nutella.jpg');
      expect(product.servingSize, '22 g');
      expect(product.nutriscoreGrade, 'e');
      expect(product.isIncomplete, isFalse);
      expect(product.missingFields, isEmpty);

      expect(response.nutrition, isNotNull);
      final nutriments = response.nutrition!.nutritionData;
      // Standard 100g keys
      expect(nutriments['sugars_100g'], 45.4);
      expect(nutriments['fat_100g'], 27.0);
      expect(nutriments['energy-kcal_100g'], 521);
      // Normalized short keys
      expect(nutriments['sugars'], 45.4);
      expect(nutriments['fat'], 27.0);
      expect(nutriments['energy_kcal'], 521);
      expect(nutriments['saturated_fat'], 9.5);
      expect(nutriments['protein'], 7.2);
      expect(nutriments['salt'], 0.53);
      expect(nutriments['sodium'], 0.21);
    });

    test('returns notFound when HTTP 404 is returned', () async {
      final mockClient = MockClient((request) async {
        return http.Response('Not Found', 404);
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('0000000000000');

      expect(response.isNotFound, isTrue);
      expect(response.isSuccess, isFalse);
      expect(response.product, isNull);
    });

    test('returns notFound when API status is 0 or product is null', () async {
      final mockClient = MockClient((request) async {
        final body = jsonEncode({
          'status': 0,
          'status_verbose': 'product not found',
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('9999999999999');

      expect(response.isNotFound, isTrue);
      expect(response.product, isNull);
    });

    test('returns formatError on non-JSON response body', () async {
      final mockClient = MockClient((request) async {
        return http.Response('<html><body>502 Bad Gateway</body></html>', 200,
            headers: {'content-type': 'text/html'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8934567890123');

      expect(response.isFormatError, isTrue);
      expect(response.errorMessage, isNotNull);
    });

    test('detects missing fields and marks isIncomplete = true', () async {
      final mockClient = MockClient((request) async {
        final body = jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Sản phẩm thiếu thành phần',
            // No ingredients_text, no nutriments
          },
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8930001112223');

      expect(response.isSuccess, isTrue);
      expect(response.product, isNotNull);
      expect(response.product!.isIncomplete, isTrue);
      expect(response.product!.missingFields, contains('ingredients_text'));
      expect(response.product!.missingFields, contains('nutriments'));
      expect(response.nutrition, isNull);
    });

    test('returns networkError on ClientException or network failure', () async {
      final mockClient = MockClient((request) async {
        throw http.ClientException('Failed to connect to host');
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8934567890123');

      expect(response.isNetworkError, isTrue);
      expect(response.isSuccess, isFalse);
    });

    test('handles image_front_url and ingredients_text_vi fallbacks', () async {
      final mockClient = MockClient((request) async {
        final body = jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Bánh Mì Việt Nam',
            'image_front_url': 'https://images.openfoodfacts.org/front.jpg',
            'ingredients_text_vi': 'Bột mì, men, nước, muối',
            'nutriments': {'sugars': 2.0},
          },
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8938888888888');

      expect(response.isSuccess, isTrue);
      expect(response.product!.imageUrl, 'https://images.openfoodfacts.org/front.jpg');
      expect(response.product!.ingredientsText, 'Bột mì, men, nước, muối');
      expect(response.product!.isIncomplete, isFalse);
    });

    test('returns networkError when server responds with HTTP 500/502/503 even with JSON body', () async {
      for (final code in [500, 502, 503]) {
        final mockClient = MockClient((request) async {
          final body = jsonEncode({
            'status': 0,
            'status_verbose': 'server error',
            'error': 'Internal server error',
          });
          return http.Response(body, code, headers: {'content-type': 'application/json'});
        });

        final api = OpenFoodFactsApi(client: mockClient);
        final response = await api.fetchProduct('8934567890123');

        expect(response.isNetworkError, isTrue, reason: 'HTTP $code should be classified as networkError');
        expect(response.isNotFound, isFalse);
        expect(response.errorMessage, contains('$code'));
      }
    });

    test('returns formatError when server responds with HTTP 400 or 403 with JSON body', () async {
      for (final code in [400, 403]) {
        final mockClient = MockClient((request) async {
          final body = jsonEncode({
            'status': 0,
            'error': 'Bad Request or Forbidden',
          });
          return http.Response(body, code, headers: {'content-type': 'application/json'});
        });

        final api = OpenFoodFactsApi(client: mockClient);
        final response = await api.fetchProduct('8934567890123');

        expect(response.isFormatError, isTrue, reason: 'HTTP $code should be classified as formatError');
        expect(response.isNotFound, isFalse);
      }
    });

    test('normalizes string-formatted nutrient numbers to num in nutriments', () async {
      final mockClient = MockClient((request) async {
        final body = jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'String Nutrients Product',
            'ingredients_text': 'Đường, Bột',
            'nutriments': {
              'sugars_100g': '15.5',
              'fat_100g': '8.2',
              'energy-kcal_100g': '250',
            },
          },
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8931112223334');

      expect(response.isSuccess, isTrue);
      expect(response.nutrition, isNotNull);
      final data = response.nutrition!.nutritionData;
      expect(data['sugars_100g'], 15.5);
      expect(data['fat_100g'], 8.2);
      expect(data['energy-kcal_100g'], 250);
      expect(data['sugars'], 15.5);
      expect(data['fat'], 8.2);
    });

    test('parses nova_group, ecoscore_grade, allergens_tags and extended nutrients',
        () async {
      final mockClient = MockClient((request) async {
        expect(request.url.queryParameters['fields'], ApiConstants.defaultFields);
        final body = jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Ngũ cốc dinh dưỡng',
            'brands': 'HealthyCo',
            'ingredients_text': 'Yến mạch, sữa, đậu phộng',
            'nova_group': 4,
            'ecoscore_grade': 'B',
            'allergens_tags': ['en:milk', 'EN:PEANUTS', '  '],
            'nutriments': {
              'carbohydrates_100g': 62.5,
              'fiber_100g': 7.5,
              'trans-fat_100g': 0.1,
              'cholesterol_100g': 12.0,
              'calcium_100g': 120.0,
              'iron_100g': 3.5,
              'potassium_100g': 300.0,
              'vitamin-c_100g': 15.0,
            },
          },
        });
        return http.Response(body, 200,
            headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final response = await api.fetchProduct('8935556667778');

      expect(response.isSuccess, isTrue);
      final product = response.product!;
      expect(product.novaGroup, '4');
      expect(product.ecoscoreGrade, 'b');
      expect(product.allergensTags, ['en:milk', 'en:peanuts']);

      final data = response.nutrition!.nutritionData;
      expect(data['carbohydrate'], 62.5);
      expect(data['fiber'], 7.5);
      expect(data['trans_fat'], 0.1);
      expect(data['cholesterol'], 12.0);
      expect(data['calcium'], 120.0);
      expect(data['iron'], 3.5);
      expect(data['potassium'], 300.0);
      expect(data['vitamin_c'], 15.0);
    });

    test('treats unknown or not-applicable ecoscore_grade as null', () async {
      for (final grade in ['unknown', 'not-applicable', '']) {
        final mockClient = MockClient((request) async {
          final body = jsonEncode({
            'status': 1,
            'product': {
              'product_name': 'Eco Null Product',
              'ingredients_text': 'Nước',
              'nova_group': '3',
              'ecoscore_grade': grade,
              'nutriments': {'sugars': 0},
            },
          });
          return http.Response(body, 200,
              headers: {'content-type': 'application/json'});
        });

        final api = OpenFoodFactsApi(client: mockClient);
        final response = await api.fetchProduct('8935556667779');
        expect(response.isSuccess, isTrue);
        expect(response.product!.novaGroup, '3');
        expect(response.product!.ecoscoreGrade, isNull);
      }
    });

    test('searchProducts parses remote search list and skips entries without code', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, ApiConstants.searchEndpoint);
        expect(request.url.queryParameters['search_terms'], 'nutella');
        final body = jsonEncode({
          'products': [
            {
              'code': '3017620422003',
              'product_name_vi': 'Bơ hạt phỉ Nutella',
              'brands': 'Ferrero',
              'nutriments': {'sugars_100g': 56.3},
            },
            {
              'code': '',
              'product_name': 'Invalid No Code',
            },
          ],
        });
        return http.Response(body, 200, headers: {'content-type': 'application/json'});
      });

      final api = OpenFoodFactsApi(client: mockClient);
      final res = await api.searchProducts('nutella');

      expect(res.hasError, isFalse);
      expect(res.items.length, 1);
      expect(res.items.first.product.barcode, '3017620422003');
      expect(res.items.first.product.productName, 'Bơ hạt phỉ Nutella');
      expect(res.items.first.nutrition?.nutritionData['sugars'], 56.3);
    });
  });
}
