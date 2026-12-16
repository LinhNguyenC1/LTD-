import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/data/local/daos/history_dao.dart';
import 'package:an_lanh/data/models/food.dart';
import 'package:an_lanh/data/models/scan_history_item.dart';
import 'package:an_lanh/data/models/user_profile.dart';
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

    test('isolates history per userId and preserves guest/other-user records on clear',
        () async {
      final now = DateTime.now().toIso8601String();
      await db.insert('users', {
        'id': 10,
        'username': 'user_ten',
        'email': 'u10@example.com',
        'password_hash': 'hash',
        'created_at': now,
      });
      await db.insert('users', {
        'id': 20,
        'username': 'user_twenty',
        'email': 'u20@example.com',
        'password_hash': 'hash',
        'created_at': now,
      });

      final products = await db.query('cached_product');
      final product1Id = products[0]['id'] as int;
      final product2Id = products[1]['id'] as int;

      await historyDao.insertHistoryItem(
        ScanHistoryItem(
          userId: 10,
          productId: product2Id,
          evaluationStatus: 'SAFE',
          violationReasons: 'An toàn cho user 10',
          scannedAt: now,
        ),
      );
      await historyDao.insertHistoryItem(
        ScanHistoryItem(
          userId: 20,
          productId: product1Id,
          evaluationStatus: 'VIOLATION',
          violationReasons: 'Vi phạm cho user 20',
          scannedAt: now,
        ),
      );

      // Guest (null) still only sees seeded guest history (1 item)
      await viewModel.syncForUser(null);
      expect(viewModel.activeUserId, isNull);
      expect(viewModel.totalCount, 1);

      // User 10 sees only user 10's history (product 2)
      await viewModel.syncForUser(10);
      expect(viewModel.activeUserId, 10);
      expect(viewModel.totalCount, 1);
      expect(viewModel.allItems.first.userId, 10);
      expect(viewModel.allItems.first.productName, 'Bánh yến mạch nguyên bản');

      // Clearing history while activeUserId == 10 must only delete user 10's rows
      await viewModel.clearAllHistory();
      expect(viewModel.totalCount, 0);
      expect((await historyDao.getHistoryForUser(null)).length, 1);
      expect((await historyDao.getHistoryForUser(20)).length, 1);
    });

    test('surfaces nova_group and ecoscore_grade from joined cached_product in toFood()',
        () async {
      await viewModel.loadHistory();
      expect(viewModel.allItems, isNotEmpty);

      final food = viewModel.allItems.first.toFood();
      expect(food.nova, '4');
      expect(food.ecoScore, 'B');
    });

    test('reEvaluateForProfile updates persisted verdicts when profile allergens and targets change',
        () async {
      await viewModel.loadHistory();
      expect(viewModel.allItems.first.evaluationResult, Result.bad);

      // 1. Remove milk allergy while keeping sugar <= 10g -> should downgrade to WARNING
      await viewModel.reEvaluateForProfile(
        UserProfile(
          id: 1,
          isGuest: true,
          name: 'Linh',
          allergens: const ['peanut'],
          nutritionTargets: const {'sugars': 10.0},
          updatedAt: '2026-12-16',
        ),
      );
      expect(viewModel.allItems.first.evaluationStatus, 'WARNING');
      expect(viewModel.allItems.first.evaluationResult, Result.warn);

      // 2. Relax sugar limit (25g) and keep no milk -> becomes SAFE
      await viewModel.reEvaluateForProfile(
        UserProfile(
          id: 1,
          isGuest: true,
          name: 'Linh',
          allergens: const [],
          nutritionTargets: const {'sugars': 25.0},
          updatedAt: '2026-12-16',
        ),
      );
      expect(viewModel.allItems.first.evaluationStatus, 'SAFE');
      expect(viewModel.allItems.first.evaluationResult, Result.good);

      // Reload from SQLite to confirm persistence
      final freshVm = HistoryViewModel(historyDao: historyDao);
      addTearDown(freshVm.dispose);
      await freshVm.loadHistory();
      expect(freshVm.allItems.first.evaluationStatus, 'SAFE');

      // 3. Re-add milk allergy -> flips back to VIOLATION
      await viewModel.reEvaluateForProfile(
        UserProfile(
          id: 1,
          isGuest: true,
          name: 'Linh',
          allergens: const ['milk'],
          nutritionTargets: const {},
          updatedAt: '2026-12-16',
        ),
      );
      expect(viewModel.allItems.first.evaluationStatus, 'VIOLATION');
      expect(viewModel.allItems.first.evaluationResult, Result.bad);
    });
  });
}
