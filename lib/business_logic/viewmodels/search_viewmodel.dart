import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/cached_product.dart';
import '../../data/models/cached_product_adapter.dart';
import '../../data/models/food.dart';
import '../../data/models/product_nutrition.dart';
import '../../data/models/user_profile.dart';
import '../../data/remote/open_food_facts_api.dart';
import '../../data/repositories/product_repository.dart';
import '../rules/allergy_evaluator.dart';
import '../rules/nutrition_evaluator.dart';

class SearchViewModel extends ChangeNotifier {
  final ProductRepository _productRepository;
  Timer? _debounceTimer;

  List<CachedProduct> _allResults = [];
  List<CachedProduct> _filteredResults = [];
  List<OffSearchItem> _onlineResults = [];
  bool _isSearching = false;
  bool _isSearchingOnline = false;
  bool _hasSearchedOnline = false;
  String _searchQuery = '';
  String _selectedFilter = 'all'; // 'all', 'name', 'barcode', 'brand'
  String? _errorMessage;
  String? _onlineErrorMessage;

  SearchViewModel({ProductRepository? productRepository})
      : _productRepository = productRepository ?? ProductRepository();

  List<CachedProduct> get searchResults => _filteredResults;
  List<OffSearchItem> get onlineResults => _onlineResults;
  bool get isSearching => _isSearching;
  bool get isSearchingOnline => _isSearchingOnline;
  bool get hasSearchedOnline => _hasSearchedOnline;
  String get searchQuery => _searchQuery;
  String get selectedFilter => _selectedFilter;
  String? get errorMessage => _errorMessage;
  String? get onlineErrorMessage => _onlineErrorMessage;
  int get totalCount => _filteredResults.length;
  bool get isEmpty => _filteredResults.isEmpty && !_isSearching;

  Future<void> search(String query) async {
    _debounceTimer?.cancel();
    _searchQuery = query;
    _isSearching = true;
    _errorMessage = null;
    _onlineResults = [];
    _onlineErrorMessage = null;
    _hasSearchedOnline = false;
    notifyListeners();

    try {
      final results = await _productRepository.searchProducts(query);
      if (query != _searchQuery) return;
      _allResults = results;
      _applyFilter();
    } catch (e) {
      if (query != _searchQuery) return;
      _errorMessage = 'Lỗi tìm kiếm: $e';
      _filteredResults = [];
    } finally {
      if (query == _searchQuery) {
        _isSearching = false;
        notifyListeners();
      }
    }
  }

  void searchDebounced(String query,
      {Duration duration = const Duration(milliseconds: 300)}) {
    _debounceTimer?.cancel();
    _searchQuery = query;
    _debounceTimer = Timer(duration, () {
      search(query);
    });
  }

  void filterBy(String filter) {
    if (_selectedFilter == filter) return;
    _selectedFilter = filter;
    _applyFilter();
    notifyListeners();
  }

  void clearSearch() {
    _debounceTimer?.cancel();
    _searchQuery = '';
    _errorMessage = null;
    _onlineResults = [];
    _onlineErrorMessage = null;
    _hasSearchedOnline = false;
    search('');
  }

  Future<void> searchOnline() async {
    final query = _searchQuery.trim();
    if (query.isEmpty) return;

    _isSearchingOnline = true;
    _onlineErrorMessage = null;
    notifyListeners();

    try {
      final result = await _productRepository.searchOnlineProducts(query);
      if (query != _searchQuery.trim()) return;
      final localBarcodes = _allResults
          .map((p) => p.barcode?.trim())
          .whereType<String>()
          .toSet();
      _onlineResults = result.items
          .where((item) => !localBarcodes.contains(item.product.barcode?.trim()))
          .toList();
      _onlineErrorMessage = result.errorMessage;
      _hasSearchedOnline = true;
    } catch (e) {
      if (query != _searchQuery.trim()) return;
      _onlineResults = [];
      _onlineErrorMessage = 'Không thể tìm kiếm trực tuyến: $e';
      _hasSearchedOnline = true;
    } finally {
      if (query == _searchQuery.trim()) {
        _isSearchingOnline = false;
        notifyListeners();
      }
    }
  }

  Future<Food> buildEvaluatedFoodFromOnline(
    OffSearchItem item, {
    UserProfile? profile,
  }) async {
    CachedProduct product = item.product;
    ProductNutrition? nutrition = item.nutrition;
    try {
      product = await _productRepository.saveProductWithNutrition(
        product: item.product,
        nutritionData: item.nutrition?.nutritionData,
      );
    } catch (_) {}

    final userAllergens = profile?.allergens ?? const <String>[];
    final userTargets = profile?.nutritionTargets ?? const <String, double>{};

    final allergenViolations = AllergyEvaluator.evaluate(
      userAllergens: userAllergens,
      ingredientsText: product.ingredientsText,
      allergensTags: product.allergensTags,
    );

    final nutritionViolations = nutrition != null
        ? NutritionEvaluator.evaluate(
            targets: userTargets,
            actualData: nutrition.nutritionData,
          )
        : const <String>[];

    return product.toFood(
      nutrition: nutrition,
      allergenViolations: allergenViolations,
      nutritionViolations: nutritionViolations,
    );
  }

  Future<Food> buildEvaluatedFood(
    CachedProduct product, {
    UserProfile? profile,
  }) async {
    ProductNutrition? nutrition;
    if (product.id != null) {
      try {
        nutrition =
            await _productRepository.getNutritionByProductId(product.id!);
      } catch (_) {
        nutrition = null;
      }
    }

    final userAllergens = profile?.allergens ?? const <String>[];
    final userTargets = profile?.nutritionTargets ?? const <String, double>{};

    final allergenViolations = AllergyEvaluator.evaluate(
      userAllergens: userAllergens,
      ingredientsText: product.ingredientsText,
      allergensTags: product.allergensTags,
    );

    final nutritionViolations = nutrition != null
        ? NutritionEvaluator.evaluate(
            targets: userTargets,
            actualData: nutrition.nutritionData,
          )
        : const <String>[];

    return product.toFood(
      nutrition: nutrition,
      allergenViolations: allergenViolations,
      nutritionViolations: nutritionViolations,
    );
  }

  void _applyFilter() {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) {
      _filteredResults = List.from(_allResults);
      return;
    }

    switch (_selectedFilter) {
      case 'name':
        _filteredResults = _allResults
            .where((p) => p.productName.toLowerCase().contains(q))
            .toList();
        break;
      case 'barcode':
        _filteredResults = _allResults
            .where((p) => (p.barcode ?? '').toLowerCase().contains(q))
            .toList();
        break;
      case 'brand':
        _filteredResults = _allResults
            .where((p) => (p.brand ?? '').toLowerCase().contains(q))
            .toList();
        break;
      case 'all':
      default:
        _filteredResults = _allResults.where((p) {
          final matchName = p.productName.toLowerCase().contains(q);
          final matchBrand = (p.brand ?? '').toLowerCase().contains(q);
          final matchBarcode = (p.barcode ?? '').toLowerCase().contains(q);
          return matchName || matchBrand || matchBarcode;
        }).toList();
        break;
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}
