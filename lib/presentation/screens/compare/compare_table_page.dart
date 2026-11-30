import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/rules/allergy_evaluator.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/food.dart';
import '../../widgets/pack_widget.dart';
import 'compare_select_page.dart';

class _FoodEval {
  final Result verdict;
  final int allergenViolationCount;
  final bool sugarExceeded;
  final bool saltExceeded;
  final bool hasMissingIngredients;

  const _FoodEval({
    required this.verdict,
    required this.allergenViolationCount,
    required this.sugarExceeded,
    required this.saltExceeded,
    required this.hasMissingIngredients,
  });
}

class CompareTablePage extends StatelessWidget {
  const CompareTablePage({super.key, required this.foodA, required this.foodB});
  final Food foodA;
  final Food foodB;

  static const String _missingLabel = 'Chưa có dữ liệu';

  static String _displayOrMissing(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed == 'Chưa có' ||
        trimmed == _missingLabel ||
        trimmed == 'Chưa có thông tin thành phần') {
      return _missingLabel;
    }
    return trimmed;
  }

  static double? _parseNum(String raw) {
    final clean = raw.trim().replaceAll(',', '.');
    final match = RegExp(r'(\d+(\.\d+)?)').firstMatch(clean);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
  }

  static String _allergenLabel(String code) {
    switch (code.toLowerCase().trim()) {
      case 'milk':
        return 'Dị ứng sữa';
      case 'peanut':
      case 'peanuts':
        return 'Đậu phộng';
      case 'soy':
        return 'Dị ứng đậu nành';
      case 'gluten':
        return 'Dị ứng gluten';
      case 'egg':
        return 'Dị ứng trứng';
      case 'nuts':
      case 'tree_nuts':
        return 'Dị ứng hạt cây';
      case 'shrimp':
        return 'Dị ứng tôm';
      case 'seafood':
        return 'Dị ứng hải sản';
      default:
        final cleaned = code.replaceFirst('custom_', '').trim();
        return 'Dị ứng $cleaned';
    }
  }

  static bool _isMissingIngredients(Food food) {
    final ing = food.ingredients.trim();
    return ing.isEmpty ||
        ing == _missingLabel ||
        ing == 'Chưa có thông tin thành phần';
  }

  static String _evaluateSingleAllergenText(Food food, String code) {
    if (_isMissingIngredients(food)) {
      return _missingLabel;
    }
    final matched = AllergyEvaluator.evaluate(
      userAllergens: [code],
      ingredientsText: food.ingredients,
    );
    if (matched.isNotEmpty) {
      if (code == 'milk' && food.ingredients.toLowerCase().contains('bột sữa 8%')) {
        return 'Có sữa 8%';
      }
      return 'Có chứa';
    }
    return 'Không chứa¹';
  }

  static _FoodEval _evaluateFood(
    Food food,
    List<String> allergens,
    double sugarLimit,
    double saltLimit,
  ) {
    final missingIng = _isMissingIngredients(food);
    final violations = missingIng
        ? const <String>[]
        : AllergyEvaluator.evaluate(
            userAllergens: allergens,
            ingredientsText: food.ingredients,
          );

    final sugarVal = _parseNum(food.sugar);
    final saltVal = _parseNum(food.salt);
    final sugarExceeded = sugarVal != null && sugarVal > sugarLimit;
    final saltExceeded = saltVal != null && saltVal > saltLimit;
    final isNova4 = food.nova.trim() == '4';

    final Result verdict;
    if (violations.isNotEmpty) {
      verdict = Result.bad;
    } else if (missingIng || food.result == Result.unknown) {
      verdict = Result.unknown;
    } else if (sugarExceeded || saltExceeded || isNova4) {
      verdict = Result.warn;
    } else {
      verdict = Result.good;
    }

    return _FoodEval(
      verdict: verdict,
      allergenViolationCount: violations.length,
      sugarExceeded: sugarExceeded,
      saltExceeded: saltExceeded,
      hasMissingIngredients: missingIng,
    );
  }

  static int _rankVerdict(Result r) {
    switch (r) {
      case Result.good:
        return 3;
      case Result.warn:
        return 2;
      case Result.unknown:
        return 1;
      case Result.bad:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    ProfileViewModel? profileVm;
    try {
      profileVm = Provider.of<ProfileViewModel?>(context);
    } catch (_) {
      profileVm = null;
    }

    final profile = profileVm?.profile;
    final allergens = (profile != null && profile.allergens.isNotEmpty)
        ? profile.allergens
        : (profile != null ? const <String>[] : const ['milk', 'peanut']);
    final targets = profile?.nutritionTargets ??
        const {'sugars': 10.0, 'sodium': 0.30};
    final sugarLimit = targets['sugars'] ?? 10.0;
    final saltLimit = targets['sodium'] ?? 0.30;

    final evalA = _evaluateFood(foodA, allergens, sugarLimit, saltLimit);
    final evalB = _evaluateFood(foodB, allergens, sugarLimit, saltLimit);

    final rankA = _rankVerdict(evalA.verdict);
    final rankB = _rankVerdict(evalB.verdict);

    Food? betterFood;
    Food? worseFood;
    if (rankA > rankB) {
      betterFood = foodA;
      worseFood = foodB;
    } else if (rankB > rankA) {
      betterFood = foodB;
      worseFood = foodA;
    } else if (evalA.allergenViolationCount != evalB.allergenViolationCount) {
      betterFood =
          evalA.allergenViolationCount < evalB.allergenViolationCount
              ? foodA
              : foodB;
      worseFood = betterFood == foodA ? foodB : foodA;
    }

    final String highlightTitle;
    final String highlightBody;
    if (betterFood != null && worseFood != null) {
      highlightTitle =
          '${betterFood.brand} phù hợp hơn theo hồ sơ của bạn';
      final worseEval = worseFood == foodA ? evalA : evalB;
      final List<String> diffNotes = [];
      if (worseEval.allergenViolationCount > 0) {
        diffNotes.add('chứa thành phần dị ứng');
      }
      if (worseFood.nova.trim() == '4') {
        diffNotes.add('thuộc NOVA 4');
      }
      if (worseEval.sugarExceeded || worseEval.saltExceeded) {
        diffNotes.add('vượt ngưỡng đường/muối');
      }
      final detailSuffix = diffNotes.isNotEmpty
          ? ' (${worseFood.brand} ${diffNotes.join(", ")}).'
          : '.';
      highlightBody =
          'Với hồ sơ hiện tại, ${betterFood.name} (${betterFood.brand}) là lựa chọn an toàn hơn$detailSuffix';
    } else {
      highlightTitle = 'Hai sản phẩm có mức độ phù hợp tương đương';
      highlightBody =
          'Cả ${foodA.brand} và ${foodB.brand} đều có kết luận ngang nhau theo tiêu chí đã lưu; hãy xem từng dòng chỉ số bên dưới để cân nhắc.';
    }

    final Food explanationFood = betterFood ?? foodB;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Đặt hai nhãn cạnh nhau',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: inkText,
              ),
            ),
            Text(
              'Đối chiếu ${foodA.brand} & ${foodB.brand}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: subText),
            ),
          ],
        ),
        backgroundColor: canvasBg,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Side-by-side Product Headers
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildHeaderCard(foodA)),
              const SizedBox(width: 12),
              Expanded(child: _buildHeaderCard(foodB)),
            ],
          ),
          const SizedBox(height: 16),

          // Decision Highlight Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2E7),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: primaryGreen, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        highlightTitle,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: inkText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        highlightBody,
                        style: const TextStyle(
                          fontSize: 12,
                          color: inkText,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Comparison Table Card
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: cardBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Table Header Row
                  Row(
                    children: [
                      const Expanded(
                        flex: 3,
                        child: Text(
                          'Theo hồ sơ',
                          style: TextStyle(
                            fontSize: 12,
                            color: subText,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          foodA.brand,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          foodB.brand,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),

                  // Row: Kết luận cá nhân
                  _buildTableRow(
                    'Kết luận cá nhân',
                    getResultText(evalA.verdict),
                    getResultText(evalB.verdict),
                    highlightBadA: evalA.verdict == Result.bad,
                    highlightGoodA: evalA.verdict == Result.good,
                    highlightBadB: evalB.verdict == Result.bad,
                    highlightGoodB: evalB.verdict == Result.good,
                  ),
                  const Divider(height: 16),

                  // Dynamic Allergen Rows from Profile
                  if (allergens.isEmpty) ...[
                    _buildTableRow(
                      'Dị ứng theo hồ sơ',
                      'Không chọn',
                      'Không chọn',
                    ),
                    const Divider(height: 16),
                  ] else
                    for (final code in allergens) ...[
                      Builder(
                        builder: (_) {
                          final textA = _evaluateSingleAllergenText(foodA, code);
                          final textB = _evaluateSingleAllergenText(foodB, code);
                          final badA = textA.startsWith('Có');
                          final badB = textB.startsWith('Có');
                          return _buildTableRow(
                            _allergenLabel(code),
                            textA,
                            textB,
                            highlightBadA: badA,
                            highlightBadB: badB,
                          );
                        },
                      ),
                      const Divider(height: 16),
                    ],

                  // Row: Đường /100g
                  _buildTableRow(
                    'Đường /100 g',
                    _displayOrMissing(foodA.sugar),
                    _displayOrMissing(foodB.sugar),
                    highlightBadA: evalA.sugarExceeded,
                    highlightBadB: evalB.sugarExceeded,
                  ),
                  const Divider(height: 16),

                  // Row: Muối /100g
                  _buildTableRow(
                    'Muối /100 g',
                    _displayOrMissing(foodA.salt),
                    _displayOrMissing(foodB.salt),
                    highlightBadA: evalA.saltExceeded,
                    highlightBadB: evalB.saltExceeded,
                  ),
                  const Divider(height: 16),

                  // Row: NOVA
                  _buildTableRow(
                    'NOVA',
                    _displayOrMissing(foodA.nova),
                    _displayOrMissing(foodB.nova),
                    highlightBadA: foodA.nova.trim() == '4',
                    highlightBadB: foodB.nova.trim() == '4',
                  ),
                  const Divider(height: 16),

                  // Row: Nutri-Score
                  _buildTableRow(
                    'Nutri-Score',
                    _displayOrMissing(foodA.nutriScore),
                    _displayOrMissing(foodB.nutriScore),
                  ),
                  const Divider(height: 16),

                  // Row: Eco-Score
                  _buildTableRow(
                    'Eco-Score',
                    _displayOrMissing(foodA.ecoScore),
                    _displayOrMissing(foodB.ecoScore),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.compare, size: 14, color: subText),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Nền nhấn: khác biệt liên quan đến hồ sơ của bạn.',
                  style: TextStyle(fontSize: 11, color: subText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Explanation Card
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: cardBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    betterFood != null
                        ? 'Vì sao ${explanationFood.brand} được đánh giá phù hợp hơn?'
                        : 'Thông tin thành phần chi tiết',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '¹ ${_displayOrMissing(explanationFood.allergenWarning)}\n\nThành phần: ${_displayOrMissing(explanationFood.ingredients)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: inkText,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Allergy Warning Notice
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0F6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Color(0xFF385570), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Không dùng điểm số để kết luận an toàn dị ứng.\nNutri-Score và Eco-Score là thông tin độc lập. Nếu thiếu một trường, bảng ghi “Chưa có dữ liệu”, không thay bằng 0.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF2C4359),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          OutlinedButton.icon(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => CompareSelectPage(
                    initialFoodA: foodA,
                    initialFoodB: foodB,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.compare_arrows),
            label: const Text('Đổi cặp sản phẩm'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: const BorderSide(color: cardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 16),

          const Text(
            'Nguồn tra cứu: Bộ nhớ đệm & Open Food Facts\nĐường và muối cùng tính trên 100 g.\nChỉ mang tính tham khảo theo hồ sơ cá nhân, không phải chẩn đoán hay lời khuyên sức khỏe chung. Luôn kiểm tra nhãn thực tế.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: subText, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(Food food) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: PackWidget(food: food, small: false),
            ),
            const SizedBox(height: 8),
            Text(
              food.brand,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: subText),
            ),
            Text(
              food.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            Text(
              food.weight,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: subText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableRow(
    String label,
    String valA,
    String valB, {
    bool highlightBadA = false,
    bool highlightGoodA = false,
    bool highlightBadB = false,
    bool highlightGoodB = false,
  }) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: subText),
          ),
        ),
        Expanded(
          flex: 3,
          child: _buildCell(
            valA,
            highlightBad: highlightBadA,
            highlightGood: highlightGoodA,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          flex: 3,
          child: _buildCell(
            valB,
            highlightBad: highlightBadB,
            highlightGood: highlightGoodB,
          ),
        ),
      ],
    );
  }

  Widget _buildCell(
    String value, {
    bool highlightBad = false,
    bool highlightGood = false,
  }) {
    final Color bgColor;
    final Color textColor;
    if (highlightBad) {
      bgColor = const Color(0xFFFCEAE6);
      textColor = const Color(0xFFB23A2B);
    } else if (highlightGood) {
      bgColor = const Color(0xFFE4F1E5);
      textColor = primaryGreen;
    } else {
      bgColor = Colors.transparent;
      textColor = inkText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }
}
