import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/rules/allergy_evaluator.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../data/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/profile_labels.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/pack_widget.dart';
import 'explanation_page.dart';
import '../compare/compare_select_page.dart';

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.food});
  final Food food;

  static int _rankResult(Result r) {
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

    HistoryViewModel? historyVm;
    try {
      historyVm = Provider.of<HistoryViewModel?>(context);
    } catch (_) {
      historyVm = null;
    }

    final profile = profileVm?.profile;
    final allergens = profile?.allergens ?? const <String>[];
    final targets = profile?.nutritionTargets ?? const <String, double>{};
    final hasIngredients = !ProfileLabels.isMissing(food.ingredients);
    final matchedAllergens = hasIngredients
        ? AllergyEvaluator.evaluate(
            userAllergens: allergens,
            ingredientsText: food.ingredients,
          )
        : const <String>[];
    final Result effectiveResult =
        matchedAllergens.isNotEmpty ? Result.bad : food.result;
    final bool isUnknown = effectiveResult == Result.unknown;
    final bool isBad = effectiveResult == Result.bad;
    final String effectiveReason = matchedAllergens.isNotEmpty
        ? 'Chứa thành phần dị ứng: ${matchedAllergens.join(', ')}'
        : food.reason;
    final String effectiveAllergenWarning = matchedAllergens.isNotEmpty
        ? 'Phát hiện chất gây dị ứng: ${matchedAllergens.join(', ')}'
        : food.allergenWarning;
    final Food effectiveFood = (effectiveResult == food.result &&
            effectiveReason == food.reason &&
            effectiveAllergenWarning == food.allergenWarning)
        ? food
        : Food(
            id: food.id,
            brand: food.brand,
            name: food.name,
            weight: food.weight,
            barcode: food.barcode,
            tone: effectiveResult == Result.bad ? 'gold' : food.tone,
            result: effectiveResult,
            sugar: food.sugar,
            salt: food.salt,
            nova: food.nova,
            nutriScore: food.nutriScore,
            ecoScore: food.ecoScore,
            reason: effectiveReason,
            ingredients: food.ingredients,
            allergenWarning: effectiveAllergenWarning,
            scanDate: food.scanDate,
            summaryTags: food.summaryTags,
            imageUrl: food.imageUrl,
          );

    final sugarVal = ProfileLabels.parseMetricNumber(food.sugar);
    final saltVal = ProfileLabels.parseMetricNumber(food.salt);
    final double? sugarMax = targets['sugars'];
    final double? sugarMin = targets['sugars_min'];
    final double? saltMax = targets['sodium'];
    final double? saltMin = targets['sodium_min'];

    final List<String> pros = [];
    final List<String> risks = [];
    int score = 100;

    if (matchedAllergens.isNotEmpty) {
      score -= 55;
      risks.add(
        'Trùng dị ứng: ${matchedAllergens.map(ProfileLabels.allergenLabel).join(', ')}',
      );
    } else if (isBad) {
      score -= 45;
      risks.add(food.reason);
    } else if (hasIngredients) {
      pros.add('Không phát hiện chất dị ứng theo hồ sơ');
    }

    if (sugarVal != null) {
      if (sugarMin != null) {
        if (sugarVal < sugarMin) {
          score -= 15;
          risks.add(
            'Đường ${food.sugar} chưa đạt mức ≥ ${ProfileLabels.formatNumber(sugarMin)} g',
          );
        } else {
          pros.add(
            'Đường ${food.sugar}/100 g đạt mục tiêu ≥ ${ProfileLabels.formatNumber(sugarMin)} g',
          );
        }
      } else if (sugarMax != null && sugarVal > sugarMax) {
        score -= 15;
        risks.add(
          'Đường ${food.sugar} vượt ngưỡng ≤ ${ProfileLabels.formatNumber(sugarMax)} g',
        );
      } else {
        pros.add('Đường ${food.sugar}/100 g trong ngưỡng');
      }
    }

    if (saltVal != null) {
      if (saltMin != null) {
        if (saltVal < saltMin) {
          score -= 15;
          risks.add(
            'Muối ${food.salt} chưa đạt mức ≥ ${ProfileLabels.formatNumber(saltMin)} g',
          );
        } else {
          pros.add(
            'Muối ${food.salt}/100 g đạt mục tiêu ≥ ${ProfileLabels.formatNumber(saltMin)} g',
          );
        }
      } else if (saltMax != null && saltVal > saltMax) {
        score -= 15;
        risks.add(
          'Muối ${food.salt} vượt ngưỡng ≤ ${ProfileLabels.formatNumber(saltMax)} g',
        );
      } else {
        pros.add('Muối ${food.salt}/100 g hợp lý');
      }
    }

    final novaClean = food.nova.trim();
    if (novaClean == '4') {
      score -= 15;
      risks.add('Thực phẩm siêu chế biến (NOVA 4)');
    } else if (novaClean == '1' || novaClean == '2' || novaClean == '3') {
      pros.add('Mức chế biến NOVA $novaClean');
    }

    final nutriClean = food.nutriScore.trim().toUpperCase();
    if (nutriClean == 'A' || nutriClean == 'B') {
      pros.add('Nutri-Score $nutriClean');
    } else if (nutriClean == 'D' || nutriClean == 'E') {
      score -= 10;
      risks.add('Nutri-Score $nutriClean');
    }

    if (isUnknown) {
      risks.add('Thiếu dữ liệu nhãn để kết luận đầy đủ');
    }

    final int clampedScore = score.clamp(0, 100);
    final String prosText = pros.isNotEmpty
        ? pros.map((p) => '• $p').join('\n')
        : '• Chưa ghi nhận điểm nổi bật từ dữ liệu hiện có';
    final String risksText = risks.isNotEmpty
        ? risks.map((r) => '• $r').join('\n')
        : '• Chưa ghi nhận rủi ro theo hồ sơ hiện tại';

    final String headlineText;
    if (isBad) {
      headlineText = matchedAllergens.isNotEmpty
          ? 'Phát hiện ${matchedAllergens.map(ProfileLabels.allergenLabel).join(', ')}'
          : 'Không phù hợp với hồ sơ của bạn';
    } else if (isUnknown) {
      headlineText = 'Chưa thể kết luận phù hợp';
    } else if (effectiveResult == Result.warn) {
      headlineText = 'Cần cân nhắc theo mục tiêu của bạn';
    } else {
      headlineText = 'Phù hợp với hồ sơ của bạn';
    }

    final historyFoods = (historyVm?.allItems ?? [])
        .map((item) => item.toFood())
        .where((item) => item.id != food.id)
        .toList();

    final betterCandidates = effectiveResult == Result.good
        ? <Food>[]
        : (historyFoods
            .where((item) => _rankResult(item.result) > _rankResult(effectiveResult))
            .toList()
          ..sort((a, b) =>
              _rankResult(b.result).compareTo(_rankResult(a.result))));
    final Food? betterAlternative =
        betterCandidates.isNotEmpty ? betterCandidates.first : null;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Chi tiết sản phẩm',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18, color: inkText)),
            Text('Đánh giá theo hồ sơ đang lưu',
                style: TextStyle(fontSize: 12, color: subText)),
          ],
        ),
        backgroundColor: canvasBg,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Product Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: getResultBg(effectiveResult),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                PackWidget(food: food, small: false),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${food.brand} · ${food.weight}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: subText, fontSize: 12)),
                      const SizedBox(height: 6),
                      Text(
                        food.name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            height: 1.2),
                      ),
                      const SizedBox(height: 10),
                      Text('Mã vạch ${food.barcode}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: subText, fontSize: 11)),
                    ],
                  ),
                )
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Main Evaluation Result Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: getResultBg(effectiveResult),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge(result: effectiveResult, fontSize: 13),
                const SizedBox(height: 12),
                Text(
                  headlineText,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  effectiveReason,
                  style: const TextStyle(
                      fontSize: 13, color: inkText, height: 1.4),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExplanationPage(food: effectiveFood),
                      ),
                    );
                  },
                  icon: const Icon(Icons.lightbulb_outline),
                  label: const Text('Xem giải thích theo tiêu chí'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: cardBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Dynamic Profile Analysis & Pros/Cons Card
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.psychology_outlined,
                          color: primaryGreen, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Phân tích theo hồ sơ',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: inkText),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isBad
                                ? const Color(0xFFFCEAE6)
                                : isUnknown
                                    ? const Color(0xFFF0F4F1)
                                    : const Color(0xFFE4F1E5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            isUnknown
                                ? 'Chưa đủ dữ liệu'
                                : 'Điểm: $clampedScore/100',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isBad
                                  ? const Color(0xFFB23A2B)
                                  : isUnknown
                                      ? subText
                                      : primaryGreen,
                            ),
                          ),
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE4F1E5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.add_circle_outline,
                                      size: 14, color: primaryGreen),
                                  SizedBox(width: 4),
                                  Expanded(
                                    child: Text('Điểm cộng',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: primaryGreen)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                prosText,
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: inkText,
                                    height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFCEAE6),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.remove_circle_outline,
                                      size: 14, color: Color(0xFFB23A2B)),
                                  SizedBox(width: 4),
                                  Expanded(
                                    child: Text('Rủi ro phát hiện',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFFB23A2B))),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                risksText,
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: inkText,
                                    height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Section 1: Thành phần
          _buildInfoCard(
            title: 'Thành phần',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(food.ingredients,
                    style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 12),
                if (effectiveAllergenWarning != 'Chưa có dữ liệu')
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isBad
                          ? const Color(0xFFFCEAE6)
                          : const Color(0xFFE4F1E5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isBad
                              ? Icons.warning_amber_rounded
                              : Icons.check_circle_outline,
                          color: isBad ? const Color(0xFFB23A2B) : primaryGreen,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isBad
                                    ? 'Dị ứng được ghi nhận'
                                    : 'Kiểm tra dị ứng',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isBad
                                      ? const Color(0xFFB23A2B)
                                      : primaryGreen,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                effectiveAllergenWarning,
                                style: const TextStyle(
                                    fontSize: 11, color: inkText),
                              ),
                            ],
                          ),
                        )
                      ],
                    ),
                  )
              ],
            ),
          ),

          // Section 2: Dinh dưỡng
          _buildInfoCard(
            title: 'Dinh dưỡng',
            trailing: 'Trên 100 g',
            child: Column(
              children: [
                _buildDataRow('Đường', food.sugar),
                _buildDataRow('Muối', food.salt),
                const SizedBox(height: 8),
                Text(
                  'Ngưỡng cá nhân đang áp dụng: ${ProfileLabels.summarizeTargets(targets)}. Đây không phải ngưỡng y khoa.',
                  style: const TextStyle(fontSize: 11, color: subText),
                ),
              ],
            ),
          ),

          // Section 3: Thông tin bổ sung
          _buildInfoCard(
            title: 'Thông tin bổ sung',
            child: Column(
              children: [
                _buildDataRow('NOVA', food.nova),
                _buildDataRow('Nutri-Score', food.nutriScore),
                _buildDataRow('Eco-Score', food.ecoScore),
                const SizedBox(height: 8),
                const Text(
                  'Nutri-Score và Eco-Score không cho biết sản phẩm có an toàn với dị ứng của bạn hay không.',
                  style: TextStyle(fontSize: 11, color: subText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // GỢI Ý SẢN PHẨM PHÙ HỢP HƠN (từ dữ liệu thật trong lịch sử/CSDL)
          if (betterAlternative != null)
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: primaryGreen, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.auto_awesome, color: primaryGreen, size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Gợi ý sản phẩm phù hợp hơn',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: primaryGreen),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Dựa trên hồ sơ ăn uống và các sản phẩm đã quét của bạn:',
                      style: TextStyle(fontSize: 12, color: subText),
                    ),
                    const SizedBox(height: 12),

                    InkWell(
                      onTap: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                DetailPage(food: betterAlternative),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE8F2E7),
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                        ),
                        child: Row(
                          children: [
                            PackWidget(food: betterAlternative, small: true),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(betterAlternative.brand,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 11, color: subText)),
                                  Text(
                                    betterAlternative.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  StatusBadge(result: betterAlternative.result),
                                  const SizedBox(height: 4),
                                  Text(
                                    betterAlternative.summaryTags,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: primaryGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.arrow_forward,
                                color: primaryGreen),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (betterAlternative != null) const SizedBox(height: 20),

          // Referenced Products Section
          const Text(
            'Sản phẩm tham khảo',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (ctx) {
              final referencedFoods = historyFoods.take(3).toList();

              if (referencedFoods.isEmpty) {
                return Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: cardBorder),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        'Chưa có sản phẩm tham khảo khác trong CSDL.',
                        style: TextStyle(fontSize: 12, color: subText),
                      ),
                    ),
                  ),
                );
              }

              return Column(
                children: referencedFoods.map((item) {
                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: cardBorder),
                    ),
                    child: InkWell(
                      onTap: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DetailPage(food: item),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            PackWidget(food: item, small: true),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.brand,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 11, color: subText)),
                                  Text(item.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(result: item.result, fontSize: 10),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CompareSelectPage(initialFoodA: food),
                ),
              );
            },
            icon: const Icon(Icons.compare_arrows),
            label: const Text('Chọn 2 sản phẩm để so sánh'),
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
            'Nguồn tra cứu: Open Food Facts & bộ nhớ đệm thiết bị\nChỉ mang tính tham khảo theo hồ sơ cá nhân, không phải chẩn đoán hay lời khuyên y khoa.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: subText, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required String title,
    String? trailing,
    required Widget child,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(trailing,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: subText)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildDataRow(String label, String value) {
    final displayValue = value.trim().isEmpty ? 'Chưa có dữ liệu' : value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 2,
            child: Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: subText)),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 3,
            child: Text(displayValue,
                textAlign: TextAlign.right,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
