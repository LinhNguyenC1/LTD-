import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/data/local/daos/history_dao.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import 'package:an_lanh/presentation/screens/history/history_page.dart';
import 'package:provider/provider.dart';

class InMemoryHistoryDao extends HistoryDao {
  final List<ScanHistoryItem> items;

  InMemoryHistoryDao(this.items);

  @override
  Future<List<ScanHistoryItem>> getAllHistory() async =>
      List<ScanHistoryItem>.from(items);

  @override
  Future<int> insertHistoryItem(ScanHistoryItem item) async {
    items.insert(0, item);
    return item.id ?? items.length;
  }

  @override
  Future<int> deleteHistoryItem(int id) async {
    final before = items.length;
    items.removeWhere((e) => e.id == id);
    return before - items.length;
  }

  @override
  Future<int> deleteAllHistory() async {
    final count = items.length;
    items.clear();
    return count;
  }
}

void main() {
  Widget buildTestableHistoryPage({
    required HistoryViewModel vm,
    required void Function(Food) onOpenFood,
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) {
    return ChangeNotifierProvider<HistoryViewModel>.value(
      value: vm,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: HistoryPage(onOpenFood: onOpenFood),
      ),
    );
  }

  group('HistoryPage Widget & Responsive Tests', () {
    testWidgets('displays history items, filters accurately, and handles empty filter',
        (tester) async {
      final now = DateTime.now().toIso8601String();
      final dao = InMemoryHistoryDao([
        ScanHistoryItem(
          id: 2,
          productId: 2,
          productName: 'Nutella Ferrero',
          brand: 'Ferrero',
          barcode: '3017620422003',
          evaluationStatus: 'VIOLATION',
          violationReasons: 'Chứa sữa',
          scannedAt: now,
        ),
        ScanHistoryItem(
          id: 1,
          productId: 1,
          productName: 'Bánh yến mạch cacao',
          brand: 'Mộc Hạt',
          barcode: '8934567890123',
          evaluationStatus: 'VIOLATION',
          violationReasons: 'Chứa bột sữa; Đường 18g/100g vượt ngưỡng',
          scannedAt: now,
        ),
      ]);

      final vm = HistoryViewModel(historyDao: dao);
      await vm.loadHistory();

      Food? openedFood;
      await tester.pumpWidget(
        buildTestableHistoryPage(
          vm: vm,
          onOpenFood: (f) => openedFood = f,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 sản phẩm · Lưu trên thiết bị'), findsOneWidget);
      expect(find.text('Nutella Ferrero'), findsAtLeastNWidgets(1));
      expect(find.text('Bánh yến mạch cacao'), findsOneWidget);

      // Filter to 'Chưa đủ dữ liệu' -> empty state appears
      await tester.tap(find.byKey(const Key('history_filter_Chưa đủ dữ liệu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history_empty_state')), findsOneWidget);

      // Reset filter back to 'Tất cả'
      await tester.tap(find.byKey(const Key('history_reset_filter_button')));
      await tester.pumpAndSettle();
      expect(find.text('Nutella Ferrero'), findsAtLeastNWidgets(1));

      // Tap card to open Detail callback
      await tester.tap(find.text('Nutella Ferrero').last);
      await tester.pumpAndSettle();
      expect(openedFood?.name, 'Nutella Ferrero');
    });

    testWidgets('shows empty state when all history is cleared',
        (tester) async {
      final dao = InMemoryHistoryDao([
        ScanHistoryItem(
          id: 1,
          productId: 1,
          productName: 'Bánh yến mạch cacao',
          brand: 'Mộc Hạt',
          evaluationStatus: 'VIOLATION',
          violationReasons: 'Chứa sữa',
          scannedAt: DateTime.now().toIso8601String(),
        ),
      ]);
      final vm = HistoryViewModel(historyDao: dao);
      await vm.loadHistory();

      await tester.pumpWidget(
        buildTestableHistoryPage(vm: vm, onOpenFood: (_) {}),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('history_clear_all_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('history_clear_all_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Xác nhận xóa'));
      await tester.pumpAndSettle();

      expect(find.text('0 sản phẩm · Lưu trên thiết bị'), findsOneWidget);
      expect(find.text('Chưa có lịch sử đánh giá'), findsOneWidget);
    });

    for (final screenSize in [
      const Size(320, 568),
      const Size(360, 640),
      const Size(800, 1280),
    ]) {
      testWidgets(
          'renders cleanly without overflow at ${screenSize.width.toInt()}x${screenSize.height.toInt()} with 1.25x font',
          (tester) async {
        tester.view.physicalSize = screenSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dao = InMemoryHistoryDao([
          ScanHistoryItem(
            id: 1,
            productId: 1,
            barcode: '8934567890999',
            productName:
                'Sản phẩm ngũ cốc nguyên hạt yến mạch mật ong siêu dài kiểm tra tràn dòng',
            brand: 'Thương hiệu rất dài để kiểm tra responsive',
            evaluationStatus: 'VIOLATION',
            violationReasons: 'Chứa sữa; Đường 22g vượt ngưỡng cá nhân',
            scannedAt: DateTime.now().toIso8601String(),
          ),
        ]);

        final vm = HistoryViewModel(historyDao: dao);
        await vm.loadHistory();

        await tester.pumpWidget(
          buildTestableHistoryPage(
            vm: vm,
            onOpenFood: (_) {},
            size: screenSize,
            textScale: 1.25,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Lịch sử đánh giá'), findsOneWidget);
      });
    }
  });
}
