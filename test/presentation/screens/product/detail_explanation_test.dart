import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/business_logic/viewmodels/profile_viewmodel.dart';
import 'package:an_lanh/core/services/ai_service.dart';
import 'package:an_lanh/data/local/daos/history_dao.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import 'package:an_lanh/data/models/user_profile.dart';
import 'package:an_lanh/data/repositories/profile_repository.dart';
import 'package:an_lanh/presentation/screens/product/detail_page.dart';
import 'package:an_lanh/presentation/screens/product/explanation_page.dart';

class MockProfileRepo extends Mock implements ProfileRepository {}

class FakeHistoryDao extends HistoryDao {
  final List<ScanHistoryItem> items;
  FakeHistoryDao(this.items);

  @override
  Future<List<ScanHistoryItem>> getAllHistory() async =>
      List<ScanHistoryItem>.from(items);
}

void main() {
  const cocaFood = Food(
    id: '5449000000996',
    brand: 'Coca-Cola',
    name: 'Nước giải khát Coca-Cola',
    weight: '330 ml',
    barcode: '5449000000996',
    tone: 'brown',
    result: Result.warn,
    sugar: '10.6 g',
    salt: '0 g',
    nova: '4',
    nutriScore: 'E',
    ecoScore: 'C',
    reason: 'Đường vượt ngưỡng cá nhân (10.6 g > 5 g)',
    ingredients: 'Nước bão hòa CO2, đường mía, màu thực phẩm E150d, caffeine',
    allergenWarning: 'Chưa phát hiện chất dị ứng theo hồ sơ',
    scanDate: 'Hôm nay',
    summaryTags: 'Nutri-Score E',
  );

  late MockProfileRepo mockProfileRepo;
  late ProfileViewModel profileVm;

  setUp(() async {
    AiService.userApiKey = '';
    mockProfileRepo = MockProfileRepo();
    when(() => mockProfileRepo.fetchUserProfile(any())).thenAnswer(
      (_) async => UserProfile(
        id: 1,
        name: 'Minh',
        allergens: const ['shrimp'],
        nutritionTargets: const {'sugars': 5.0, 'sodium': 0.3},
        updatedAt: '2026-12-15',
      ),
    );
    profileVm = ProfileViewModel(profileRepository: mockProfileRepo);
    await profileVm.loadProfile();
  });

  tearDown(() {
    profileVm.dispose();
  });

  testWidgets('DetailPage renders dynamic profile analysis and real better alternative from history',
      (tester) async {
    final historyDao = FakeHistoryDao([
      ScanHistoryItem(
        id: 2,
        productId: 2,
        productName: 'Nước suối tinh khiết',
        brand: 'Lavie',
        barcode: '8934588012228',
        evaluationStatus: 'SAFE',
        violationReasons: 'Không đường, phù hợp hồ sơ',
        scannedAt: DateTime.now().toIso8601String(),
      ),
    ]);
    final historyVm = HistoryViewModel(historyDao: historyDao);
    await historyVm.loadHistory();
    addTearDown(historyVm.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ProfileViewModel>.value(value: profileVm),
          ChangeNotifierProvider<HistoryViewModel>.value(value: historyVm),
        ],
        child: const MaterialApp(
          home: DetailPage(food: cocaFood),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Phân tích theo hồ sơ'), findsOneWidget);
    expect(find.textContaining('Điểm:'), findsOneWidget);
    expect(find.textContaining('Yến mạch 45%'), findsNothing);
    expect(find.textContaining('Bột sữa 8%'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đường ≤ 5 g'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Gợi ý sản phẩm phù hợp hơn'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Gợi ý sản phẩm phù hợp hơn'), findsOneWidget);
    expect(find.text('Nước suối tinh khiết'), findsWidgets);
    expect(find.textContaining('Dữ liệu minh họa'), findsNothing);
  });

  testWidgets('ExplanationPage renders dynamic criteria and product-specific AI Chat',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileViewModel>.value(
        value: profileVm,
        child: const MaterialApp(
          home: ExplanationPage(food: cocaFood),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Allergen card comes from profile ('shrimp'), not hardcoded milk/peanut
    expect(find.text('Dị ứng tôm / tép'), findsOneWidget);
    expect(find.text('Dị ứng sữa'), findsNothing);
    expect(find.text('Hạn chế đường'), findsOneWidget);
    expect(find.textContaining('chênh +5,6 g'), findsOneWidget);
    expect(find.textContaining('bài tập'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sản phẩm này có hợp tập gym?'));
    await tester.pumpAndSettle();

    expect(find.text('Trợ lý AI Ăn Lành'), findsOneWidget);
    expect(
      find.textContaining('Đối chiếu cho mục tiêu tập luyện với Nước giải khát Coca-Cola'),
      findsOneWidget,
    );
  });
}
