import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:an_lanh/business_logic/viewmodels/history_viewmodel.dart';
import 'package:an_lanh/business_logic/viewmodels/profile_viewmodel.dart';
import 'package:an_lanh/main.dart';
import 'helpers/test_database_helper.dart';

void main() {
  late Database db;

  setUpAll(() {
    setupTestDatabaseFactory();
  });

  setUp(() async {
    db = await createInMemoryTestDatabase(seedData: true);
  });

  tearDown(() async {
    await tearDownTestDatabase(db);
  });

  Future<void> drainAsyncAndSettle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('renders home screen', (tester) async {
    await tester.pumpWidget(const AnLanhApp());
    await drainAsyncAndSettle(tester);
    expect(find.textContaining('Hiểu nhãn.'), findsOneWidget);
    expect(find.text('Quét mã vạch'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('auto-syncs ProfileViewModel and HistoryViewModel with active session on startup',
      (tester) async {
    late final int userId;
    await tester.runAsync(() async {
      final now = DateTime.now().toIso8601String();
      userId = await db.insert('users', {
        'username': 'minh_anh',
        'email': 'minhanh@example.com',
        'password_hash': 'hash',
        'created_at': now,
      });
      final profileId = await db.insert('user_profile', {
        'user_id': userId,
        'is_guest': 0,
        'name': 'Minh Anh',
        'nutrition_targets': jsonEncode({'sugars': 8.0}),
        'updated_at': now,
      });
      await db.insert('user_allergen', {
        'profile_id': profileId,
        'allergen_code': 'gluten',
      });
      await db.insert('app_session', {
        'id': 1,
        'current_user_id': userId,
        'updated_at': now,
      });

      final products = await db.query('cached_product');
      await db.insert('scan_history', {
        'user_id': userId,
        'product_id': products[1]['id'],
        'evaluation_status': 'SAFE',
        'violation_reasons': 'An toàn cho Minh Anh',
        'scanned_at': now,
      });
    });

    await tester.pumpWidget(const AnLanhApp());
    await drainAsyncAndSettle(tester);

    final scaffoldCtx = tester.element(find.byType(Scaffold).first);
    final profileVm = Provider.of<ProfileViewModel>(scaffoldCtx, listen: false);
    final historyVm = Provider.of<HistoryViewModel>(scaffoldCtx, listen: false);

    expect(profileVm.activeUserId, userId);
    expect(profileVm.profile?.name, 'Minh Anh');
    expect(profileVm.profile?.allergens, contains('gluten'));
    expect(historyVm.activeUserId, userId);
    expect(historyVm.totalCount, 1);
    expect(historyVm.allItems.first.productName, 'Bánh yến mạch nguyên bản');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
