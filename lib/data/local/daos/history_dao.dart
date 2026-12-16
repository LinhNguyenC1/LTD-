import '../db_helper.dart';
import '../../models/scan_history_item.dart';

class HistoryDao {
  final DatabaseHelper _dbHelper;

  HistoryDao({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<int> insertHistoryItem(ScanHistoryItem item) async {
    final db = await _dbHelper.database;
    return await db.insert('scan_history', item.toMap());
  }

  static const String _selectHistoryPrefix = '''
      SELECT 
        h.id,
        h.user_id,
        h.product_id,
        h.evaluation_status,
        h.violation_reasons,
        h.scanned_at,
        p.product_name,
        p.brand,
        p.image_url,
        p.barcode,
        p.ingredients_text,
        p.serving_size,
        p.nutriscore_grade,
        p.nova_group,
        p.ecoscore_grade,
        p.allergens_tags,
        p.is_incomplete,
        p.missing_fields,
        n.nutrition_data
      FROM scan_history h
      INNER JOIN cached_product p ON h.product_id = p.id
      LEFT JOIN product_nutrition n ON n.product_id = p.id
  ''';

  Future<List<ScanHistoryItem>> getAllHistory() async {
    final db = await _dbHelper.database;

    final result = await db.rawQuery('''
      $_selectHistoryPrefix
      WHERE h.user_id IS NULL
      ORDER BY h.scanned_at DESC, h.id DESC
    ''');

    return result.map((map) => ScanHistoryItem.fromMap(map)).toList();
  }

  Future<List<ScanHistoryItem>> getHistoryForUser(int? userId) async {
    if (userId == null) {
      return getAllHistory();
    }
    final db = await _dbHelper.database;
    final result = await db.rawQuery('''
      $_selectHistoryPrefix
      WHERE h.user_id = ?
      ORDER BY h.scanned_at DESC, h.id DESC
    ''', [userId]);

    return result.map((map) => ScanHistoryItem.fromMap(map)).toList();
  }

  Future<void> updateEvaluations(
    List<({int id, String evaluationStatus, String violationReasons})> updates,
  ) async {
    if (updates.isEmpty) return;
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      for (final item in updates) {
        await txn.update(
          'scan_history',
          {
            'evaluation_status': item.evaluationStatus,
            'violation_reasons': item.violationReasons,
          },
          where: 'id = ?',
          whereArgs: [item.id],
        );
      }
    });
  }

  Future<int> deleteHistoryItem(int id) async {
    final db = await _dbHelper.database;
    return await db.delete(
      'scan_history',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAllHistory() async {
    final db = await _dbHelper.database;
    return await db.delete(
      'scan_history',
      where: 'user_id IS NULL',
    );
  }

  Future<int> deleteAllHistoryForUser(int? userId) async {
    if (userId == null) {
      return deleteAllHistory();
    }
    final db = await _dbHelper.database;
    return await db.delete(
      'scan_history',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }
}
