class AllergyEvaluator {
  static final Map<String, List<String>> allergenKeywords = {
    'milk': [
      'sữa',
      'sua',
      'sữa tươi',
      'sua tuoi',
      'sữa đặc',
      'sua dac',
      'sữa chua',
      'sua chua',
      'bột sữa',
      'sua bot',
      'kem sữa',
      'phô mai',
      'váng sữa',
      'bơ sữa',
      'bo sua',
      'đạm sữa',
      'dam sua',
      'chất béo sữa',
      'chat beo sua',
      'milk',
      'whey',
      'casein',
      'lactose',
      'cheese',
      'cream',
      'en:milk',
    ],
    'peanut': [
      'đậu phộng',
      'lạc',
      'dầu phộng',
      'peanut',
      'peanuts',
      'en:peanuts',
    ],
    'peanuts': [
      'đậu phộng',
      'lạc',
      'dầu phộng',
      'peanut',
      'peanuts',
      'en:peanuts',
    ],
    'gluten': [
      'gluten',
      'bột mì',
      'lúa mì',
      'lúa mạch',
      'yến mạch',
      'wheat',
      'barley',
      'rye',
      'oat',
      'en:gluten',
      'en:wheat',
    ],
    'soy': [
      'đậu nành',
      'đậu tương',
      'đậu hũ',
      'lecithin đậu nành',
      'soy',
      'soya',
      'soybean',
      'soybeans',
      'tofu',
      'en:soybeans',
    ],
    'egg': [
      'trứng',
      'trứng gà',
      'trung ga',
      'trứng vịt',
      'trung vit',
      'trứng muối',
      'trung muoi',
      'lòng trắng',
      'lòng đỏ',
      'albumin',
      'egg',
      'eggs',
      'en:eggs',
    ],
    'shrimp': [
      'tôm',
      'tép',
      'shrimp',
      'prawn',
      'prawns',
      'en:crustaceans',
      'en:shrimp',
    ],
    'crab': [
      'cua',
      'ghẹ',
      'crab',
      'en:crustaceans',
      'en:crab',
    ],
    'seafood': [
      'hải sản',
      'tôm',
      'cua',
      'ghẹ',
      'nghêu',
      'sò',
      'ốc',
      'mực',
      'bạch tuộc',
      'hàu',
      'seafood',
      'shellfish',
      'crustacean',
      'crustaceans',
      'mollusc',
      'molluscs',
      'en:crustaceans',
      'en:molluscs',
      'en:seafood',
    ],
    'fish': [
      'cá',
      'cá hồi',
      'cá ngừ',
      'cá biển',
      'dầu cá',
      'nước mắm',
      'fish',
      'salmon',
      'tuna',
      'anchovy',
      'en:fish',
    ],
    'tree_nuts': [
      'hạt điều',
      'hạnh nhân',
      'óc chó',
      'hạt dẻ',
      'hạt phỉ',
      'mắc ca',
      'hồ đào',
      'noisettes',
      'almond',
      'almonds',
      'cashew',
      'walnut',
      'hazelnut',
      'macadamia',
      'pistachio',
      'pecan',
      'nuts',
      'tree nuts',
      'en:nuts',
    ],
    'nuts': [
      'hạt điều',
      'hạnh nhân',
      'óc chó',
      'hạt dẻ',
      'hạt phỉ',
      'mắc ca',
      'hồ đào',
      'noisettes',
      'almond',
      'almonds',
      'cashew',
      'walnut',
      'hazelnut',
      'macadamia',
      'pistachio',
      'pecan',
      'nuts',
      'tree nuts',
      'en:nuts',
    ],
    'sesame': [
      'mè',
      'vừng',
      'dầu mè',
      'sesame',
      'tahini',
      'en:sesame-seeds',
      'en:sesame',
    ],
    'celery': [
      'cần tây',
      'celery',
      'en:celery',
    ],
    'mustard': [
      'mù tạt',
      'mustard',
      'en:mustard',
    ],
    'sulfite': [
      'sulfite',
      'sulphite',
      'sulfites',
      'sulphites',
      'sulfur dioxide',
      'lưu huỳnh',
      'e220',
      'e221',
      'e222',
      'e223',
      'e224',
      'e228',
      'en:sulphur-dioxide-and-sulphites',
    ],
    'msg': [
      'bột ngọt',
      'mì chính',
      'monosodium glutamate',
      'msg',
      'e621',
      'ajinomoto',
    ],
    'corn': [
      'bắp',
      'ngô',
      'tinh bột bắp',
      'tinh bột ngô',
      'corn',
      'maize',
      'cornstarch',
    ],
    'yeast': [
      'men',
      'men bia',
      'men bánh mì',
      'yeast',
      'brewer yeast',
      'baker yeast',
    ],
    'chili': [
      'ớt',
      'capsaicin',
      'chili',
      'chilli',
      'cay',
      'sa tế',
    ],
    'beef': [
      'thịt bò',
      'bò',
      'beef',
      'en:beef',
    ],
    'chocolate': [
      'cacao',
      'ca cao',
      'sô-cô-la',
      'socola',
      'chocolate',
      'cocoa',
    ],
  };

