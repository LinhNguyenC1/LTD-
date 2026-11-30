import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/food.dart';
import '../../../data/models/scan_history_item.dart';
import '../../widgets/pack_widget.dart';
import '../../widgets/status_badge.dart';
import '../compare/compare_select_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.onOpenFood});
  final void Function(Food) onOpenFood;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  HistoryViewModel? _localVm;
  bool _didInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;

    HistoryViewModel? providerVm;
    try {
      providerVm = context.read<HistoryViewModel?>();
    } catch (_) {
      providerVm = null;
    }

    if (providerVm == null) {
      _localVm = HistoryViewModel()..loadHistory();
    } else if (providerVm.allItems.isEmpty && !providerVm.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) providerVm?.loadHistory();
      });
    }
  }

  @override
  void dispose() {
    _localVm?.dispose();
    super.dispose();
  }

  HistoryViewModel _resolveVm(BuildContext context) {
    if (_localVm != null) return _localVm!;
    return context.watch<HistoryViewModel>();
  }

  Future<void> _confirmClearAll(BuildContext context, HistoryViewModel vm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa toàn bộ lịch sử?'),
        content: const Text(
          'Tất cả bản ghi lịch sử đánh giá lưu trên thiết bị sẽ bị xóa. Dữ liệu sản phẩm đã cache vẫn được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB23A2B),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Xác nhận xóa',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await vm.clearAllHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_localVm != null) {
      return ListenableBuilder(
        listenable: _localVm!,
        builder: (context, _) => _buildScaffold(context, _localVm!),
      );
    }
    return _buildScaffold(context, _resolveVm(context));
  }

  Widget _buildScaffold(BuildContext context, HistoryViewModel vm) {
    final groups = vm.getGroupedItems();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Lịch sử đánh giá',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 22,
                color: inkText,
              ),
            ),
            Text(
              '${vm.totalCount} sản phẩm · Lưu trên thiết bị',
              style: const TextStyle(fontSize: 12, color: subText),
            ),
          ],
        ),
        actions: [
          if (vm.totalCount > 0)
            IconButton(
              key: const Key('history_clear_all_button'),
              tooltip: 'Xóa toàn bộ lịch sử',
              onPressed: () => _confirmClearAll(context, vm),
              icon: const Icon(Icons.delete_sweep_outlined, color: subText),
            ),
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.eco_outlined, color: primaryGreen),
          ),
        ],
        backgroundColor: canvasBg,
        elevation: 0,
      ),
      body: vm.isLoading && vm.allItems.isEmpty
          ? const Center(child: CircularProgressIndicator(color: primaryGreen))
          : RefreshIndicator(
              color: primaryGreen,
              onRefresh: () => vm.loadHistory(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  // Filter Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ['Tất cả', 'Không phù hợp', 'Chưa đủ dữ liệu']
                        .map((filter) {
                      final isSelected = vm.selectedFilter == filter;
                      return ChoiceChip(
                        key: Key('history_filter_$filter'),
                        label: Text(
                          filter,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected ? Colors.white : inkText,
                          ),
                        ),
                        selected: isSelected,
                        showCheckmark: false,
                        selectedColor: primaryGreen,
                        backgroundColor: const Color(0xFFEAEFEA),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color:
                                isSelected ? primaryGreen : Colors.transparent,
                          ),
                        ),
                        onSelected: (val) {
                          if (val) vm.setFilter(filter);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Chọn một sản phẩm để xem lại kết luận và lý do theo hồ sơ.',
                    style: TextStyle(fontSize: 13, color: subText),
                  ),
                  const SizedBox(height: 20),

                  if (groups.isEmpty)
                    _buildEmptyState(vm)
                  else
                    ...groups.map((group) => _buildDateGroup(vm, group)),

                  const SizedBox(height: 8),

                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CompareSelectPage(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.compare_arrows),
                    label: const Text(
                      'Chọn 2 sản phẩm để so sánh',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      side: const BorderSide(color: cardBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.phone_android, size: 16, color: subText),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Các kết luận gắn với hồ sơ khi đánh giá. Khi đổi tiêu chí, mở lại sản phẩm để xem đánh giá theo hồ sơ hiện tại.',
                          style: TextStyle(
                            fontSize: 11,
                            color: subText,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildEmptyState(HistoryViewModel vm) {
    final bool isFiltered = vm.allItems.isNotEmpty;
    return Container(
      key: const Key('history_empty_state'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        children: [
          Icon(
            isFiltered ? Icons.filter_list_off : Icons.history_toggle_off,
            size: 48,
            color: subText,
          ),
          const SizedBox(height: 12),
          Text(
            isFiltered
                ? 'Không có sản phẩm thuộc mục "${vm.selectedFilter}"'
                : 'Chưa có lịch sử đánh giá',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: inkText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isFiltered
                ? 'Thử chuyển sang bộ lọc "Tất cả" để xem các sản phẩm đã quét trước đó.'
                : 'Hãy quét hoặc tra cứu mã vạch sản phẩm để lưu lại lịch sử đánh giá tại đây.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: subText, height: 1.4),
          ),
          if (isFiltered) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              key: const Key('history_reset_filter_button'),
              onPressed: () => vm.setFilter('Tất cả'),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: primaryGreen),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Xem tất cả',
                style: TextStyle(
                  color: primaryGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDateGroup(HistoryViewModel vm, HistoryDateGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                group.title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (group.dateSubtitle.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                group.dateSubtitle,
                style: const TextStyle(fontSize: 12, color: subText),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        ...group.items.map((item) => _buildHistoryCard(vm, item)),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildHistoryCard(HistoryViewModel vm, ScanHistoryItem item) {
    final food = item.toFood();
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: cardBorder),
      ),
      child: InkWell(
        onTap: () => widget.onOpenFood(food),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              PackWidget(food: food, small: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      food.brand,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: subText),
                    ),
                    Text(
                      food.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    StatusBadge(result: food.result),
                    const SizedBox(height: 6),
                    Text(
                      '${food.scanDate} · ${food.summaryTags}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: subText),
                    ),
                  ],
                ),
              ),
              if (item.id != null)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('history_delete_item_${item.id}'),
                      tooltip: 'Xóa mục này',
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: subText),
                      onPressed: () => vm.deleteItem(item.id!),
                    ),
                    const SizedBox(height: 8),
                    const Icon(Icons.chevron_right, color: subText, size: 20),
                  ],
                )
              else
                const Icon(Icons.chevron_right, color: subText),
            ],
          ),
        ),
      ),
    );
  }
}
