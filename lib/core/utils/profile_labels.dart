class ProfileLabels {
  static const Map<String, String> _allergenNames = {
    'milk': 'Dị ứng sữa',
    'peanut': 'Dị ứng đậu phộng',
    'peanuts': 'Dị ứng đậu phộng',
    'gluten': 'Dị ứng gluten',
    'soy': 'Dị ứng đậu nành',
    'egg': 'Dị ứng trứng',
    'shrimp': 'Dị ứng tôm / tép',
    'crab': 'Dị ứng cua / ghẹ',
    'seafood': 'Dị ứng hải sản',
    'fish': 'Dị ứng cá biển',
    'tree_nuts': 'Dị ứng hạt cây',
    'nuts': 'Dị ứng hạt cây',
    'sesame': 'Dị ứng mè / vừng',
    'celery': 'Dị ứng cần tây',
    'mustard': 'Dị ứng mù tạt',
    'sulfite': 'Dị ứng sulfite',
    'msg': 'Không dùng bột ngọt',
    'corn': 'Dị ứng bắp / ngô',
    'yeast': 'Dị ứng men',
    'chili': 'Tránh ớt / cay',
    'beef': 'Tránh thịt bò',
    'chocolate': 'Dị ứng cacao / sô-cô-la',
  };

  static const Set<String> _minTargetKeys = {
    'protein_min',
    'fiber',
    'calcium',
    'iron',
    'vitamin_c',
  };

  static const Map<String, String> _nutritionShortNames = {
    'sugars': 'Đường',
    'sodium': 'Muối',
    'total_fat': 'Chất béo',
    'protein_min': 'Đạm',
    'calories': 'Calo',
    'fiber': 'Chất xơ',
    'carbs': 'Tinh bột',
    'sat_fat': 'Béo bão hòa',
    'trans_fat': 'Trans fat',
    'cholesterol': 'Cholesterol',
    'calcium': 'Canxi',
    'iron': 'Sắt',
    'potassium': 'Kali',
    'vitamin_c': 'Vitamin C',
  };

  static String allergenLabel(String code) {
    final normalized = code.toLowerCase().trim();
    if (_allergenNames.containsKey(normalized)) {
      return _allergenNames[normalized]!;
    }
    if (normalized.startsWith('custom_')) {
      final raw = normalized.startsWith('custom_allg_')
          ? normalized.substring('custom_allg_'.length)
          : normalized.substring('custom_'.length);
      final readable = raw.replaceAll('_', ' ').trim();
      if (readable.isEmpty || RegExp(r'^\d+$').hasMatch(readable)) {
        return 'Dị ứng tùy chỉnh';
      }
      return 'Dị ứng ${readable[0].toUpperCase()}${readable.substring(1)}';
    }
    if (normalized.isEmpty) return 'Dị ứng';
    return 'Dị ứng $normalized';
  }

  static String nutritionLabel(String key) {
    return _nutritionShortNames[key] ?? key;
  }

  static bool isMinTarget(String key) => _minTargetKeys.contains(key);

  static String nutritionUnit(String key) {
    if (key == 'calories' || key == 'energy_kcal') return 'kcal';
    if (key == 'cholesterol' ||
        key == 'calcium' ||
        key == 'iron' ||
        key == 'potassium' ||
        key == 'vitamin_c') {
      return 'mg';
    }
    return 'g';
  }

  static String formatNumber(double value) {
    if (value % 1 == 0) {
      return value.toInt().toString();
    }
    return value.toString().replaceAll('.', ',');
  }

  static String summarizeTargets(Map<String, double> targets) {
    final activeEntries = targets.entries.where((e) => e.value > 0).toList();
    if (activeEntries.isEmpty) {
      return 'Chưa đặt ngưỡng dinh dưỡng cá nhân';
    }

    const int maxPreview = 3;
    final preview = activeEntries.take(maxPreview).map((entry) {
      final label = nutritionLabel(entry.key);
      final op = isMinTarget(entry.key) ? '≥' : '≤';
      final unit = nutritionUnit(entry.key);
      return '$label $op ${formatNumber(entry.value)} $unit';
    }).toList();

    if (activeEntries.length > maxPreview) {
      preview.add('+${activeEntries.length - maxPreview} mục');
    }
    return preview.join(' · ');
  }

  static bool isMissing(String? raw) {
    if (raw == null) return true;
    final trimmed = raw.trim();
    return trimmed.isEmpty ||
        trimmed == 'Chưa có dữ liệu' ||
        trimmed == 'Chưa có' ||
        trimmed == 'Chưa có thông tin thành phần';
  }

  static double? parseMetricNumber(String? raw) {
    if (isMissing(raw)) return null;
    final clean = raw!.trim().replaceAll(',', '.');
    final match = RegExp(r'(\d+(\.\d+)?)').firstMatch(clean);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
  }
}
