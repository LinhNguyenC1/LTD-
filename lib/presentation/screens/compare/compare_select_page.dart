import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/food.dart';
import '../../widgets/pack_widget.dart';
import '../../widgets/status_badge.dart';
import 'compare_table_page.dart';

class CompareSelectPage extends StatefulWidget {
  const CompareSelectPage({
    super.key,
    this.initialFoodA,
    this.initialFoodB,
    this.availableFoods,
  });

  final Food? initialFoodA;
  final Food? initialFoodB;
  final List<Food>? availableFoods;

  @override
  State<CompareSelectPage> createState() => _CompareSelectPageState();
}

class _CompareSelectPageState extends State<CompareSelectPage> {
  late List<Food> _foods;
  late List<Food> selectedFoods;
  bool _initialized = false;

  String _foodKey(Food food) {
    if (food.barcode.trim().isNotEmpty) return food.barcode.trim();
    return food.id.trim();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final Map<String, Food> uniqueFoods = {};

    void addUnique(Food f) {
      final k = _foodKey(f);
      uniqueFoods.putIfAbsent(k, () => f);
    }

    if (widget.initialFoodA != null) addUnique(widget.initialFoodA!);
    if (widget.initialFoodB != null) addUnique(widget.initialFoodB!);

    if (widget.availableFoods != null) {
      for (final f in widget.availableFoods!) {
        addUnique(f);
      }
    } else {
      try {
        final historyVm = Provider.of<HistoryViewModel?>(context, listen: false);
        if (historyVm != null) {
          for (final item in historyVm.allItems) {
            addUnique(item.toFood());
          }
        }
      } catch (_) {}

      if (uniqueFoods.length < 2) {
        for (final f in mockFoods) {
          addUnique(f);
        }
      }
    }

    _foods = uniqueFoods.values.toList();

    selectedFoods = [];
    if (widget.initialFoodA != null) {
      selectedFoods.add(widget.initialFoodA!);
    }
    if (widget.initialFoodB != null &&
        _foodKey(widget.initialFoodB!) !=
            (selectedFoods.isNotEmpty ? _foodKey(selectedFoods.first) : '')) {
      selectedFoods.add(widget.initialFoodB!);
    }

    for (final f in _foods) {
      if (selectedFoods.length >= 2) break;
      final alreadyIn =
          selectedFoods.any((s) => _foodKey(s) == _foodKey(f));
      if (!alreadyIn) {
        selectedFoods.add(f);
      }
    }
  }

  void toggleSelection(Food food) {
    setState(() {
      final key = _foodKey(food);
      final existingIdx =
          selectedFoods.indexWhere((s) => _foodKey(s) == key);

      if (existingIdx != -1) {
        if (selectedFoods.length > 1) {
          selectedFoods.removeAt(existingIdx);
        }
      } else {
        if (selectedFoods.length < 2) {
          selectedFoods.add(food);
        } else {
          selectedFoods.removeAt(0);
          selectedFoods.add(food);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool canCompare = selectedFoods.length == 2;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chọn sản phẩm',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: inkText,
              ),
            ),
            Text(
              'So sánh từ các sản phẩm đã quét',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: subText),
            ),
          ],
        ),
        backgroundColor: canvasBg,
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Count Banner
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F2E7),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: primaryGreen,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Đã chọn ${selectedFoods.length}/2 sản phẩm.\nMuốn đổi, hãy chọn hoặc bỏ chọn sản phẩm.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: inkText,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        'Sản phẩm đã quét',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_foods.length} sản phẩm',
                      style: const TextStyle(fontSize: 12, color: subText),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                ..._foods.map((food) {
                  final key = _foodKey(food);
                  final isSelected =
                      selectedFoods.any((s) => _foodKey(s) == key);

                  return Card(
                    elevation: 0,
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: isSelected ? primaryGreen : cardBorder,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      onTap: () => toggleSelection(food),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            PackWidget(food: food, small: true),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    food.brand,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: subText,
                                    ),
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
                                  const SizedBox(height: 4),
                                  StatusBadge(result: food.result),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${food.scanDate} · ${food.summaryTags}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: subText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              isSelected
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: isSelected ? primaryGreen : subText,
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

                const SizedBox(height: 10),
                const Text(
                  'Chọn đúng hai sản phẩm để bật nút so sánh. Sản phẩm thiếu dữ liệu vẫn có thể đối chiếu nhưng không được suy ra phù hợp.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: subText, height: 1.4),
                ),
              ],
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.all(20),
            color: canvasBg,
            child: FilledButton.icon(
              onPressed: canCompare
                  ? () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CompareTablePage(
                            foodA: selectedFoods[0],
                            foodB: selectedFoods[1],
                          ),
                        ),
                      );
                    }
                  : null,
              icon: const Icon(Icons.compare_arrows),
              label: const Text(
                'So sánh 2 sản phẩm',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: primaryGreen,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
