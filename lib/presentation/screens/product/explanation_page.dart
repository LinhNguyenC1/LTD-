import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/rules/allergy_evaluator.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../core/services/ai_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/profile_labels.dart';
import '../../../data/models/food.dart';
import '../../../data/models/user_profile.dart';
import '../../widgets/status_badge.dart';

class ExplanationPage extends StatelessWidget {
  const ExplanationPage({super.key, required this.food});
  final Food food;

  void _openAiChatModal(
    BuildContext context,
    String initialQuestion,
    UserProfile? profile,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AiChatModal(
        food: food,
        initialQuestion: initialQuestion,
        profile: profile,
      ),
    );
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
    final allergens = profile?.allergens ?? const <String>[];
    final targets = profile?.nutritionTargets ?? const <String, double>{};
    final hasIngredients = !ProfileLabels.isMissing(food.ingredients);

    final List<Widget> criterionCards = [];

    // 1. Allergen Criteria from Profile
    for (final code in allergens) {
      final label = ProfileLabels.allergenLabel(code);
      if (!hasIngredients) {
        criterionCards.add(
          _buildCriterionCard(
            title: label,
            icon: Icons.help_outline,
            iconColor: const Color(0xFF8C600F),
            description:
                'Chưa có dữ liệu thành phần nên chưa thể xác nhận sản phẩm có chứa thành phần thuộc $label hay không.',
            badgeText: 'Thiếu dữ liệu thành phần ➔ Chưa thể kết luận',
            badgeBg: const Color(0xFFFDF5E2),
            badgeTextColor: const Color(0xFF8C600F),
          ),
        );
      } else {
        final violated = AllergyEvaluator.evaluate(
          userAllergens: [code],
          ingredientsText: food.ingredients,
        ).isNotEmpty;
        criterionCards.add(
          _buildCriterionCard(
            title: label,
            icon: violated ? Icons.cancel_outlined : Icons.check_circle_outline,
            iconColor: violated ? const Color(0xFFB23A2B) : primaryGreen,
            description: violated
                ? 'Phát hiện thành phần liên quan đến $label trong bảng thành phần: ${food.ingredients}'
                : 'Không ghi nhận thành phần thuộc $label trong dữ liệu thành phần hiện có.',
            badgeText: violated
                ? 'Có bằng chứng vi phạm ➔ Không phù hợp'
                : 'Không vi phạm tiêu chí này',
            badgeBg:
                violated ? const Color(0xFFFCEAE6) : const Color(0xFFE4F1E5),
            badgeTextColor: violated ? const Color(0xFFB23A2B) : primaryGreen,
          ),
        );
      }
    }

