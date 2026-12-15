import 'package:flutter_test/flutter_test.dart';
import 'package:an_lanh/business_logic/rules/allergy_evaluator.dart';

void main() {
  group('AllergyEvaluator - 20 Built-in Allergens & Aliases', () {
    test('detects all 20 profile allergens from Vietnamese and English ingredients', () {
      const sampleCases = <String, String>{
        'milk': 'Đường, bột sữa tách kem, dầu thực vật',
        'peanut': 'Bột mì, đậu phộng rang, muối',
        'gluten': 'Bột mì nguyên cám, nước, men',
        'soy': 'Nước, lecithin đậu nành, đường',
        'egg': 'Bột, trứng gà tươi, bơ thực vật',
        'shrimp': 'Gạo, tôm khô xay, gia vị',
        'crab': 'Nước dùng cua đồng, muối',
        'seafood': 'Mực ống, nghêu, gia vị hải sản',
        'fish': 'Cá hồi phi lê, nước mắm, tiêu',
        'tree_nuts': 'Yến mạch, hạnh nhân cắt lát, hạt điều',
        'sesame': 'Gạo lứt, mè đen rang, muối',
        'celery': 'Cà rốt, cần tây, hành tây',
        'mustard': 'Giấm, hạt mù tạt vàng, muối',
        'sulfite': 'Nho khô, chất bảo quản E220 (sulfite)',
        'msg': 'Muối, đường, bột ngọt (E621)',
        'corn': 'Tinh bột bắp, nước, đường',
        'yeast': 'Bột mì, men bánh mì, muối',
        'chili': 'Ớt tươi, tỏi, giấm',
        'beef': 'Thịt bò Úc, tiêu, tỏi',
        'chocolate': 'Đường, cacao nguyên chất, dầu cọ',
      };

      sampleCases.forEach((allergen, ingredients) {
        final violations = AllergyEvaluator.evaluate(
          userAllergens: [allergen],
          ingredientsText: ingredients,
        );
        expect(
          violations,
          equals([allergen]),
          reason: 'Expected allergen "$allergen" to match "$ingredients"',
        );
      });
    });

    test('supports peanut/peanuts and nuts/tree_nuts aliases', () {
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['peanuts'],
          ingredientsText: 'Kẹo lạc giòn',
        ),
        equals(['peanuts']),
      );
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['nuts'],
          ingredientsText: 'Sữa hạt óc chó và hạt điều',
        ),
        equals(['nuts']),
      );
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['tree_nuts'],
          ingredientsText: 'Socola nhân hạt dẻ',
          allergensTags: const ['en:nuts'],
        ),
        equals(['tree_nuts']),
      );
    });

    test('matches OpenFoodFacts allergensTags including language prefixes', () {
      final violations = AllergyEvaluator.evaluate(
        userAllergens: ['milk', 'shrimp', 'celery', 'mustard', 'sulfite'],
        ingredientsText: 'Unknown ingredients',
        allergensTags: const [
          'en:milk',
          'fr:crustaceans',
          'en:celery',
          'en:mustard',
          'en:sulphur-dioxide-and-sulphites',
        ],
      );

      expect(
        violations,
        containsAll(['milk', 'shrimp', 'celery', 'mustard', 'sulfite']),
      );
    });
  });

  group('AllergyEvaluator - False Positive Prevention', () {
    test('short Vietnamese keywords do not substring-match unrelated words', () {
      // 'cá' must not match 'cacao' or 'các'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['fish'],
          ingredientsText: 'Bột cacao nguyên chất và các loại hạt',
        ),
        isEmpty,
      );

      // 'mè' must not match 'mềm'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['sesame'],
          ingredientsText: 'Bánh bông lan mềm mịn hương vani',
        ),
        isEmpty,
      );

      // 'bò' must not match 'bột mì'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['beef'],
          ingredientsText: 'Bột mì, đường, dầu thực vật',
        ),
        isEmpty,
      );

      // 'milk' must not match 'bơ tỏi'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['milk'],
          ingredientsText: 'Bánh mì sandwich bơ tỏi',
        ),
        isEmpty,
      );

      // 'men' must not match 'menthol'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['yeast'],
          ingredientsText: 'Kẹo bạc hà menthol',
        ),
        isEmpty,
      );

      // 'sua' must not match 'usually' and 'cua' must not match 'của'
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['milk', 'crab', 'chili'],
          ingredientsText: 'Thành phần của cây trà và hương liệu usually natural',
        ),
        isEmpty,
      );
    });

    test('detects unaccented and corrupted Vietnamese milk and multi-word allergens', () {
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['milk'],
          ingredientsText:
              'Sua (97,5%) (nuoc, sua bột, chát béo sua, sua tuoi), dáu thuc vật',
        ),
        equals(['milk']),
      );
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['milk'],
          ingredientsText: 'Nước, s\u0075\u031b\u0303a tươi NFD, đường',
        ),
        equals(['milk']),
      );
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['peanut', 'soy', 'gluten'],
          ingredientsText: 'Bot mi, dau phong rang, lecithin dau nanh',
        ),
        containsAll(['peanut', 'soy', 'gluten']),
      );
    });
  });

  group('AllergyEvaluator - Custom Allergens', () {
    test('matches custom_ slug allergens with and without Vietnamese diacritics', () {
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['custom_cam', 'custom_dau_tay'],
          ingredientsText: 'Nước ép cam nguyên chất, đường, nước',
        ),
        equals(['custom_cam']),
      );

      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['custom_dau_tay'],
          ingredientsText: 'Mứt dâu tây Đà Lạt, đường mía',
        ),
        equals(['custom_dau_tay']),
      );
    });

    test('safely ignores legacy numeric custom_allg_<timestamp> keys without crashing', () {
      expect(
        AllergyEvaluator.evaluate(
          userAllergens: ['custom_allg_1730000000000'],
          ingredientsText: 'Sản phẩm sản xuất năm 1730000000000',
        ),
        isEmpty,
      );
    });
  });
}
