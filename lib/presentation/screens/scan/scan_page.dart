import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/rules/allergy_evaluator.dart';
import '../../../business_logic/viewmodels/auth_viewmodel.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../business_logic/viewmodels/scan_viewmodel.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/profile_labels.dart';
import '../../../core/validators/barcode_validator.dart';
import '../../../data/models/cached_product_adapter.dart';
import '../../../data/models/food.dart';
import 'lookup_error_page.dart';
import 'lookup_not_found_page.dart';

enum ScanMode { barcode, barcodeFailed, ingredientList, manualInput }

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.onOpenFood});
  final void Function(Food) onOpenFood;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin {
  ScanMode scanMode = ScanMode.barcode;
  bool flashOn = false;
  final TextEditingController barcodeController =
      TextEditingController(text: '8934567890123');
  String? _barcodeError;

  late AnimationController _animController;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _animation = Tween<double>(begin: -70.0, end: 70.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    barcodeController.dispose();
    super.dispose();
  }

  Future<void> _submitBarcode(String rawBarcode) async {
    final clean = rawBarcode.trim();
    if (clean.isEmpty) {
      setState(() {
        _barcodeError = 'Vui lòng nhập mã vạch';
      });
      if (scanMode != ScanMode.manualInput && mounted) {
        setState(() => scanMode = ScanMode.manualInput);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Camera quét trực tiếp chưa được gắn module phần cứng. Vui lòng nhập số mã vạch.',
            ),
          ),
        );
      }
      return;
    }
    if (!BarcodeValidator.isValid(clean)) {
      setState(() {
        _barcodeError = 'Mã vạch không hợp lệ (cần 8, 12 hoặc 13 chữ số)';
      });
      if (scanMode != ScanMode.manualInput && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Mã vạch không hợp lệ (cần 8, 12 hoặc 13 chữ số)')),
        );
      }
      return;
    }

    setState(() {
      _barcodeError = null;
    });

    ScanViewModel? vm;
    try {
      vm = context.read<ScanViewModel>();
    } catch (_) {
      vm = null;
    }
    vm ??= ScanViewModel();

    int? activeUserId;
    try {
      activeUserId = context.read<ProfileViewModel>().activeUserId;
    } catch (_) {
      activeUserId = null;
    }
    if (activeUserId == null) {
      try {
        activeUserId = context.read<AuthViewModel>().currentUser?.id;
      } catch (_) {
        activeUserId = null;
      }
    }

    try {
      final success = await vm.lookupBarcode(clean, activeUserId: activeUserId);
      if (!mounted) return;

      if (success && vm.scannedProduct != null) {
        try {
          context.read<HistoryViewModel>().loadHistory();
        } catch (_) {}
        widget.onOpenFood(vm.scannedProduct!.toFood(
          nutrition: vm.scannedNutrition,
          allergenViolations: vm.allergenViolations,
          nutritionViolations: vm.nutritionViolations,
        ));
      } else if (vm.isNotFound) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LookupNotFoundPage(barcode: clean),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LookupErrorPage(
              barcode: clean,
              errorMessage: vm?.errorMessage,
              onRetry: () => _submitBarcode(clean),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LookupErrorPage(
            barcode: clean,
            errorMessage: 'Lỗi tra cứu: $e',
            onRetry: () => _submitBarcode(clean),
          ),
        ),
      );
    }
  }

  void _showScanFailedPrompt() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Color(0xFFFCEAE6),
                    child: Icon(Icons.qr_code_scanner,
                        color: Color(0xFFB23A2B), size: 22),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chưa nhận diện được mã vạch',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: inkText),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Mã có thể bị mờ, lóa sáng hoặc mất bao bì',
                          style: TextStyle(fontSize: 12, color: subText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Option 1: Quét bảng thành phần OCR
              Card(
                elevation: 0,
                color: const Color(0xFFE8F2E7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: primaryGreen),
                ),
                child: ListTile(
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => scanMode = ScanMode.ingredientList);
                  },
                  leading: const Icon(Icons.document_scanner,
                      color: primaryGreen, size: 26),
                  title: const Text('Quét bảng thành phần (OCR)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: primaryGreen)),
                  subtitle: const Text(
                      'Ăn Lành sẽ đọc danh sách thành phần trực tiếp từ mặt sau bao bì',
                      style: TextStyle(fontSize: 11, color: inkText)),
                  trailing:
                      const Icon(Icons.chevron_right, color: primaryGreen),
                ),
              ),
              const SizedBox(height: 10),

              // Option 2: Nhập mã thủ công
              Card(
                elevation: 0,
                color: const Color(0xFFF4F6F3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: cardBorder),
                ),
                child: ListTile(
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => scanMode = ScanMode.manualInput);
                  },
                  leading:
                      const Icon(Icons.keyboard, color: primaryGreen, size: 26),
                  title: const Text('Nhập mã vạch thủ công',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: const Text('Gõ dãy số mã vạch in dưới đường kẻ',
                      style: TextStyle(fontSize: 11, color: subText)),
                  trailing: const Icon(Icons.chevron_right, color: subText),
                ),
              ),
              const SizedBox(height: 14),

              // Button: Thử quét lại
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  setState(() => scanMode = ScanMode.barcode);
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Thử quét lại mã vạch'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  side: const BorderSide(color: cardBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showScanHelpSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hướng dẫn tra cứu sản phẩm',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: inkText,
                ),
              ),
              SizedBox(height: 12),
              Text(
                '• Tab Nhập số: Gõ dãy 8, 12 hoặc 13 chữ số in dưới mã vạch để tra cứu trực tiếp từ Open Food Facts.',
                style: TextStyle(fontSize: 13, color: inkText, height: 1.4),
              ),
              SizedBox(height: 8),
              Text(
                '• Tab Thành phần: Hỗ trợ nhập hoặc dán trực tiếp bảng thành phần từ bao bì để kiểm tra dị ứng theo hồ sơ.',
                style: TextStyle(fontSize: 13, color: inkText, height: 1.4),
              ),
              SizedBox(height: 8),
              Text(
                '• Lưu ý thiết bị: Bản hiện tại chưa tích hợp driver camera quét tự động, dữ liệu sản phẩm đã quét được lưu đệm offline trên máy.',
                style: TextStyle(fontSize: 12, color: subText, height: 1.4),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showIngredientInputSheet() {
    final nameController = TextEditingController();
    final ingredientsController = TextEditingController();
    String? errorMsg;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kiểm tra nhanh bảng thành phần',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: inkText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Nhập hoặc dán danh sách thành phần in trên bao bì để đối chiếu dị ứng với hồ sơ của bạn.',
                      style: TextStyle(fontSize: 12, color: subText),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Tên sản phẩm',
                        hintText: 'VD: Sữa hạt óc chó',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ingredientsController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: 'Bảng thành phần',
                        hintText:
                            'VD: Nước, hạt óc chó 10%, bột sữa tách kem, đường...',
                        errorText: errorMsg,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () {
                        final rawIng = ingredientsController.text.trim();
                        if (rawIng.isEmpty) {
                          setSheetState(() {
                            errorMsg = 'Vui lòng nhập nội dung thành phần';
                          });
                          return;
                        }
                        ProfileViewModel? profileVm;
                        try {
                          profileVm = context.read<ProfileViewModel?>();
                        } catch (_) {
                          profileVm = null;
                        }
                        final allergens =
                            profileVm?.profile?.allergens ?? const <String>[];
                        final violations = AllergyEvaluator.evaluate(
                          userAllergens: allergens,
                          ingredientsText: rawIng,
                        );
                        final productName = nameController.text.trim().isNotEmpty
                            ? nameController.text.trim()
                            : 'Sản phẩm nhập thủ công';
                        final hasViolation = violations.isNotEmpty;
                        final violationLabels = violations
                            .map(ProfileLabels.allergenLabel)
                            .join(', ');
                        final food = Food(
                          id: 'manual_${DateTime.now().millisecondsSinceEpoch}',
                          brand: 'Nhập từ bao bì',
                          name: productName,
                          weight: 'Theo bao bì',
                          barcode: '',
                          tone: hasViolation ? 'brown' : 'green',
                          result: hasViolation ? Result.bad : Result.good,
                          sugar: 'Chưa có dữ liệu',
                          salt: 'Chưa có dữ liệu',
                          nova: 'Chưa có dữ liệu',
                          nutriScore: 'Chưa có dữ liệu',
                          ecoScore: 'Chưa có dữ liệu',
                          reason: hasViolation
                              ? 'Phát hiện thành phần liên quan đến $violationLabels'
                              : 'Không phát hiện chất gây dị ứng theo hồ sơ trong đoạn thành phần đã nhập.',
                          ingredients: rawIng,
                          allergenWarning: hasViolation
                              ? 'Phát hiện chất gây dị ứng: $violationLabels'
                              : 'Chưa phát hiện chất dị ứng theo hồ sơ',
                          scanDate: 'Vừa nhập',
                          summaryTags: hasViolation
                              ? 'Phát hiện dị ứng'
                              : 'Đã kiểm tra thành phần',
                        );
                        Navigator.pop(ctx);
                        widget.onOpenFood(food);
                      },
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('Đối chiếu với hồ sơ ngay'),
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryGreen,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      nameController.dispose();
      ingredientsController.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isIngredientMode = scanMode == ScanMode.ingredientList;
    final isFailed = scanMode == ScanMode.barcodeFailed;
    final isManual = scanMode == ScanMode.manualInput;
    bool isLookingUp = false;
    try {
      isLookingUp = Provider.of<ScanViewModel?>(context)?.isLoading ?? false;
    } catch (_) {
      isLookingUp = false;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Camera Quét Sản Phẩm',
          style: TextStyle(fontWeight: FontWeight.bold, color: inkText),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _showScanHelpSheet,
            tooltip: 'Hướng dẫn quét',
            icon: const Icon(Icons.help_outline, color: primaryGreen),
          )
        ],
      ),
      body: LayoutBuilder(
        builder: (context, bodyConstraints) {
          return Column(
            children: [
              // Mode Switcher Segmented Bar
              Container(
                color: canvasBg,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEBEFEA),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildModeTab(
                          label: 'Mã vạch',
                          icon: Icons.qr_code_scanner,
                          isSelected:
                              scanMode == ScanMode.barcode || isFailed,
                          onTap: () =>
                              setState(() => scanMode = ScanMode.barcode),
                        ),
                      ),
                      Expanded(
                        child: _buildModeTab(
                          label: 'Thành phần',
                          icon: Icons.document_scanner_outlined,
                          isSelected: isIngredientMode,
                          onTap: () => setState(
                              () => scanMode = ScanMode.ingredientList),
                        ),
                      ),
                      Expanded(
                        child: _buildModeTab(
                          label: 'Nhập số',
                          icon: Icons.keyboard_outlined,
                          isSelected: isManual,
                          onTap: () =>
                              setState(() => scanMode = ScanMode.manualInput),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Camera View Area or Manual Input Area
              Expanded(
                child: isManual
                    ? _buildManualInputView(isLookingUp: isLookingUp)
                    : LayoutBuilder(
                        builder: (context, camConstraints) {
                          final double vfHeight = (camConstraints.maxHeight -
                                  110)
                              .clamp(70.0, isIngredientMode ? 260.0 : 180.0);
                          final double vfWidth = (camConstraints.maxWidth - 40)
                              .clamp(160.0, isIngredientMode ? 300.0 : 280.0);
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              // Camera Viewfinder Area (offline-safe without external image fetch)
                              Container(
                                width: double.infinity,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFF28362B),
                                      Color(0xFF162019),
                                    ],
                                  ),
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.qr_code_scanner,
                                    size: 56,
                                    color: Colors.white24,
                                  ),
                                ),
                              ),
                              Container(
                                  color:
                                      Colors.black.withAlpha(flashOn ? 10 : 75)),

                              // Mode Badge Banner
                              Positioned(
                                top: camConstraints.maxHeight < 220 ? 8 : 24,
                                left: 16,
                                right: 16,
                                child: Center(
                                  child: InkWell(
                                    onTap: isFailed
                                        ? _showScanFailedPrompt
                                        : null,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: isFailed
                                            ? Colors.white
                                            : primaryGreen,
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 8,
                                            offset: Offset(0, 2),
                                          )
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isFailed
                                                ? Icons.warning_amber_rounded
                                                : isIngredientMode
                                                    ? Icons.description_outlined
                                                    : Icons.center_focus_weak,
                                            size: 16,
                                            color: isFailed
                                                ? Colors.red
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              isFailed
                                                  ? 'Không quét được ➔ Bấm chọn cách khác'
                                                  : isIngredientMode
                                                      ? 'Đưa bảng thành phần vào khung OCR'
                                                      : 'Đưa mã vạch vào khung',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isFailed
                                                    ? Colors.red
                                                    : Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Viewfinder Frame Overlay
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: vfWidth,
                                height: vfHeight,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color:
                                        isFailed ? Colors.red : Colors.white,
                                    width: 2.5,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(18),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Animated Scanner Laser Line
                                      AnimatedBuilder(
                                        animation: _animation,
                                        builder: (context, child) {
                                          final double maxLaserOffset =
                                              (vfHeight * 0.36)
                                                  .clamp(12.0, 70.0);
                                          final double dy = (_animation.value /
                                                  70.0) *
                                              maxLaserOffset;
                                          return Transform.translate(
                                            offset: Offset(0, dy),
                                            child: Container(
                                              height: 2,
                                              width: double.infinity,
                                              decoration: BoxDecoration(
                                                color: isFailed
                                                    ? Colors.red
                                                    : primaryGreen,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: isFailed
                                                        ? Colors.red
                                                        : primaryGreen,
                                                    blurRadius: 6,
                                                    spreadRadius: 1,
                                                  )
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Camera Bottom Controls
                              Positioned(
                                bottom: camConstraints.maxHeight < 220 ? 8 : 24,
                                left: 12,
                                right: 12,
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            setState(() => flashOn = !flashOn);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                duration: Duration(seconds: 2),
                                                content: Text(
                                                  'Chưa gắn module camera phần cứng để bật đèn flash thật.',
                                                ),
                                              ),
                                            );
                                          },
                                          icon: Icon(
                                              flashOn
                                                  ? Icons.flashlight_on
                                                  : Icons.flashlight_off,
                                              size: 18),
                                          label: Text(
                                              flashOn ? 'Tắt đèn' : 'Bật đèn'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF233B2B),
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        ElevatedButton.icon(
                                          onPressed: () {
                                            if (isFailed) {
                                              _showScanFailedPrompt();
                                            } else {
                                              setState(() {
                                                scanMode =
                                                    ScanMode.barcodeFailed;
                                              });
                                              _showScanFailedPrompt();
                                            }
                                          },
                                          icon: const Icon(Icons.help_outline,
                                              size: 18),
                                          label: const Text('Lỗi quét?'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF8B2B24),
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),

              // Bottom Controls & Simulation Panel
              if (!isManual)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: bodyConstraints.maxHeight * 0.48,
                  ),
                  child: SingleChildScrollView(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      color: canvasBg,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isManual
                                ? 'Nhập dãy số mã vạch'
                                : isIngredientMode
                                    ? 'Giữ bảng thành phần rõ và đủ sáng'
                                    : 'Giữ mã vạch rõ và đủ sáng',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isManual
                                ? 'Hệ thống sẽ tra cứu thông tin sản phẩm trực tiếp từ số mã vạch.'
                                : isIngredientMode
                                    ? 'Ăn Lành sẽ tự động trích xuất thành phần từ ảnh camera.'
                                    : 'Ăn Lành sẽ đối chiếu mã với Open Food Facts để trả về kết quả.',
                            style:
                                const TextStyle(fontSize: 12, color: subText),
                          ),
                          const SizedBox(height: 10),
                          const Row(
                            children: [
                              Icon(Icons.shield_outlined,
                                  size: 16, color: primaryGreen),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Không lưu ảnh từ camera. Nguồn tra cứu: Open Food Facts.',
                                  style:
                                      TextStyle(fontSize: 11, color: subText),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Action Controls
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('scan_preview_sample_button'),
                              onPressed: isLookingUp
                                  ? null
                                  : isIngredientMode
                                      ? _showIngredientInputSheet
                                      : () => _submitBarcode(
                                          barcodeController.text.trim()),
                              icon: isLookingUp && !isIngredientMode
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      isIngredientMode
                                          ? Icons.edit_note
                                          : Icons.check_circle_outline,
                                      size: 18,
                                    ),
                              label: Text(
                                isIngredientMode
                                    ? 'Nhập thành phần'
                                    : isLookingUp
                                        ? 'Đang tra cứu...'
                                        : 'Tra cứu mã vạch',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: primaryGreen,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          )
                        ],
                      ),
                    ),
                  ),
                )
            ],
          );
        },
      ),
    );
  }

  Widget _buildModeTab({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  const BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  )
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? primaryGreen : subText,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? primaryGreen : subText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManualInputView({bool isLookingUp = false}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Color(0xFFE8F2E7),
                child: Icon(Icons.keyboard_outlined,
                    color: primaryGreen, size: 26),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tra cứu theo số mã vạch',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: inkText)),
                    Text('Nhập dãy số Barcode in trên nhãn sản phẩm',
                        style: TextStyle(fontSize: 12, color: subText)),
                  ],
                ),
              )
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('scan_barcode_input_field'),
            controller: barcodeController,
            keyboardType: TextInputType.number,
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 2),
            decoration: InputDecoration(
              labelText: 'Số mã vạch (EAN / UPC)',
              hintText: 'Ví dụ: 8934567890123',
              errorText: _barcodeError,
              prefixIcon: const Icon(Icons.qr_code, color: primaryGreen),
              filled: true,
              fillColor: const Color(0xFFF4F6F3),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: primaryGreen, width: 2),
              ),
            ),
            onSubmitted: (val) => _submitBarcode(val),
            onChanged: (_) {
              if (_barcodeError != null) {
                setState(() => _barcodeError = null);
              }
            },
          ),
          const SizedBox(height: 16),

          // Submit Button
          FilledButton.icon(
            key: const Key('scan_manual_submit_button'),
            onPressed:
                isLookingUp ? null : () => _submitBarcode(barcodeController.text),
            icon: isLookingUp
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.search, size: 20),
            label: Text(
              isLookingUp ? 'Đang tra cứu...' : 'Tra cứu ngay',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: primaryGreen,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Preset Product Chips
          const Text('Hoặc chọn nhanh mã sản phẩm mẫu:',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: inkText)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                key: const Key('chip_simulation_coca'),
                avatar: const Icon(Icons.local_drink, size: 16, color: primaryGreen),
                label: const Text('Coca-Cola (5449000000996)',
                    style: TextStyle(fontSize: 12)),
                onPressed: isLookingUp
                    ? null
                    : () {
                        setState(() {
                          barcodeController.text = '5449000000996';
                        });
                        _submitBarcode('5449000000996');
                      },
              ),
              ActionChip(
                key: const Key('chip_simulation_nutella'),
                avatar: const Icon(Icons.cookie_outlined, size: 16, color: primaryGreen),
                label: const Text('Nutella (3017620422003)',
                    style: TextStyle(fontSize: 12)),
                onPressed: isLookingUp
                    ? null
                    : () {
                        setState(() {
                          barcodeController.text = '3017620422003';
                        });
                        _submitBarcode('3017620422003');
                      },
              ),
              ActionChip(
                key: const Key('chip_simulation_cacao'),
                avatar: const Icon(Icons.bakery_dining_outlined, size: 16, color: primaryGreen),
                label: const Text('Bánh cacao (8934567890123)',
                    style: TextStyle(fontSize: 12)),
                onPressed: isLookingUp
                    ? null
                    : () {
                        setState(() {
                          barcodeController.text = '8934567890123';
                        });
                        _submitBarcode('8934567890123');
                      },
              ),
              ActionChip(
                key: const Key('chip_simulation_original'),
                avatar: const Icon(Icons.grass, size: 16, color: primaryGreen),
                label: const Text('Bánh nguyên bản (8934567890456)',
                    style: TextStyle(fontSize: 12)),
                onPressed: isLookingUp
                    ? null
                    : () {
                        setState(() {
                          barcodeController.text = '8934567890456';
                        });
                        _submitBarcode('8934567890456');
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