    // 2. Sugar Criterion
    final sugarVal = ProfileLabels.parseMetricNumber(food.sugar);
    final sugarMin = targets['sugars_min'];
    final sugarMax = targets['sugars'];
    final bool isSugarMin = sugarMin != null;
    final double? sugarLimit = sugarMin ?? sugarMax;
    if (sugarLimit != null || sugarVal != null) {
      if (sugarVal == null) {
        final op = isSugarMin ? '≥' : '≤';
        criterionCards.add(
          _buildCriterionCard(
            title: isSugarMin ? 'Tăng cường đường' : 'Hạn chế đường',
            icon: Icons.help_outline,
            iconColor: const Color(0xFF8C600F),
            description:
                'Chưa có số liệu đường/100 g để đối chiếu với mức cá nhân ($op ${ProfileLabels.formatNumber(sugarLimit!)} g/100 g).',
            badgeText: 'Chưa có dữ liệu đường',
            badgeBg: const Color(0xFFFDF5E2),
            badgeTextColor: const Color(0xFF8C600F),
          ),
        );
      } else if (sugarLimit != null &&
          ((isSugarMin && sugarVal < sugarLimit) ||
              (!isSugarMin && sugarVal > sugarLimit))) {
        final diff = double.parse((sugarVal - sugarLimit).abs().toStringAsFixed(2));
        criterionCards.add(
          _buildCriterionCard(
            title: isSugarMin ? 'Tăng cường đường' : 'Hạn chế đường',
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFF8C600F),
            description: isSugarMin
                ? 'Đường ${food.sugar}/100 g. Mức cá nhân đã lưu: tối thiểu ${ProfileLabels.formatNumber(sugarLimit)} g/100 g, thiếu -${ProfileLabels.formatNumber(diff)} g.'
                : 'Đường ${food.sugar}/100 g. Mức cá nhân đã lưu: tối đa ${ProfileLabels.formatNumber(sugarLimit)} g/100 g, chênh +${ProfileLabels.formatNumber(diff)} g.',
            badgeText: isSugarMin
                ? 'Chưa đạt mục tiêu ➔ Cần cân nhắc'
                : 'Vượt mức cá nhân ➔ Cần cân nhắc',
            badgeBg: const Color(0xFFFDF5E2),
            badgeTextColor: const Color(0xFF8C600F),
          ),
        );
      } else if (sugarLimit != null) {
        final op = isSugarMin ? '≥' : '≤';
        criterionCards.add(
          _buildCriterionCard(
            title: isSugarMin ? 'Tăng cường đường' : 'Hạn chế đường',
            icon: Icons.check_circle_outline,
            iconColor: primaryGreen,
            description:
                'Đường ${food.sugar}/100 g, đạt mức cá nhân đã lưu ($op ${ProfileLabels.formatNumber(sugarLimit)} g/100 g).',
            badgeText: 'Đạt mức cá nhân',
            badgeBg: const Color(0xFFE4F1E5),
            badgeTextColor: primaryGreen,
          ),
        );
      } else {
        criterionCards.add(
          _buildCriterionCard(
            title: 'Đường /100 g',
            icon: Icons.info_outline,
            iconColor: primaryGreen,
            description:
                'Hàm lượng đường ghi nhận: ${food.sugar}/100 g (chưa đặt ngưỡng giới hạn riêng trong hồ sơ).',
            badgeText: 'Thông tin tham khảo',
            badgeBg: const Color(0xFFE4F1E5),
            badgeTextColor: primaryGreen,
          ),
        );
      }
    }

    // 3. Salt / Sodium Criterion
    final saltVal = ProfileLabels.parseMetricNumber(food.salt);
    final saltMin = targets['sodium_min'];
    final saltMax = targets['sodium'];
    final bool isSaltMin = saltMin != null;
    final double? saltLimit = saltMin ?? saltMax;
    if (saltLimit != null || saltVal != null) {
      if (saltVal == null) {
        final op = isSaltMin ? '≥' : '≤';
        criterionCards.add(
          _buildCriterionCard(
            title: isSaltMin ? 'Bổ sung muối' : 'Hạn chế muối',
            icon: Icons.help_outline,
            iconColor: const Color(0xFF8C600F),
            description:
                'Chưa có số liệu muối/natri để đối chiếu với mức cá nhân ($op ${ProfileLabels.formatNumber(saltLimit!)} g/100 g).',
            badgeText: 'Chưa có dữ liệu muối',
            badgeBg: const Color(0xFFFDF5E2),
            badgeTextColor: const Color(0xFF8C600F),
          ),
        );
      } else if (saltLimit != null &&
          ((isSaltMin && saltVal < saltLimit) ||
              (!isSaltMin && saltVal > saltLimit))) {
        final diff = double.parse((saltVal - saltLimit).abs().toStringAsFixed(2));
        criterionCards.add(
          _buildCriterionCard(
            title: isSaltMin ? 'Bổ sung muối' : 'Hạn chế muối',
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFF8C600F),
            description: isSaltMin
                ? 'Muối ${food.salt}/100 g. Mức cá nhân đã lưu: tối thiểu ${ProfileLabels.formatNumber(saltLimit)} g/100 g, thiếu -${ProfileLabels.formatNumber(diff)} g.'
                : 'Muối ${food.salt}/100 g. Mức cá nhân đã lưu: tối đa ${ProfileLabels.formatNumber(saltLimit)} g/100 g, chênh +${ProfileLabels.formatNumber(diff)} g.',
            badgeText: isSaltMin
                ? 'Chưa đạt mục tiêu ➔ Cần cân nhắc'
                : 'Vượt mức cá nhân ➔ Cần cân nhắc',
            badgeBg: const Color(0xFFFDF5E2),
            badgeTextColor: const Color(0xFF8C600F),
          ),
        );
      } else if (saltLimit != null) {
        final op = isSaltMin ? '≥' : '≤';
        criterionCards.add(
          _buildCriterionCard(
            title: isSaltMin ? 'Bổ sung muối' : 'Hạn chế muối',
            icon: Icons.check_circle_outline,
            iconColor: primaryGreen,
            description:
                'Muối ${food.salt}/100 g, đạt mức cá nhân đã lưu ($op ${ProfileLabels.formatNumber(saltLimit)} g/100 g).',
            badgeText: 'Đạt mức cá nhân',
            badgeBg: const Color(0xFFE4F1E5),
            badgeTextColor: primaryGreen,
          ),
        );
      } else {
        criterionCards.add(
          _buildCriterionCard(
            title: 'Muối /100 g',
            icon: Icons.info_outline,
            iconColor: primaryGreen,
            description:
                'Hàm lượng muối ghi nhận: ${food.salt}/100 g (chưa đặt ngưỡng giới hạn riêng trong hồ sơ).',
            badgeText: 'Thông tin tham khảo',
            badgeBg: const Color(0xFFE4F1E5),
            badgeTextColor: primaryGreen,
          ),
        );
      }
    }

    // 4. Other active nutrition targets from Profile
    for (final entry in targets.entries) {
      if (entry.key == 'sugars' ||
          entry.key == 'sugars_min' ||
          entry.key == 'sodium' ||
          entry.key == 'sodium_min' ||
          entry.value <= 0) {
        continue;
      }
      final op = ProfileLabels.isMinTarget(entry.key) ? '≥' : '≤';
      final unit = ProfileLabels.nutritionUnit(entry.key);
      criterionCards.add(
        _buildCriterionCard(
          title: ProfileLabels.nutritionLabel(entry.key),
          icon: Icons.tune,
          iconColor: primaryGreen,
          description:
              'Mục tiêu cá nhân đã lưu: $op ${ProfileLabels.formatNumber(entry.value)} $unit / 100 g.',
          badgeText: 'Tiêu chí theo hồ sơ',
          badgeBg: const Color(0xFFE4F1E5),
          badgeTextColor: primaryGreen,
        ),
      );
    }

    // 5. NOVA Criterion
    final novaClean = food.nova.trim();
    final bool hasNova = !ProfileLabels.isMissing(novaClean);
    criterionCards.add(
      _buildCriterionCard(
        title: 'Mức độ chế biến (NOVA)',
        icon: !hasNova
            ? Icons.help_outline
            : (novaClean == '4'
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline),
        iconColor: !hasNova
            ? const Color(0xFF8C600F)
            : (novaClean == '4' ? const Color(0xFFB23A2B) : primaryGreen),
        description: !hasNova
            ? 'Chưa có dữ liệu phân loại NOVA cho sản phẩm này.'
            : (novaClean == '4'
                ? 'Sản phẩm xếp nhóm NOVA 4 — nhóm thực phẩm siêu chế biến cần hạn chế.'
                : 'Sản phẩm thuộc nhóm NOVA $novaClean.'),
        badgeText: !hasNova
            ? 'Chưa có dữ liệu NOVA'
            : (novaClean == '4' ? 'Nhóm siêu chế biến (NOVA 4)' : 'Phù hợp tiêu chí NOVA'),
        badgeBg: !hasNova
            ? const Color(0xFFFDF5E2)
            : (novaClean == '4'
                ? const Color(0xFFFCEAE6)
                : const Color(0xFFE4F1E5)),
        badgeTextColor: !hasNova
            ? const Color(0xFF8C600F)
            : (novaClean == '4' ? const Color(0xFFB23A2B) : primaryGreen),
      ),
    );

    final List<String> missingFields = [];
    if (!hasIngredients) missingFields.add('Thành phần');
    if (ProfileLabels.isMissing(food.sugar)) missingFields.add('Đường');
    if (ProfileLabels.isMissing(food.salt)) missingFields.add('Muối');
    if (!hasNova) missingFields.add('NOVA');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Vì sao có kết quả này?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18, color: inkText)),
            Text('${food.name} · ${food.brand}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: subText)),
          ],
        ),
        backgroundColor: canvasBg,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          StatusBadge(result: food.result, fontSize: 14),
          const SizedBox(height: 14),

          Text(
            food.reason,
            style: const TextStyle(fontSize: 14, color: inkText, height: 1.4),
          ),
          const SizedBox(height: 16),

          ...criterionCards,

          const SizedBox(height: 10),

          // Interactive AI Assistant Box
          Card(
            elevation: 0,
            color: const Color(0xFFE8F2E7),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: primaryGreen, width: 1.2),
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
                          'Hỏi AI Chat thêm về sản phẩm',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: primaryGreen),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Gõ câu hỏi tự do hoặc chọn câu hỏi gợi ý bên dưới:',
                    style: TextStyle(fontSize: 12, color: inkText),
                  ),
                  const SizedBox(height: 10),

                  // Quick Suggestion Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _buildAiPromptChip(
                          context, 'Sản phẩm này có hợp tập gym?', profile),
                      _buildAiPromptChip(
                          context, 'Thành phần nào cần lưu ý theo hồ sơ?', profile),
                      _buildAiPromptChip(
                          context, 'Trẻ em ăn được không?', profile),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Interactive Custom Question Bar
                  InkWell(
                    onTap: () => _openAiChatModal(context, '', profile),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: cardBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.chat_bubble_outline,
                              size: 16, color: subText),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Nhập câu hỏi bất kỳ cho Trợ lý AI...',
                              style: TextStyle(fontSize: 12, color: subText),
                            ),
                          ),
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: primaryGreen,
                            child: Icon(Icons.arrow_upward,
                                size: 14, color: Colors.white),
                          )
                        ],
                      ),
                    ),
                  )
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Dynamic Required Data Notice Container
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0F6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    color: Color(0xFF385570), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    missingFields.isEmpty
                        ? 'Dữ liệu cần thiết đã có\nCó đủ thông tin thành phần, đường, muối và NOVA cho lần đánh giá này.'
                        : 'Còn thiếu dữ liệu: ${missingFields.join(', ')}\nCác mục thiếu được ghi nhận là "Chưa có dữ liệu", không suy đoán hoặc thay thế bằng 0.',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF2C4359), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'Các mức đường và muối là lựa chọn cá nhân trong hồ sơ của bạn, không phải ngưỡng y khoa. Nutri-Score (${food.nutriScore}) và Eco-Score (${food.ecoScore}) không thay thế việc kiểm tra dị ứng.\n\nChỉ mang tính tham khảo theo hồ sơ cá nhân, không phải chẩn đoán hay lời khuyên sức khỏe chung. Luôn kiểm tra nhãn thực tế.',
            style: const TextStyle(fontSize: 11, color: subText, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildAiPromptChip(
    BuildContext context,
    String promptText,
    UserProfile? profile,
  ) {
    return ActionChip(
      avatar:
          const Icon(Icons.chat_bubble_outline, size: 14, color: primaryGreen),
      label: Text(promptText,
          style: const TextStyle(fontSize: 11, color: inkText)),
      backgroundColor: Colors.white,
      side: const BorderSide(color: cardBorder),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onPressed: () => _openAiChatModal(context, promptText, profile),
    );
  }

  Widget _buildCriterionCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required String description,
    required String badgeText,
    required Color badgeBg,
    required Color badgeTextColor,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 14),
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
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description,
                style: const TextStyle(
                    fontSize: 13, color: inkText, height: 1.35)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  color: badgeTextColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiChatModal extends StatefulWidget {
  const _AiChatModal({
    required this.food,
    required this.initialQuestion,
    this.profile,
  });
  final Food food;
  final String initialQuestion;
  final UserProfile? profile;

  @override
  State<_AiChatModal> createState() => _AiChatModalState();
}

