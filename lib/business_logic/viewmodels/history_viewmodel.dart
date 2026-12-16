import 'package:flutter/foundation.dart';
import '../../data/local/daos/history_dao.dart';
import '../../data/models/food.dart';
import '../../data/models/scan_history_item.dart';
import '../../data/models/user_profile.dart';
import '../rules/product_evaluator.dart';

class HistoryDateGroup {
  final String title;
  final String dateSubtitle;
  final List<ScanHistoryItem> items;

  const HistoryDateGroup({
    required this.title,
    required this.dateSubtitle,
    required this.items,
  });
}

class HistoryViewModel extends ChangeNotifier {
  final HistoryDao _historyDao;

  List<ScanHistoryItem> _items = [];
  String _selectedFilter = 'Tất cả';
  bool _isLoading = false;
  String? _errorMessage;
  int? _activeUserId;
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  HistoryViewModel({HistoryDao? historyDao})
      : _historyDao = historyDao ?? HistoryDao();

  List<ScanHistoryItem> get allItems => List.unmodifiable(_items);
  String get selectedFilter => _selectedFilter;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  int get totalCount => _items.length;
  int? get activeUserId => _activeUserId;

  List<ScanHistoryItem> get filteredItems {
    if (_selectedFilter == 'Không phù hợp') {
      return _items.where((item) => item.evaluationResult == Result.bad).toList();
    }
    if (_selectedFilter == 'Chưa đủ dữ liệu') {
      return _items
          .where((item) => item.evaluationResult == Result.unknown)
          .toList();
    }
    return List.unmodifiable(_items);
  }

  Future<void> loadHistory({int? userId, bool updateActiveUser = false}) async {
    if (updateActiveUser || userId != null) {
      _activeUserId = userId;
    }

    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      _items = await _historyDao.getHistoryForUser(_activeUserId);
    } catch (e) {
      _errorMessage = 'Lỗi khi tải lịch sử đánh giá: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> syncForUser(int? userId) async {
    await loadHistory(userId: userId, updateActiveUser: true);
  }

  Future<void> reEvaluateForProfile(
    UserProfile? profile, {
    int? userId,
  }) async {
    final targetUserId = userId ?? _activeUserId;
    if (userId != null) {
      _activeUserId = userId;
    }

    try {
      final currentItems = await _historyDao.getHistoryForUser(targetUserId);
      if (currentItems.isEmpty) {
        _items = [];
        _safeNotify();
        return;
      }

      final allergens = profile?.allergens ?? const <String>[];
      final targets = profile?.nutritionTargets ?? const <String, double>{};
      final List<({int id, String evaluationStatus, String violationReasons})>
          updates = [];

      for (final item in currentItems) {
        final itemId = item.id;
        if (itemId == null) continue;
        final eval = ProductEvaluator.evaluate(
          userAllergens: allergens,
          userTargets: targets,
          ingredientsText: item.ingredientsText,
          allergensTags: item.allergensTags,
          nutritionData: item.nutritionData,
          isIncomplete: item.isIncomplete,
          missingFields: item.missingFields,
        );
        if (eval.evaluationStatus != item.evaluationStatus ||
            eval.violationReasons != (item.violationReasons ?? '')) {
          updates.add((
            id: itemId,
            evaluationStatus: eval.evaluationStatus,
            violationReasons: eval.violationReasons,
          ));
        }
      }

      if (updates.isNotEmpty) {
        await _historyDao.updateEvaluations(updates);
      }
      _items = await _historyDao.getHistoryForUser(targetUserId);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Lỗi khi cập nhật lại lịch sử đánh giá: $e';
    } finally {
      _safeNotify();
    }
  }

  void setFilter(String filter) {
    if (_selectedFilter == filter) return;
    _selectedFilter = filter;
    _safeNotify();
  }

  Future<bool> deleteItem(int id) async {
    try {
      await _historyDao.deleteHistoryItem(id);
      _items.removeWhere((item) => item.id == id);
      _safeNotify();
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa mục lịch sử: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> clearAllHistory() async {
    try {
      await _historyDao.deleteAllHistoryForUser(_activeUserId);
      _items.clear();
      _safeNotify();
      return true;
    } catch (e) {
      _errorMessage = 'Không thể xóa toàn bộ lịch sử: $e';
      _safeNotify();
      return false;
    }
  }

  List<HistoryDateGroup> getGroupedItems({DateTime? now}) {
    final source = filteredItems;
    if (source.isEmpty) return [];

    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final Map<String, HistoryDateGroup> groups = {};

    for (final item in source) {
      final parsed = DateTime.tryParse(item.scannedAt)?.toLocal();
      final String key;
      final String title;
      final String subtitle;

      if (parsed == null) {
        key = 'unknown_date';
        title = 'Khác';
        subtitle = '';
      } else {
        final scanDay = DateTime(parsed.year, parsed.month, parsed.day);
        final diffDays = today.difference(scanDay).inDays;
        final dd = parsed.day.toString().padLeft(2, '0');
        final mm = parsed.month.toString().padLeft(2, '0');

        key = '${parsed.year}-$mm-$dd';
        if (diffDays == 0) {
          title = 'Hôm nay';
          subtitle = '$dd tháng $mm';
        } else if (diffDays == 1) {
          title = 'Hôm qua';
          subtitle = '$dd tháng $mm';
        } else {
          title = '$dd/$mm/${parsed.year}';
          subtitle = '';
        }
      }

      final existing = groups[key];
      if (existing != null) {
        existing.items.add(item);
      } else {
        groups[key] = HistoryDateGroup(
          title: title,
          dateSubtitle: subtitle,
          items: [item],
        );
      }
    }

    return groups.values.toList();
  }
}
