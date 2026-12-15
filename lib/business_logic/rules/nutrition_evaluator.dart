class NutritionEvaluator {
  static const Set<String> minTargetKeys = {
    'protein_min',
    'fiber',
    'calcium',
    'iron',
    'vitamin_c',
  };

  static const Map<String, List<String>> keyAliases = {
    'sugars': ['sugars', 'sugars_100g'],
    'sodium': ['sodium', 'sodium_100g', 'salt', 'salt_100g'],
    'salt': ['salt', 'salt_100g', 'sodium', 'sodium_100g'],
    'total_fat': ['total_fat', 'fat', 'fat_100g'],
    'fat': ['fat', 'fat_100g', 'total_fat'],
    'sat_fat': ['sat_fat', 'saturated_fat', 'saturated-fat_100g'],
    'saturated_fat': ['saturated_fat', 'saturated-fat_100g', 'sat_fat'],
    'trans_fat': ['trans_fat', 'trans-fat_100g'],
    'calories': ['calories', 'energy_kcal', 'energy-kcal_100g'],
    'energy_kcal': ['energy_kcal', 'energy-kcal_100g', 'calories'],
    'carbs': ['carbs', 'carbohydrate', 'carbohydrates_100g'],
    'protein_min': ['protein', 'proteins', 'proteins_100g', 'protein_min'],
    'protein': ['protein', 'proteins', 'proteins_100g'],
    'fiber': ['fiber', 'fiber_100g'],
    'cholesterol': ['cholesterol', 'cholesterol_100g'],
    'calcium': ['calcium', 'calcium_100g'],
    'iron': ['iron', 'iron_100g'],
    'potassium': ['potassium', 'potassium_100g'],
    'vitamin_c': ['vitamin_c', 'vitamin-c_100g'],
  };

  static String _unitFor(String nutrient) {
    if (nutrient == 'calories' || nutrient == 'energy_kcal') return 'kcal';
    if (nutrient == 'cholesterol' ||
        nutrient == 'calcium' ||
        nutrient == 'iron' ||
        nutrient == 'potassium' ||
        nutrient == 'vitamin_c') {
      return 'mg';
    }
    return 'g';
  }

  static num? _parseNum(dynamic val) {
    if (val == null) return null;
    if (val is num) {
      if (!val.toDouble().isFinite || val < 0) return null;
      return val;
    }
    if (val is String) {
      final clean = val.trim().replaceAll(',', '.');
      final parsed = num.tryParse(clean);
      if (parsed != null && parsed.toDouble().isFinite && parsed >= 0) {
        return parsed;
      }
      return null;
    }
    return null;
  }

  static num? _resolveActualValue(
    String nutrient,
    Map<String, dynamic> actualData,
  ) {
    final candidates = keyAliases[nutrient] ?? [nutrient, '${nutrient}_100g'];
    for (final key in candidates) {
      if (actualData.containsKey(key)) {
        final parsed = _parseNum(actualData[key]);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static List<String> evaluate({
    required Map<String, double> targets,
    required Map<String, dynamic> actualData,
  }) {
    final List<String> violations = [];

    targets.forEach((nutrient, limit) {
      if (!limit.isFinite || limit < 0) return;
      final actualVal = _resolveActualValue(nutrient, actualData);
      if (actualVal == null) return;

      final unit = _unitFor(nutrient);
      if (minTargetKeys.contains(nutrient)) {
        if (actualVal.toDouble() < limit) {
          violations.add(
            'Lượng $nutrient ($actualVal$unit) chưa đạt mức tối thiểu ($limit$unit)',
          );
        }
      } else {
        if (actualVal.toDouble() > limit) {
          violations.add(
            'Lượng $nutrient ($actualVal$unit) vượt ngưỡng cho phép ($limit$unit)',
          );
        }
      }
    });

    return violations;
  }
}
