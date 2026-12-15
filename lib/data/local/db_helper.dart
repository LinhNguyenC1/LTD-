import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  @visibleForTesting
  static void setTestDatabase(Database? db) {
    _database = db;
  }

  @visibleForTesting
  static Future<void> reset() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('an_lanh.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 6,
      onConfigure: _onConfigure,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  @visibleForTesting
  Future<void> upgradeForTest(Database db, int oldVersion, int newVersion) =>
      _onUpgrade(db, oldVersion, newVersion);

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 4) {
      // Incremental migration to Version 4 preserving user data
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_session (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          current_user_id INTEGER,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (current_user_id) REFERENCES users (id) ON DELETE SET NULL
        )
      ''');

      // SQLite does not allow ALTER TABLE ADD COLUMN ... UNIQUE directly.
      final tableInfo = await db.rawQuery('PRAGMA table_info(user_profile)');
      final hasUserId = tableInfo.any((column) => column['name'] == 'user_id');
      final hasIsGuest = tableInfo.any((column) => column['name'] == 'is_guest');

      if (!hasUserId) {
        await db.execute('ALTER TABLE user_profile ADD COLUMN user_id INTEGER');
      }
      if (!hasIsGuest) {
        await db.execute(
          'ALTER TABLE user_profile ADD COLUMN is_guest INTEGER NOT NULL DEFAULT 0',
        );
        // Existing profile ID 1 is assigned as Guest Profile when unlinked.
        await db.execute(
          'UPDATE user_profile SET is_guest = 1 WHERE id = 1 AND user_id IS NULL',
        );
      }
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profile_user_id ON user_profile(user_id)',
      );
    }

    if (oldVersion < 5 && newVersion >= 5) {
      Future<bool> tableExists(String name) async {
        final rows = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
          [name],
        );
        return rows.isNotEmpty;
      }

      if (await tableExists('cached_product')) {
        final productCols = await db.rawQuery('PRAGMA table_info(cached_product)');
        final colNames =
            productCols.map((c) => c['name'] as String).toSet();
        if (!colNames.contains('nova_group')) {
          await db.execute(
            'ALTER TABLE cached_product ADD COLUMN nova_group TEXT',
          );
        }
        if (!colNames.contains('ecoscore_grade')) {
          await db.execute(
            'ALTER TABLE cached_product ADD COLUMN ecoscore_grade TEXT',
          );
        }
        if (!colNames.contains('allergens_tags')) {
          await db.execute(
            'ALTER TABLE cached_product ADD COLUMN allergens_tags TEXT',
          );
        }
      }

      if (await tableExists('scan_history')) {
        final historyCols = await db.rawQuery('PRAGMA table_info(scan_history)');
        final colNames =
            historyCols.map((c) => c['name'] as String).toSet();
        if (!colNames.contains('user_id')) {
          await db.execute(
            'ALTER TABLE scan_history ADD COLUMN user_id INTEGER',
          );
        }
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_history_user ON scan_history(user_id)',
        );
      }

      if (await tableExists('user_allergen')) {
        await db.execute(
          "UPDATE user_allergen SET allergen_code = 'peanut' WHERE allergen_code = 'peanuts'",
        );
      }
    }

    if (oldVersion < 6 && newVersion >= 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          setting_key TEXT PRIMARY KEY,
          setting_value TEXT,
          updated_at TEXT NOT NULL
        )
      ''');
    }
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        email TEXT UNIQUE NOT NULL,
        password_hash TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profile (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER UNIQUE,
        is_guest INTEGER NOT NULL DEFAULT 0,
        name TEXT NOT NULL,
        nutrition_targets TEXT,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_allergen (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL,
        allergen_code TEXT NOT NULL,
        FOREIGN KEY (profile_id) REFERENCES user_profile (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        current_user_id INTEGER,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (current_user_id) REFERENCES users (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_product (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT,
        product_name TEXT NOT NULL,
        brand TEXT,
        image_url TEXT,
        ingredients_text TEXT,
        serving_size TEXT,
        nutriscore_grade TEXT,
        nova_group TEXT,
        ecoscore_grade TEXT,
        allergens_tags TEXT,
        is_incomplete INTEGER NOT NULL DEFAULT 0,
        missing_fields TEXT,
        cached_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_nutrition (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL UNIQUE,
        nutrition_data TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES cached_product (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS scan_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        product_id INTEGER NOT NULL,
        evaluation_status TEXT NOT NULL,
        violation_reasons TEXT,
        scanned_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES cached_product (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_barcode ON cached_product(barcode)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_history_product ON scan_history(product_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_history_scanned_at ON scan_history(scanned_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_history_user ON scan_history(user_id)',
    );

    await _seedSampleData(db);
  }

  Future<void> _seedSampleData(Database db) async {
    final now = DateTime.now().toIso8601String();

    // Default Guest Profile (is_guest = 1, user_id = null)
    final guestProfileId = await db.insert('user_profile', {
      'user_id': null,
      'is_guest': 1,
      'name': 'Linh',
      'nutrition_targets': jsonEncode({'sugars': 10.0, 'sodium': 0.30}),
      'updated_at': now,
    });

    await db.insert('user_allergen', {
      'profile_id': guestProfileId,
      'allergen_code': 'milk',
    });
    await db.insert('user_allergen', {
      'profile_id': guestProfileId,
      'allergen_code': 'peanut',
    });

    final productId1 = await db.insert('cached_product', {
      'barcode': '8934567890123',
      'product_name': 'Bánh yến mạch cacao',
      'brand': 'Mộc Hạt',
      'ingredients_text':
          'Yến mạch 45%, bột mì, đường, dầu cọ, bột sữa 8%, cacao 4%, lecithin đậu nành, muối',
      'serving_size': '100g',
      'nutriscore_grade': 'c',
      'nova_group': '4',
      'ecoscore_grade': 'b',
      'allergens_tags': jsonEncode(['en:milk', 'en:gluten', 'en:soybeans']),
      'is_incomplete': 0,
      'cached_at': now,
    });

    await db.insert('product_nutrition', {
      'product_id': productId1,
      'nutrition_data': jsonEncode({
        'energy_kcal': 450,
        'total_fat': 16.5,
        'saturated_fat': 7.2,
        'carbohydrate': 64.0,
        'sugars': 18.0,
        'protein': 7.5,
        'sodium': 0.42,
      }),
    });

    await db.insert('scan_history', {
      'product_id': productId1,
      'evaluation_status': 'VIOLATION',
      'violation_reasons':
          'Chứa bột sữa (trùng dị ứng sữa); Đường 18g/100g vượt ngưỡng',
      'scanned_at': now,
    });

    final productId2 = await db.insert('cached_product', {
      'barcode': '8934567890456',
      'product_name': 'Bánh yến mạch nguyên bản',
      'brand': 'An Mộc',
      'ingredients_text':
          'Yến mạch nguyên cám 70%, hạt bí, mật ong rừng, dầu hướng dương, muối biển',
      'serving_size': '100g',
      'nutriscore_grade': 'b',
      'nova_group': '3',
      'ecoscore_grade': 'a',
      'allergens_tags': jsonEncode(['en:gluten']),
      'is_incomplete': 0,
      'cached_at': now,
    });

    await db.insert('product_nutrition', {
      'product_id': productId2,
      'nutrition_data': jsonEncode({
        'energy_kcal': 380,
        'total_fat': 9.0,
        'saturated_fat': 1.5,
        'carbohydrate': 60.0,
        'sugars': 4.2,
        'protein': 11.0,
        'sodium': 0.12,
      }),
    });
  }

  Future<void> _ensureSettingsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<String?> getSetting(String key) async {
    final db = await database;
    await _ensureSettingsTable(db);
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['setting_value'] as String?;
  }

  Future<void> setSetting(String key, String? value) async {
    final db = await database;
    await _ensureSettingsTable(db);
    if (value == null) {
      await db.delete(
        'app_settings',
        where: 'setting_key = ?',
        whereArgs: [key],
      );
      return;
    }
    await db.insert(
      'app_settings',
      {
        'setting_key': key,
        'setting_value': value,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
