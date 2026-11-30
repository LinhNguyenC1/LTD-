import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/data/local/daos/history_dao.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import '../helpers/test_database_helper.dart';

void main() {
  late Database db;
  late HistoryDao historyDao;
  late HistoryViewModel viewModel;

  setUpAll(() {
    setupTestDatabaseFactory();
  });

  setUp(() async {
    db = await createInMemoryTestDatabase(seedData: true);
    historyDao = HistoryDao();
    viewModel = HistoryViewModel(historyDao: historyDao);
  });

  tearDown(() async {
    await tearDownTestDatabase(db);
  });

  group('HistoryViewModel', () {
    test('loads seeded history items ordered newest first', () async {
      await viewModel.loadHistory();

      expect(viewModel.totalCount, 1);
      expect(viewModel.allItems.first.productName, 'Bánh yến mạch cacao');
      expect(viewModel.allItems.first.evaluationStatus, 'VIOLATION');
    });

    test('filters items accurately and groups by actual scan date', () async {
      final now = DateTime(2026, 11, 27, 10, 0);
      final todayIso = DateTime(2026, 11, 27, 9, 30).toIso8601String();
      final yesterdayIso = DateTime(2026, 11, 26, 16, 45).toIso8601String();

      await db.delete('scan_history');
      final pToday = await db.insert('cached_product', {
        'barcode': '5449000000996',
        'product_name': 'Coca-Cola',
        'brand': 'Coca-Cola',
        'is_incomplete': 0,
        'cached_at': todayIso,
      });
      final pYesterday = await db.insert('cached_product', {
        'barcode': '8930000000456',
        'product_name': 'Thanh hạt vị dừa',
        'brand': 'Hạt Sớm',
        'is_incomplete': 1,
        'cached_at': yesterdayIso,
      });

      await historyDao.insertHistoryItem(
        ScanHistoryItem(
          productId: pToday,
          evaluationStatus: 'VIOLATION',
          violationReasons: 'Chứa đường cao',
          scannedAt: todayIso,
        ),
      );
      await historyDao.insertHistoryItem(
        ScanHistoryItem(
          productId: pYesterday,
          evaluationStatus: 'INSUFFICIENT_DATA',
          violationReasons: 'Thiếu dữ liệu dinh dưỡng',
          scannedAt: yesterdayIso,
        ),
      );

      await viewModel.loadHistory();
      expect(viewModel.totalCount, 2);

      // All items -> 2 distinct date groups
      final allGroups = viewModel.getGroupedItems(now: now);
      expect(allGroups.length, 2);
      expect(allGroups[0].title, 'Hôm nay');
      expect(allGroups[0].dateSubtitle, '27 tháng 11');
      expect(allGroups[1].title, 'Hôm qua');
      expect(allGroups[1].dateSubtitle, '26 tháng 11');

      // Filter 'Chưa đủ dữ liệu' -> yesterday item MUST stay in 'Hôm qua', never 'Hôm nay'
      viewModel.setFilter('Chưa đủ dữ liệu');
      final filteredGroups = viewModel.getGroupedItems(now: now);
      expect(filteredGroups.length, 1);
      expect(filteredGroups.first.title, 'Hôm qua');
      expect(filteredGroups.first.dateSubtitle, '26 tháng 11');
      expect(filteredGroups.first.items.first.productName, 'Thanh hạt vị dừa');
    });

    test('deletes single item and clears all history', () async {
      await viewModel.loadHistory();
      final firstId = viewModel.allItems.first.id!;

      final deleted = await viewModel.deleteItem(firstId);
      expect(deleted, isTrue);
      expect(viewModel.totalCount, 0);

      // Insert 2 more items and clear all
      final products = await db.query('cached_product');
      final pId = products.first['id'] as int;
      await historyDao.insertHistoryItem(
        ScanHistoryItem(
          productId: pId,
          evaluationStatus: 'SAFE',
          scannedAt: DateTime.now().toIso8601String(),
        ),
      );
      await viewModel.loadHistory();
      expect(viewModel.totalCount, 1);

      final cleared = await viewModel.clearAllHistory();
      expect(cleared, isTrue);
      expect(viewModel.totalCount, 0);
      expect(await historyDao.getAllHistory(), isEmpty);
    });
  });
}
