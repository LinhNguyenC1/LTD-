import 'package:flutter_test/flutter_test.dart';
import 'package:an_lanh/business_logic/rules/nutrition_evaluator.dart';

void main() {
  group('NutritionEvaluator - Key Aliases', () {
    test('maps profile nutrition keys to OpenFoodFacts/DB keys', () {
      final targets = {
        'total_fat': 15.0,
        'sat_fat': 5.0,
        'calories': 300.0,
        'carbs': 50.0,
        'sodium': 0.3,
      };
      final actualData = {
        'fat_100g': 20.0,
        'saturated-fat_100g': 8.5,
        'energy-kcal_100g': 450,
        'carbohydrates_100g': 65.0,
        'salt_100g': 0.6,
      };

      final violations = NutritionEvaluator.evaluate(
        targets: targets,
        actualData: actualData,
      );

      expect(violations.length, 5);
      expect(violations.any((v) => v.contains('total_fat') && v.contains('20')), isTrue);
      expect(violations.any((v) => v.contains('sat_fat') && v.contains('8.5')), isTrue);
      expect(violations.any((v) => v.contains('calories') && v.contains('450kcal')), isTrue);
      expect(violations.any((v) => v.contains('carbs') && v.contains('65')), isTrue);
      expect(violations.any((v) => v.contains('sodium') && v.contains('0.6')), isTrue);
    });

    test('prefers sodium over salt when both are present', () {
      final violations = NutritionEvaluator.evaluate(
        targets: {'sodium': 0.3},
        actualData: {'sodium_100g': 0.2, 'salt_100g': 0.5},
      );

      expect(violations, isEmpty);
    });
  });

  group('NutritionEvaluator - Minimum vs Maximum Thresholds', () {
    test('evaluates minimum targets (protein_min, fiber, calcium, iron, vitamin_c) with <', () {
      final targets = {
        'protein_min': 15.0,
        'fiber': 5.0,
        'calcium': 120.0,
        'iron': 4.0,
        'vitamin_c': 20.0,
      };

      // Below minimum -> violations
      final lowViolations = NutritionEvaluator.evaluate(
        targets: targets,
        actualData: {
          'proteins_100g': 8.0,
          'fiber_100g': 2.5,
          'calcium_100g': 80.0,
          'iron_100g': 1.5,
          'vitamin-c_100g': 10.0,
        },
      );
      expect(lowViolations.length, 5);
      expect(lowViolations.every((v) => v.contains('chưa đạt mức tối thiểu')), isTrue);

      // Equal or above minimum -> safe
      final metViolations = NutritionEvaluator.evaluate(
        targets: targets,
        actualData: {
          'proteins_100g': 15.0,
          'fiber_100g': 7.5,
          'calcium_100g': 150.0,
          'iron_100g': 4.0,
          'vitamin-c_100g': 25.0,
        },
      );
      expect(metViolations, isEmpty);
    });

    test('evaluates maximum targets (sugars, trans_fat, cholesterol) with >', () {
      final targets = {
        'sugars': 10.0,
        'trans_fat': 0.5,
        'cholesterol': 50.0,
      };

      final violations = NutritionEvaluator.evaluate(
        targets: targets,
        actualData: {
          'sugars_100g': 12.0,
          'trans-fat_100g': 0.5, // equal -> ok
          'cholesterol_100g': 80.0,
        },
      );

      expect(violations.length, 2);
      expect(violations.any((v) => v.contains('sugars') && v.contains('vượt ngưỡng')), isTrue);
      expect(violations.any((v) => v.contains('cholesterol') && v.contains('80.0mg')), isTrue);
    });
  });

  group('NutritionEvaluator - Adversarial & Edge Cases', () {
    test('ignores NaN, Infinity, negative, and malformed values safely', () {
      final violations = NutritionEvaluator.evaluate(
        targets: {
          'sugars': double.nan,
          'protein_min': double.infinity,
          'fiber': -5.0,
          'calories': 200.0,
          'sodium': 1.0,
        },
        actualData: {
          'energy-kcal_100g': 'not_a_number',
          'sodium_100g': -2.0,
        },
      );

      expect(violations, isEmpty);
    });
  });
}
