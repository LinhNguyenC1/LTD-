import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/viewmodels/auth_viewmodel.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../data/models/food.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/profile_labels.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/pack_widget.dart';
import 'search_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.onScan,
    required this.onOpenFood,
    required this.onEditProfile,
    required this.onCompare,
    this.onViewAllHistory,
  });

  final VoidCallback onScan;
  final void Function(Food) onOpenFood;
  final VoidCallback onEditProfile;
  final VoidCallback onCompare;
  final VoidCallback? onViewAllHistory;

  @override
  Widget build(BuildContext context) {
    final authVm = Provider.of<AuthViewModel?>(context);
    final profileVm = Provider.of<ProfileViewModel?>(context);
    final historyVm = Provider.of<HistoryViewModel?>(context);

    final displayName = authVm?.currentUser?.username ?? profileVm?.profile?.name ?? 'Linh';
    final historyItems = historyVm?.allItems ?? [];
    final Food? recentFood = historyItems.isNotEmpty
        ? historyItems.first.toFood()
        : null;
    final profile = profileVm?.profile;
    final allergens = profile?.allergens ?? [];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Top Brand Header
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ăn Lành',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: inkText,
                    ),
                  ),
                  Text(
                    'Hiểu nhãn. Chọn theo mình.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: subText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const Key('home_search_icon'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SearchPage()),
                );
              },
              icon: const Icon(Icons.search, color: primaryGreen),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Chào $displayName, cùng đọc nhãn nhé! 👋',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, color: subText),
        ),
        const SizedBox(height: 14),

        // Search Bar entry point
        InkWell(
          key: const Key('home_search_bar'),
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchPage()),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: const Row(
              children: [
                Icon(Icons.search, color: primaryGreen, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Tìm kiếm sản phẩm, mã vạch, nhãn...',
                    style: TextStyle(fontSize: 14, color: subText),
                  ),
                ),
                Icon(Icons.tune, color: subText, size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Banner 1: Single Scan
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F1E7),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Một lần quét.\nHiểu rõ hơn.',
                          style: TextStyle(
                            fontSize: 26,
                            height: 1.15,
                            fontWeight: FontWeight.w900,
                            color: inkText,
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Xem thực phẩm có phù hợp với hồ sơ ăn uống của bạn.',
                          style: TextStyle(fontSize: 13, color: inkText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Product Preview Badge Illustration
                  Container(
                    width: 78,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2EDDF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFC8DCBE)),
                    ),
                    child: const Column(
                      children: [
                        PackWidget(food: foodOriginal, small: true),
                        SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.fact_check_outlined,
                                  size: 10, color: primaryGreen),
                              SizedBox(width: 2),
                              Text('Có căn cứ',
                                  style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: primaryGreen)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                ],
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Quét mã vạch',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(
                  backgroundColor: primaryGreen,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Active Profile Card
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
                    const Icon(Icons.person_outline, color: primaryGreen),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Hồ sơ đang áp dụng',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: onEditProfile,
                      child: const Text('Chỉnh sửa',
                          style: TextStyle(
                              color: primaryGreen,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: allergens.isEmpty
                      ? [
                          const Chip(
                            label: Text('Chưa chọn dị ứng',
                                style: TextStyle(fontSize: 11)),
                            backgroundColor: Color(0xFFF2F4F2),
                            visualDensity: VisualDensity.compact,
                          )
                        ]
                      : allergens.map((a) {
                          return Chip(
                            label: Text(
                              ProfileLabels.allergenLabel(a),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            backgroundColor: const Color(0xFFF2F4F2),
                            visualDensity: VisualDensity.compact,
                          );
                        }).toList(),
                ),
                const SizedBox(height: 8),
                Text(
                  ProfileLabels.summarizeTargets(
                    profile?.nutritionTargets ?? const {},
                  ),
                  style: const TextStyle(color: subText, fontSize: 13),
                ),
                const SizedBox(height: 8),
                const Row(
                  children: [
                    Icon(Icons.phone_android, size: 14, color: subText),
                    SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Đã lưu trên thiết bị này',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: subText),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Compare Card Button
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: cardBorder),
          ),
          child: InkWell(
            onTap: onCompare,
            borderRadius: BorderRadius.circular(20),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.compare_arrows, color: primaryGreen),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Đặt hai nhãn cạnh nhau',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Chọn 2 sản phẩm đã quét để so sánh',
                          style: TextStyle(fontSize: 12, color: subText),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: subText),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Recent Evaluations Header
        Row(
          children: [
            const Expanded(
              child: Text(
                'Đánh giá gần đây',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onViewAllHistory,
              child:
                  const Text('Tất cả', style: TextStyle(color: primaryGreen)),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Recent Food Tile Card
        if (recentFood != null)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: cardBorder),
            ),
            child: InkWell(
              onTap: () => onOpenFood(recentFood),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    PackWidget(food: recentFood, small: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(recentFood.brand,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontSize: 11, color: subText)),
                          Text(
                            recentFood.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          StatusBadge(result: recentFood.result),
                          const SizedBox(height: 6),
                          Text(
                            '${recentFood.scanDate} · ${recentFood.summaryTags}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: subText),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, color: subText),
                  ],
                ),
              ),
            ),
          )
        else
          const Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
              side: BorderSide(color: cardBorder),
            ),
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(Icons.qr_code_scanner, size: 36, color: subText),
                  SizedBox(height: 10),
                  Text(
                    'Chưa có sản phẩm nào được quét',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: inkText),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Bấm "Quét mã vạch" bên trên để bắt đầu đánh giá thực phẩm đầu tiên của bạn!',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: subText),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),

        // Footer Disclaimer
        const Text(
          'Đánh giá theo hồ sơ cá nhân, chỉ mang tính tham khảo. Luôn kiểm tra nhãn thực tế trên bao bì.',
          style: TextStyle(fontSize: 11, color: subText, height: 1.4),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
