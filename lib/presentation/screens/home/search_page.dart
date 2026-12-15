import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../business_logic/viewmodels/search_viewmodel.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/cached_product.dart';
import '../../../data/models/cached_product_adapter.dart';
import '../../../data/remote/open_food_facts_api.dart';
import '../../widgets/pack_widget.dart';
import '../product/detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vm = context.read<SearchViewModel>();
      _searchController.text = vm.searchQuery;
      if (vm.searchResults.isEmpty && !vm.isSearching) {
        vm.search('');
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openProductDetail(
    BuildContext context,
    SearchViewModel searchVm,
    CachedProduct product,
  ) async {
    ProfileViewModel? profileVm;
    try {
      profileVm = context.read<ProfileViewModel?>();
    } catch (_) {
      profileVm = null;
    }

    final evaluatedFood = await searchVm.buildEvaluatedFood(
      product,
      profile: profileVm?.profile,
    );
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(food: evaluatedFood),
      ),
    );
  }

  Future<void> _openOnlineProductDetail(
    BuildContext context,
    SearchViewModel searchVm,
    OffSearchItem item,
  ) async {
    ProfileViewModel? profileVm;
    try {
      profileVm = context.read<ProfileViewModel?>();
    } catch (_) {
      profileVm = null;
    }

    final evaluatedFood = await searchVm.buildEvaluatedFoodFromOnline(
      item,
      profile: profileVm?.profile,
    );
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(food: evaluatedFood),
      ),
    );
  }

  Widget _buildOnlineSearchSection(
    BuildContext context,
    SearchViewModel searchVm,
  ) {
    final query = _searchController.text.trim();
    if (query.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const Key('search_online_button'),
          onPressed:
              searchVm.isSearchingOnline ? null : () => searchVm.searchOnline(),
          icon: searchVm.isSearchingOnline
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: primaryGreen,
                  ),
                )
              : const Icon(Icons.cloud_outlined, color: primaryGreen),
          label: Text(
            searchVm.isSearchingOnline
                ? 'Đang tìm trên Open Food Facts...'
                : 'Tìm "$query" trên Open Food Facts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: primaryGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: primaryGreen),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        if (searchVm.onlineErrorMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFCEAE6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              searchVm.onlineErrorMessage!,
              style: const TextStyle(fontSize: 12, color: Color(0xFFB23A2B)),
            ),
          ),
        ],
        if (searchVm.hasSearchedOnline &&
            searchVm.onlineErrorMessage == null &&
            searchVm.onlineResults.isEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            'Không tìm thấy thêm sản phẩm trên Open Food Facts.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: subText),
          ),
        ],
        if (searchVm.onlineResults.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Kết quả từ Open Food Facts (${searchVm.onlineResults.length})',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: inkText,
            ),
          ),
          const SizedBox(height: 8),
          ...searchVm.onlineResults.map((item) {
            final product = item.product;
            final food = product.toFood(nutrition: item.nutrition);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _openOnlineProductDetail(context, searchVm, item),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cardBorder),
                  ),
                  child: Row(
                    children: [
                      PackWidget(food: food, small: true),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (product.brand != null &&
                                product.brand!.isNotEmpty)
                              Text(
                                product.brand!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: subText,
                                ),
                              ),
                            Text(
                              product.productName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: inkText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (product.barcode != null &&
                                product.barcode!.isNotEmpty)
                              Text(
                                product.barcode!,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: subText,
                                  fontFamily: 'monospace',
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: subText),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchVm = context.watch<SearchViewModel>();

    const filters = [
      ('all', 'Tất cả', Key('filter_chip_all')),
      ('name', 'Tên sản phẩm', Key('filter_chip_name')),
      ('barcode', 'Mã vạch', Key('filter_chip_barcode')),
      ('brand', 'Thương hiệu', Key('filter_chip_brand')),
    ];

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: inkText),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: TextField(
          key: const Key('search_input_field'),
          controller: _searchController,
          autofocus: false,
          decoration: InputDecoration(
            hintText: 'Tìm kiếm sản phẩm, mã vạch...',
            hintStyle: const TextStyle(color: subText, fontSize: 15),
            border: InputBorder.none,
            prefixIcon: const Icon(Icons.search, color: primaryGreen),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    key: const Key('search_clear_button'),
                    icon: const Icon(Icons.close, color: subText),
                    onPressed: () {
                      _searchController.clear();
                      searchVm.clearSearch();
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (val) {
            setState(() {});
            searchVm.searchDebounced(val);
          },
          onSubmitted: (val) {
            searchVm.search(val);
          },
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Filter Chips Row
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filters.map((f) {
                  final isSelected = searchVm.selectedFilter == f.$1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: f.$3,
                      label: Text(
                        f.$2,
                        style: TextStyle(
                          color: isSelected ? Colors.white : inkText,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: primaryGreen,
                      backgroundColor: const Color(0xFFF0F4F1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected ? primaryGreen : Colors.transparent,
                        ),
                      ),
                      showCheckmark: false,
                      onSelected: (selected) {
                        if (selected) {
                          searchVm.filterBy(f.$1);
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: cardBorder),

          // Total Count Header
          if (!searchVm.isSearching && !searchVm.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                '${searchVm.totalCount} sản phẩm tìm thấy',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: subText,
                ),
              ),
            ),

          // Content Zone
          Expanded(
            child: searchVm.isSearching
                ? const Center(
                    child: CircularProgressIndicator(color: primaryGreen),
                  )
                : searchVm.isEmpty
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.search_off_rounded,
                              size: 64,
                              color: subText,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Không tìm thấy sản phẩm phù hợp',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: inkText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Thử kiểm tra lại tên, mã vạch hoặc đổi bộ lọc',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 14, color: subText),
                            ),
                            const SizedBox(height: 20),
                            OutlinedButton.icon(
                              key: const Key('search_reset_button'),
                              icon: const Icon(Icons.refresh, color: primaryGreen),
                              label: const Text(
                                'Xem tất cả sản phẩm',
                                style: TextStyle(
                                  color: primaryGreen,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: primaryGreen),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () {
                                _searchController.clear();
                                searchVm.filterBy('all');
                                searchVm.clearSearch();
                                setState(() {});
                              },
                            ),
                            _buildOnlineSearchSection(context, searchVm),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: searchVm.searchResults.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          if (index == searchVm.searchResults.length) {
                            return _buildOnlineSearchSection(context, searchVm);
                          }
                          final product = searchVm.searchResults[index];
                          final food = product.toFood();

                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _openProductDetail(
                              context,
                              searchVm,
                              product,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: cardBorder),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x08000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  // Pack Widget Preview
                                  PackWidget(food: food, small: true),
                                  const SizedBox(width: 14),

                                  // Product Info
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (product.brand != null &&
                                            product.brand!.isNotEmpty)
                                          Text(
                                            product.brand!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: subText,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        Text(
                                          product.productName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: inkText,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (product.barcode != null &&
                                                product.barcode!.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFF0F4F1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  product.barcode!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: inkText,
                                                    fontFamily: 'monospace',
                                                  ),
                                                ),
                                              ),
                                            if (product.nutriscoreGrade != null)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFE4F1E5),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Nutri-Score ${product.nutriscoreGrade!.toUpperCase()}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: primaryGreen,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  const Icon(
                                    Icons.chevron_right,
                                    color: subText,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