  static const Set<String> _diacriticInsensitiveWordKeywords = {
    'sua',
  };

  static const Set<String> _wordBoundaryKeywords = {
    'sua',
    'cá',
    'mè',
    'ớt',
    'lạc',
    'men',
    'bắp',
    'ngô',
    'cua',
    'tôm',
    'tép',
    'ghẹ',
    'sò',
    'ốc',
    'mực',
    'hàu',
    'bò',
    'cay',
    'msg',
    'oat',
    'rye',
    'soy',
    'egg',
    'fish',
    'corn',
    'nuts',
    'crab',
    'soya',
    'tofu',
    'eggs',
    'tuna',
    'e220',
    'e221',
    'e222',
    'e223',
    'e224',
    'e228',
    'e621',
  };

  static String _stripDiacritics(String input) {
    var str = input.toLowerCase().replaceAll(RegExp(r'[\u0300-\u036f]'), '');
    const withDiacritics =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const withoutDiacritics =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    for (int i = 0; i < withDiacritics.length; i++) {
      str = str.replaceAll(withDiacritics[i], withoutDiacritics[i]);
    }
    return str;
  }

  static bool _matchesWord(String text, String phrase) {
    final pattern = RegExp(
      r'(^|[^\p{L}\p{N}])' + RegExp.escape(phrase) + r'([^\p{L}\p{N}]|$)',
      unicode: true,
      caseSensitive: false,
    );
    return pattern.hasMatch(text);
  }

  static bool _matchesTag(List<String> tags, String keyword) {
    if (tags.isEmpty) return false;
    final clean = keyword.toLowerCase().trim();
    if (clean.isEmpty) return false;
    if (tags.contains(clean)) return true;
    final bare = clean.startsWith('en:') ? clean.substring(3) : clean;
    if (!bare.contains(':')) {
      final hyphenated = bare.replaceAll(' ', '-');
      return tags.any((t) => t.endsWith(':$bare') || t.endsWith(':$hyphenated'));
    }
    return false;
  }

  static bool _matchesCustomAllergen(
    String code,
    String text,
    String strippedText,
    List<String> tags,
  ) {
    final rawSuffix = code.startsWith('custom_allg_')
        ? code.substring('custom_allg_'.length)
        : code.substring('custom_'.length);
    final phrase = rawSuffix
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (phrase.isEmpty || RegExp(r'^\d+$').hasMatch(phrase)) {
      return false;
    }

    final strippedPhrase = _stripDiacritics(phrase);
    return _matchesWord(text, phrase) ||
        _matchesWord(strippedText, strippedPhrase) ||
        _matchesTag(tags, phrase) ||
        _matchesTag(tags, strippedPhrase);
  }

  static List<String> evaluate({
    required List<String> userAllergens,
    required String? ingredientsText,
    List<String>? allergensTags,
  }) {
    if (userAllergens.isEmpty) return [];

    final text = (ingredientsText ?? '').toLowerCase();
    final strippedText = _stripDiacritics(text);
    final tags = (allergensTags ?? [])
        .map((t) => t.toLowerCase().trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final List<String> violations = [];

    for (final allergen in userAllergens) {
      final code = allergen.toLowerCase().trim();
      if (code.isEmpty) continue;

      if (code.startsWith('custom_') && !allergenKeywords.containsKey(code)) {
        if (_matchesCustomAllergen(code, text, strippedText, tags)) {
          violations.add(allergen);
        }
        continue;
      }

      final rawKeywords = allergenKeywords[code] ?? [code];
      final keywords = rawKeywords.where((kw) => kw.trim().isNotEmpty).toList();
      if (keywords.isEmpty) continue;

      bool found = false;
      for (final kw in keywords) {
        final inText = _wordBoundaryKeywords.contains(kw)
            ? (_matchesWord(text, kw) ||
                (_diacriticInsensitiveWordKeywords.contains(kw) &&
                    _matchesWord(strippedText, kw)))
            : text.contains(kw);
        final strippedKw = _stripDiacritics(kw);
        final inStrippedPhrase = !inText &&
            strippedKw.contains(' ') &&
            _matchesWord(strippedText, strippedKw);
        if (inText || inStrippedPhrase || _matchesTag(tags, kw)) {
          found = true;
          break;
        }
      }

      if (found) {
        violations.add(allergen);
      }
    }

    return violations;
  }
}
