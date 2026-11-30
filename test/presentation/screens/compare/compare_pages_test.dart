import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/business_logic/viewmodels/profile_viewmodel.dart';
import 'package:an_lanh/data/local/daos/history_dao.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import 'package:an_lanh/data/models/user_profile.dart';
import 'package:an_lanh/data/repositories/profile_repository.dart';
import 'package:an_lanh/presentation/screens/compare/compare_select_page.dart';
import 'package:an_lanh/presentation/screens/compare/compare_table_page.dart';

class _FakeHistoryDao extends HistoryDao {
  final List<ScanHistoryItem> items;
  _FakeHistoryDao(this.items);

  @override
  Future<List<ScanHistoryItem>> getAllHistory() async =>
      List<ScanHistoryItem>.from(items);
}

class _FakeProfileRepository extends ProfileRepository {
  UserProfile? storedProfile;
  _FakeProfileRepository(this.storedProfile);

  @override
  Future<UserProfile?> fetchUserProfile([int? userId]) async => storedProfile;
}

void main() {
  Widget wrapWithApp(
    Widget child, {
    ProfileViewModel? profileVm,
    HistoryViewModel? historyVm,
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) {
    final providers = <ChangeNotifierProvider<dynamic>>[];
    if (profileVm != null) {
      providers.add(
        ChangeNotifierProvider<ProfileViewModel>.value(value: profileVm),
      );
    }
    if (historyVm != null) {
      providers.add(
        ChangeNotifierProvider<HistoryViewModel>.value(value: historyVm),
      );
    }

    final app = MaterialApp(
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner!,
      ),
      home: child,
    );

    if (providers.isEmpty) return app;
    return MultiProvider(providers: providers, child: app);
  }

  group('Compare Module Test Suite (TC-CMP-01 -> TC-CMP-07)', () {
    testWidgets('TC-CMP-01: selects 2 products and compares 8 criteria',
        (tester) async {
      await tester.pumpWidget(wrapWithApp(const CompareSelectPage()));
      await tester.pumpAndSettle();

      expect(find.text('Đã chọn 2/2 sản phẩm.\nMuốn đổi, hãy chọn hoặc bỏ chọn sản phẩm.'), findsOneWidget);

      final buttonFinder = find.widgetWithText(FilledButton, 'So sánh 2 sản phẩm');
      expect(buttonFinder, findsOneWidget);

      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(find.text('Đặt hai nhãn cạnh nhau'), findsOneWidget);
      expect(find.text('Kết luận cá nhân'), findsOneWidget);
      expect(find.text('Dị ứng sữa'), findsOneWidget);
      expect(find.text('Đậu phộng'), findsOneWidget);
      expect(find.text('Đường /100 g'), findsOneWidget);
      expect(find.text('Muối /100 g'), findsOneWidget);
      expect(find.text('NOVA'), findsOneWidget);
      expect(find.text('Nutri-Score'), findsOneWidget);
      expect(find.text('Eco-Score'), findsOneWidget);
    });

    testWidgets(
        'TC-CMP-02: scanned product passed via initialFoodA appears in CompareSelectPage without duplicate pair',
        (tester) async {
      const scannedCoca = Food(
        id: '5449000000996',
        brand: 'Coca-Cola',
        name: 'Coca-Cola Original',
        weight: '330 ml',
        barcode: '5449000000996',
        tone: 'gold',
        result: Result.warn,
        sugar: '10,6 g',
        salt: '0,01 g',
        nova: '4',
        nutriScore: 'E',
        ecoScore: '',
        reason: 'Đường 10,6 g vượt ngưỡng cá nhân',
        ingredients: 'Nước bão hòa CO2, đường mía, màu caramen, hương tự nhiên',
        allergenWarning: 'Không ghi nhận chất gây dị ứng theo hồ sơ.',
        scanDate: 'Hôm nay, 08:30',
        summaryTags: 'Đường 10,6 g/100 g',
      );

      final historyVm = HistoryViewModel(historyDao: _FakeHistoryDao([]));
      await historyVm.loadHistory();

      await tester.pumpWidget(
        wrapWithApp(
          const CompareSelectPage(initialFoodA: scannedCoca),
          historyVm: historyVm,
        ),
      );
      await tester.pumpAndSettle();

      // Coca-Cola must appear in the selection list
      expect(find.text('Coca-Cola Original'), findsAtLeastNWidgets(1));

      // Tap compare and verify Coca-Cola is shown on CompareTablePage
      await tester.tap(find.widgetWithText(FilledButton, 'So sánh 2 sản phẩm'));
      await tester.pumpAndSettle();
      expect(find.text('Coca-Cola Original'), findsAtLeastNWidgets(1));
    });

    testWidgets(
        'TC-CMP-03: deselecting below 2 disables compare button and never crashes',
        (tester) async {
      await tester.pumpWidget(wrapWithApp(const CompareSelectPage()));
      await tester.pumpAndSettle();

      // Tap first selected item (Bánh yến mạch cacao) to deselect -> 1/2 remaining
      await tester.tap(find.text('Bánh yến mạch cacao').last);
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'So sánh 2 sản phẩm'),
      );
      expect(button.onPressed, isNull);

      // Tapping the last remaining selected item should not throw RangeError
      await tester.tap(find.text('Bánh yến mạch nguyên bản').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'TC-CMP-04: missing fields display "Chưa có dữ liệu", never blank or "0"',
        (tester) async {
      const incompleteScanned = Food(
        id: '9990001112223',
        brand: 'Hạt Mới',
        name: 'Thanh hạt dinh dưỡng thiếu nhãn',
        weight: '40 g',
        barcode: '9990001112223',
        tone: 'slate',
        result: Result.unknown,
        sugar: '',
        salt: '',
        nova: '',
        nutriScore: 'Chưa có',
        ecoScore: '',
        reason: 'Thiếu dữ liệu dinh dưỡng',
        ingredients: '',
        allergenWarning: '',
        scanDate: 'Hôm nay',
        summaryTags: 'Thiếu dữ liệu',
      );

      await tester.pumpWidget(
        wrapWithApp(
          const CompareTablePage(
            foodA: foodOriginal,
            foodB: incompleteScanned,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expect at least 4 "Chưa có dữ liệu" cells (sugar, salt, nova, ecoScore)
      expect(find.text('Chưa có dữ liệu'), findsAtLeastNWidgets(4));
      expect(find.text(''), findsNothing);
    });

    testWidgets(
        'TC-CMP-05: selecting 3rd item replaces 1st, and swapping A<->B keeps verdict & allergy accurate',
        (tester) async {
      await tester.pumpWidget(wrapWithApp(const CompareSelectPage()));
      await tester.pumpAndSettle();

      // Initially 2/2 (cacao + original). Tap 3rd item (Thanh hạt vị dừa) -> still 2/2
      await tester.tap(find.text('Thanh hạt vị dừa').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Đã chọn 2/2 sản phẩm.\nMuốn đổi, hãy chọn hoặc bỏ chọn sản phẩm.'),
        findsOneWidget,
      );

      // Now test swapped order directly on CompareTablePage:
      // foodA = foodOriginal (Good, An Mộc), foodB = foodCocoa (Bad, has milk, Mộc Hạt)
      await tester.pumpWidget(
        wrapWithApp(
          const CompareTablePage(
            foodA: foodOriginal,
            foodB: foodCocoa,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verdict must identify An Mộc (foodA) as better, NOT Mộc Hạt (foodB)
      expect(find.textContaining('An Mộc phù hợp hơn theo hồ sơ của bạn'),
          findsOneWidget);
      expect(find.text('Có sữa 8%'), findsOneWidget);
      // foodB (Mộc Hạt) contains milk -> must NOT say foodB is milk-free or better
      expect(find.textContaining('Mộc Hạt phù hợp hơn'), findsNothing);

      // Scroll down to Explanation Card
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.textContaining('Vì sao An Mộc được đánh giá phù hợp hơn?'),
          findsOneWidget);
    });

    testWidgets(
        'TC-CMP-06: CompareTablePage evaluates dynamically against ProfileViewModel targets',
        (tester) async {
      final customProfile = UserProfile(
        id: 1,
        userId: null,
        isGuest: true,
        name: 'Linh',
        allergens: ['soy'], // No milk allergy, has soy allergy
        nutritionTargets: {'sugars': 3.0, 'sodium': 0.50},
        updatedAt: '2026-11-27T08:00:00Z',
      );
      final profileVm = ProfileViewModel(
        profileRepository: _FakeProfileRepository(customProfile),
      );
      await profileVm.loadProfile();

      await tester.pumpWidget(
        wrapWithApp(
          const CompareTablePage(
            foodA: foodCocoa,
            foodB: foodOriginal,
          ),
          profileVm: profileVm,
        ),
      );
      await tester.pumpAndSettle();

      // Should reflect custom soy allergy or 3g sugar limit from profile
      expect(find.textContaining('Dị ứng đậu nành'), findsOneWidget);
    });

    for (final screenSize in [
      const Size(320, 568),
      const Size(360, 640),
      const Size(390, 844),
      const Size(800, 1280),
    ]) {
      testWidgets(
          'TC-CMP-07: CompareSelectPage & CompareTablePage render cleanly without overflow at ${screenSize.width.toInt()}x${screenSize.height.toInt()} (1.25x font)',
          (tester) async {
        tester.view.physicalSize = screenSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrapWithApp(
            const CompareSelectPage(),
            size: screenSize,
            textScale: 1.25,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrapWithApp(
            const CompareTablePage(
              foodA: foodCocoa,
              foodB: foodOriginal,
            ),
            size: screenSize,
            textScale: 1.25,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
