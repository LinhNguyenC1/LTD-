import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:an_lanh/core/services/ai_service.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/user_profile.dart';

void main() {
	group('AiService Unit Tests', () {
		setUp(() {
			AiService.userApiKey = '';
		});

		tearDown(() {
			AiService.userApiKey = 'AIzaSyC1sae0YW8_ol3EFCH-J_krwISZxS28DVA';
		});

		test('returns offline parser result when no API key is provided', () async {
			final res = await AiService.analyzeNote('Tôi dị ứng sữa và đậu phộng');

			expect(res.isFromCloudAi, isFalse);
			expect(res.providerName, contains('Offline'));
			expect(res.criteria.length, 2);
			expect(res.criteria.any((c) => c.allergenKey == 'milk'), isTrue);
			expect(res.criteria.any((c) => c.allergenKey == 'peanut'), isTrue);
		});

		test('parses Gemini API JSON response successfully on HTTP 200', () async {
			const mockGeminiResponse = {
				'candidates': [
					{
						'content': {
							'parts': [
								{
									'text': '''
{
  "allergens": [
    {"key": "shrimp", "title": "Dị ứng tôm", "quote": "tôm"},
    {"key": "egg", "title": "Dị ứng trứng", "quote": "trứng gà"}
  ],
  "nutrition": [
    {"key": "sugars", "title": "Hạn chế đường", "limit": 5.0, "quote": "ít đường"}
  ]
}
'''
								}
							]
						}
					}
				]
			};

			final mockClient = MockClient((request) async {
				expect(request.url.toString(), contains('generativelanguage.googleapis.com'));
				return http.Response(jsonEncode(mockGeminiResponse), 200, headers: {'content-type': 'application/json'});
			});

			final res = await AiService.analyzeNote(
				'Tôi bị dị ứng tôm và trứng gà, muốn ăn ít đường',
				client: mockClient,
				customApiKey: 'test-fake-api-key',
			);

			expect(res.isFromCloudAi, isTrue);
			expect(res.providerName, contains('Gemini'));
			expect(res.criteria.length, 3);
			expect(res.criteria.any((c) => c.allergenKey == 'shrimp'), isTrue);
			expect(res.criteria.any((c) => c.allergenKey == 'egg'), isTrue);
			expect(res.criteria.any((c) => c.nutritionKey == 'sugars' && c.targetValue == 5.0), isTrue);
		});

		test('falls back to local parser when Gemini API returns HTTP 500 error', () async {
			final mockClient = MockClient((request) async {
				return http.Response('Internal Server Error', 500);
			});

			final res = await AiService.analyzeNote(
				'Dị ứng sữa',
				client: mockClient,
				customApiKey: 'test-key',
			);

			expect(res.isFromCloudAi, isFalse);
			expect(res.providerName, contains('Offline'));
			expect(res.criteria.any((c) => c.allergenKey == 'milk'), isTrue);
		});
	});

	group('AiService.askAboutProduct Tests', () {
		const cocaFood = Food(
			id: '5449000000996',
			brand: 'Coca-Cola',
			name: 'Coca-Cola Classic',
			weight: '330 ml',
			barcode: '5449000000996',
			tone: 'brown',
			result: Result.warn,
			sugar: '10.6 g',
			salt: '0 g',
			nova: '4',
			nutriScore: 'E',
			ecoScore: 'C',
			reason: 'Đường vượt mức cá nhân',
			ingredients: 'Nước bão hòa CO2, đường HFCS, màu caramel E150d, caffeine',
			allergenWarning: 'Không ghi nhận chất dị ứng',
			scanDate: 'Hôm nay',
			summaryTags: 'Nutri-Score E',
		);

		setUp(() {
			AiService.userApiKey = '';
		});

		test('returns dynamic product-specific answer offline without hardcoded cake text', () async {
			final profile = UserProfile(
				id: 1,
				name: 'Minh',
				allergens: const ['milk'],
				nutritionTargets: const {'sugars': 5.0},
				updatedAt: '2026-12-15',
			);

			final reply = await AiService.askAboutProduct(
				food: cocaFood,
				question: 'Sản phẩm này có hợp tập gym?',
				profile: profile,
			);

			expect(reply.isFromCloudAi, isFalse);
			expect(reply.text, contains('Coca-Cola Classic'));
			expect(reply.text, contains('10.6 g'));
			expect(reply.text, isNot(contains('Yến mạch 45%')));
			expect(reply.text, isNot(contains('bột sữa 8%')));
		});

		test('calls Gemini API and returns cloud response on HTTP 200', () async {
			final mockClient = MockClient((request) async {
				expect(request.url.toString(), contains('generativelanguage.googleapis.com'));
				final body = jsonEncode({
					'candidates': [
						{
							'content': {
								'parts': [
									{'text': 'Coca-Cola Classic có lượng đường cao (10.6 g/100 g), nên hạn chế khi tập gym.'}
								]
							}
						}
					]
				});
				return http.Response(body, 200, headers: {'content-type': 'application/json'});
			});

			final reply = await AiService.askAboutProduct(
				food: cocaFood,
				question: 'Có hợp tập gym không?',
				client: mockClient,
				customApiKey: 'test-fake-key',
			);

			expect(reply.isFromCloudAi, isTrue);
			expect(reply.providerName, contains('Gemini'));
			expect(reply.text, contains('Coca-Cola Classic'));
		});

		test('askAboutProduct stays offline when aiConsent is false even with key', () async {
			var calledNetwork = false;
			final mockClient = MockClient((request) async {
				calledNetwork = true;
				return http.Response('{}', 200);
			});

			final reply = await AiService.askAboutProduct(
				food: cocaFood,
				question: 'Có hợp tập gym không?',
				aiConsent: false,
				client: mockClient,
				customApiKey: 'test-fake-key',
			);

			expect(calledNetwork, isFalse);
			expect(reply.isFromCloudAi, isFalse);
			expect(reply.providerName, contains('Offline'));
		});
	});
}
