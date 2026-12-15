import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:an_lanh/data/local/db_helper.dart';
import '../../helpers/test_database_helper.dart';

void main() {
  late Database db;

  setUpAll(() {
    setupTestDatabaseFactory();
  });

  setUp(() async {
    db = await createInMemoryTestDatabase(seedData: true);
  });

  tearDown(() async {
    await DatabaseHelper.reset();
  });

  group('DatabaseHelper Schema & Constraints', () {
    test('all 6 tables are created', () async {
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      );
      final tableNames = tables.map((row) => row['name'] as String).toSet();

      expect(
        tableNames,
        containsAll([
          'users',
          'user_profile',
          'user_allergen',
          'cached_product',
          'product_nutrition',
          'scan_history',
        ]),
      );
    });

    test('foreign keys are enabled via PRAGMA', () async {
      final pragmaResult = await db.rawQuery('PRAGMA foreign_keys');
      expect(pragmaResult.first.values.first, 1);
    });

    test('users table enforces unique username and unique email', () async {
      final now = DateTime.now().toIso8601String();
      await db.insert('users', {
        'username': 'unique_user',
        'email': 'unique@example.com',
        'password_hash': 'hash123',
        'created_at': now,
      });

      // Duplicate email must fail
      expect(
        () async => await db.insert('users', {
          'username': 'another_user',
          'email': 'unique@example.com',
          'password_hash': 'hash456',
          'created_at': now,
        }),
        throwsA(isA<DatabaseException>()),
      );

      // Duplicate username must fail
      expect(
        () async => await db.insert('users', {
          'username': 'unique_user',
          'email': 'another@example.com',
          'password_hash': 'hash789',
          'created_at': now,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('product_nutrition enforces foreign key on product_id', () async {
      expect(
        () async => await db.insert('product_nutrition', {
          'product_id': 99999,
          'nutrition_data': jsonEncode({'sugars': 10}),
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('product_nutrition enforces UNIQUE constraint on product_id', () async {
      final now = DateTime.now().toIso8601String();
      final pId = await db.insert('cached_product', {
        'product_name': 'Test Product',
        'cached_at': now,
      });

      await db.insert('product_nutrition', {
        'product_id': pId,
        'nutrition_data': jsonEncode({'sugars': 5}),
      });

      // Second insert with same product_id without conflictAlgorithm must fail
      expect(
        () async => await db.insert('product_nutrition', {
          'product_id': pId,
          'nutrition_data': jsonEncode({'sugars': 15}),
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('cascade delete removes product_nutrition and scan_history when product deleted',
        () async {
      final now = DateTime.now().toIso8601String();
      final pId = await db.insert('cached_product', {
        'barcode': '9999999999999',
        'product_name': 'Cascade Test Item',
        'cached_at': now,
      });

      await db.insert('product_nutrition', {
        'product_id': pId,
        'nutrition_data': jsonEncode({'energy_kcal': 100}),
      });

      await db.insert('scan_history', {
        'product_id': pId,
        'evaluation_status': 'SAFE',
        'scanned_at': now,
      });

      // Confirm existence
      final nutBefore = await db.query(
        'product_nutrition',
        where: 'product_id = ?',
        whereArgs: [pId],
      );
      final histBefore = await db.query(
        'scan_history',
        where: 'product_id = ?',
        whereArgs: [pId],
      );
      expect(nutBefore.length, 1);
      expect(histBefore.length, 1);

      // Delete parent product
      await db.delete('cached_product', where: 'id = ?', whereArgs: [pId]);

      // Confirm cascaded deletion
      final nutAfter = await db.query(
        'product_nutrition',
        where: 'product_id = ?',
        whereArgs: [pId],
      );
      final histAfter = await db.query(
        'scan_history',
        where: 'product_id = ?',
        whereArgs: [pId],
      );
      expect(nutAfter, isEmpty);
      expect(histAfter, isEmpty);
    });

    test('all 3 performance indexes exist', () async {
      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='index'",
      );
      final indexNames = indexes.map((row) => row['name'] as String).toSet();

      expect(
        indexNames,
        containsAll([
          'idx_product_barcode',
          'idx_history_product',
          'idx_history_scanned_at',
          'idx_history_user',
        ]),
      );
    });

    test('seed data exists and is populated correctly', () async {
      final allergens = await db.query('user_allergen');
      final allergenCodes =
          allergens.map((row) => row['allergen_code'] as String).toSet();
      expect(allergenCodes, containsAll(['milk', 'peanut']));
      expect(allergenCodes, isNot(contains('peanuts')));

      final p1 = await db.query(
        'cached_product',
        where: 'barcode = ?',
        whereArgs: ['8934567890123'],
      );
      expect(p1.length, 1);
      expect(p1.first['product_name'], 'Bánh yến mạch cacao');
      expect(p1.first['nova_group'], '4');
      expect(p1.first['ecoscore_grade'], 'b');
      expect(
        jsonDecode(p1.first['allergens_tags'] as String),
        containsAll(['en:milk', 'en:gluten', 'en:soybeans']),
      );

      final p2 = await db.query(
        'cached_product',
        where: 'barcode = ?',
        whereArgs: ['8934567890456'],
      );
      expect(p2.length, 1);
      expect(p2.first['product_name'], 'Bánh yến mạch nguyên bản');
      expect(p2.first['nova_group'], '3');
      expect(p2.first['ecoscore_grade'], 'a');

      final nut1 = await db.query(
        'product_nutrition',
        where: 'product_id = ?',
        whereArgs: [p1.first['id']],
      );
      expect(nut1.length, 1);
      final data1 = jsonDecode(nut1.first['nutrition_data'] as String);
      expect(data1['sugars'], 18.0);
    });

    test('v3 to v4 upgrade migrates user_profile without SQLite UNIQUE error',
        () async {
      final v3Db = await openDatabase(
        inMemoryDatabasePath,
        version: 3,
        singleInstance: false,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE users (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              username TEXT UNIQUE NOT NULL,
              email TEXT UNIQUE NOT NULL,
              password_hash TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE user_profile (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL,
              nutrition_targets TEXT,
              updated_at TEXT NOT NULL
            )
          ''');
        },
      );

      final now = DateTime.now().toIso8601String();
      await v3Db.insert('user_profile', {
        'id': 1,
        'name': 'Linh',
        'nutrition_targets': jsonEncode({'sugars': 10.0}),
        'updated_at': now,
      });

      await DatabaseHelper.instance.upgradeForTest(v3Db, 3, 4);

      final tables = await v3Db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='app_session'",
      );
      expect(tables.length, 1);

      final profiles = await v3Db.query('user_profile', where: 'id = 1');
      expect(profiles.length, 1);
      expect(profiles.first['is_guest'], 1);
      expect(profiles.first['user_id'], isNull);

      final userId = await v3Db.insert('users', {
        'username': 'linh_test',
        'email': 'linh_test@example.com',
        'password_hash': 'hash',
        'created_at': now,
      });

      await v3Db.insert('user_profile', {
        'user_id': userId,
        'is_guest': 0,
        'name': 'Linh Account',
        'nutrition_targets': jsonEncode({'sugars': 8.0}),
        'updated_at': now,
      });

      // Unique index on user_id must still reject duplicate user_id
      expect(
        () async => await v3Db.insert('user_profile', {
          'user_id': userId,
          'is_guest': 0,
          'name': 'Duplicate User Profile',
          'nutrition_targets': jsonEncode({}),
          'updated_at': now,
        }),
        throwsA(isA<DatabaseException>()),
      );

      await v3Db.close();
    });

    test('v4 to v5 upgrade adds product/history columns and normalizes peanuts',
        () async {
      final v4Db = await openDatabase(
        inMemoryDatabasePath,
        version: 4,
        singleInstance: false,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE users (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              username TEXT UNIQUE NOT NULL,
              email TEXT UNIQUE NOT NULL,
              password_hash TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE user_profile (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER UNIQUE,
              is_guest INTEGER NOT NULL DEFAULT 0,
              name TEXT NOT NULL,
              nutrition_targets TEXT,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE user_allergen (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              profile_id INTEGER NOT NULL,
              allergen_code TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE cached_product (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              barcode TEXT,
              product_name TEXT NOT NULL,
              brand TEXT,
              image_url TEXT,
              ingredients_text TEXT,
              serving_size TEXT,
              nutriscore_grade TEXT,
              is_incomplete INTEGER NOT NULL DEFAULT 0,
              missing_fields TEXT,
              cached_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE scan_history (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              product_id INTEGER NOT NULL,
              evaluation_status TEXT NOT NULL,
              violation_reasons TEXT,
              scanned_at TEXT NOT NULL
            )
          ''');
        },
      );

      final now = DateTime.now().toIso8601String();
      final pId = await v4Db.insert('user_profile', {
        'is_guest': 1,
        'name': 'Linh',
        'nutrition_targets': jsonEncode({'sugars': 10.0}),
        'updated_at': now,
      });
      await v4Db.insert('user_allergen', {
        'profile_id': pId,
        'allergen_code': 'peanuts',
      });
      final prodId = await v4Db.insert('cached_product', {
        'barcode': '8930000000001',
        'product_name': 'Existing Product',
        'cached_at': now,
      });
      await v4Db.insert('scan_history', {
        'product_id': prodId,
        'evaluation_status': 'SAFE',
        'scanned_at': now,
      });

      await DatabaseHelper.instance.upgradeForTest(v4Db, 4, 5);

      final prodCols = (await v4Db.rawQuery('PRAGMA table_info(cached_product)'))
          .map((c) => c['name'] as String)
          .toSet();
      expect(
        prodCols,
        containsAll(['nova_group', 'ecoscore_grade', 'allergens_tags']),
      );

      final histCols = (await v4Db.rawQuery('PRAGMA table_info(scan_history)'))
          .map((c) => c['name'] as String)
          .toSet();
      expect(histCols, contains('user_id'));

      final indexes = (await v4Db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='index'",
      ))
          .map((r) => r['name'] as String)
          .toSet();
      expect(indexes, contains('idx_history_user'));

      final products = await v4Db.query('cached_product');
      expect(products.length, 1);
      expect(products.first['product_name'], 'Existing Product');

      final history = await v4Db.query('scan_history');
      expect(history.length, 1);
      expect(history.first['user_id'], isNull);

      final allergens = await v4Db.query('user_allergen');
      expect(allergens.single['allergen_code'], 'peanut');

      await v4Db.close();
    });

    test('v5 to v6 upgrade creates app_settings and supports setting persistence',
        () async {
      final v5Db = await openDatabase(
        inMemoryDatabasePath,
        version: 5,
        singleInstance: false,
        onCreate: (db, version) async {},
      );

      await DatabaseHelper.instance.upgradeForTest(v5Db, 5, 6);
      final tables = await v5Db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='app_settings'",
      );
      expect(tables.length, 1);

      DatabaseHelper.setTestDatabase(v5Db);
      await DatabaseHelper.instance.setSetting('gemini_api_key', 'test-key-123');
      expect(
        await DatabaseHelper.instance.getSetting('gemini_api_key'),
        'test-key-123',
      );
      await DatabaseHelper.instance.setSetting('gemini_api_key', null);
      expect(await DatabaseHelper.instance.getSetting('gemini_api_key'), isNull);
    });
  });
}