class _AiChatModalState extends State<_AiChatModal> {
  final TextEditingController _textController = TextEditingController();
  late List<Map<String, String>> _messages;
  bool _isWaiting = false;
  String _providerLabel = 'Trợ lý Ăn Lành';

  @override
  void initState() {
    super.initState();
    final firstQ = widget.initialQuestion.isNotEmpty
        ? widget.initialQuestion
        : 'Sản phẩm này có phù hợp với hồ sơ của tôi không?';
    _messages = [
      {'sender': 'user', 'text': firstQ},
    ];
    _fetchAiReply(firstQ);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _fetchAiReply(String question) async {
    setState(() => _isWaiting = true);
    final reply = await AiService.askAboutProduct(
      food: widget.food,
      question: question,
      profile: widget.profile,
      aiConsent: AiService.cloudAiConsent,
    );
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _providerLabel = reply.providerName;
      _messages.add({'sender': 'ai', 'text': reply.text});
    });
  }

  Future<void> _openAiSettingsDialog() async {
    final controller = TextEditingController(text: AiService.activeApiKey);
    bool consent = AiService.cloudAiConsent;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: primaryGreen, size: 22),
                  SizedBox(width: 8),
                  Text('Cấu hình Trợ lý AI', style: TextStyle(fontSize: 16)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Nhập Google Gemini API Key để trả lời nâng cao. Nếu để trống hoặc tắt đồng ý, trợ lý sẽ chạy hoàn toàn offline trên máy.',
                    style: TextStyle(fontSize: 12, color: subText),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'Gemini API Key',
                      hintText: 'AIzaSy...',
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: primaryGreen,
                    value: consent,
                    title: const Text(
                      'Cho phép gửi câu hỏi và nhãn sản phẩm tới Gemini AI',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (val) {
                      setDialogState(() {
                        consent = val ?? false;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Đóng'),
                ),
                ElevatedButton(
                  style:
                      ElevatedButton.styleFrom(backgroundColor: primaryGreen),
                  onPressed: () async {
                    await AiService.saveUserApiKey(controller.text.trim());
                    await AiService.saveCloudAiConsent(consent);
                    if (dialogCtx.mounted) {
                      Navigator.pop(dialogCtx, true);
                    }
                  },
                  child: const Text('Lưu',
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (saved == true && mounted) {
      setState(() {
        _providerLabel =
            (AiService.cloudAiConsent && AiService.activeApiKey.isNotEmpty)
                ? 'Google Gemini 2.5 Flash'
                : 'Trợ lý Ăn Lành (Offline)';
      });
    }
  }

  void _sendMessage() {
    if (_isWaiting) return;
    final query = _textController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _messages.add({'sender': 'user', 'text': query});
      _textController.clear();
    });
    _fetchAiReply(query);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Handle Bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Header
            Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0xFFE8F2E7),
                  child:
                      Icon(Icons.auto_awesome, color: primaryGreen, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Trợ lý AI Ăn Lành',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: inkText)),
                      Text('$_providerLabel · ${widget.food.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: subText)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _openAiSettingsDialog,
                  tooltip: 'Cấu hình Gemini AI Key',
                  icon: Icon(
                    AiService.activeApiKey.isNotEmpty &&
                            AiService.cloudAiConsent
                        ? Icons.auto_awesome
                        : Icons.key_outlined,
                    color: AiService.activeApiKey.isNotEmpty &&
                            AiService.cloudAiConsent
                        ? primaryGreen
                        : subText,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: subText),
                )
              ],
            ),
            const Divider(height: 20),

            // Messages List
            Expanded(
              child: ListView.builder(
                itemCount: _messages.length + (_isWaiting ? 1 : 0),
                itemBuilder: (ctx, idx) {
                  if (_isWaiting && idx == _messages.length) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(14),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE8F2E7),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(16),
                            bottomLeft: Radius.circular(4),
                            bottomRight: Radius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Đang phân tích dữ liệu sản phẩm...',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: subText,
                          ),
                        ),
                      ),
                    );
                  }
                  final msg = _messages[idx];
                  final isUser = msg['sender'] == 'user';
                  return Align(
                    alignment:
                        isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      padding: const EdgeInsets.all(14),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78,
                      ),
                      decoration: BoxDecoration(
                        color: isUser ? primaryGreen : const Color(0xFFE8F2E7),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(16),
                          topRight: const Radius.circular(16),
                          bottomLeft: Radius.circular(isUser ? 16 : 4),
                          bottomRight: Radius.circular(isUser ? 4 : 16),
                        ),
                      ),
                      child: Text(
                        msg['text'] ?? '',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: isUser ? Colors.white : inkText,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Input Bar
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Nhập câu hỏi bất kỳ cho AI...',
                        hintStyle:
                            const TextStyle(fontSize: 12, color: subText),
                        filled: true,
                        fillColor: const Color(0xFFF4F6F3),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(color: cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(color: primaryGreen),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: primaryGreen,
                    child: IconButton(
                      onPressed: _sendMessage,
                      icon: const Icon(Icons.send_rounded,
                          color: Colors.white, size: 18),
                    ),
                  )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
