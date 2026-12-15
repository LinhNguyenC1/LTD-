import 'dart:async';
import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../business_logic/viewmodels/auth_viewmodel.dart';
import '../../../business_logic/viewmodels/history_viewmodel.dart';
import '../../../business_logic/viewmodels/profile_viewmodel.dart';
import '../../../business_logic/viewmodels/scan_viewmodel.dart';
import '../../../core/services/ai_service.dart';
import '../../../core/services/native_camera_service.dart';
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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  ScanMode scanMode = ScanMode.barcode;
  bool flashOn = false;
  final TextEditingController barcodeController = TextEditingController();
  String? _barcodeError;

  late AnimationController _animController;
  late Animation<double> _animation;

  NativeCameraInfo? _cameraInfo;
  bool _isStartingCamera = false;
  bool _permissionDenied = false;
  bool _openedSettingsForPermission = false;
  String? _cameraError;
  bool _isHandlingAutoScan = false;
  bool _isCapturingOcr = false;
  bool _isPickingGallery = false;
  int _cameraGeneration = 0;
  StreamSubscription<String>? _barcodeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _animation = Tween<double>(begin: -70.0, end: 70.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    if (NativeCameraService.isSupported && scanMode != ScanMode.manualInput) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initCamera();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!NativeCameraService.isSupported) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed) {
      if (mounted && scanMode != ScanMode.manualInput) {
        if (!_permissionDenied || _openedSettingsForPermission) {
          _openedSettingsForPermission = false;
          _initCamera();
        }
      }
    }
  }

  Future<void> _initCamera() async {
    if (!NativeCameraService.isSupported || _isStartingCamera) return;
    final gen = ++_cameraGeneration;
    setState(() {
      _isStartingCamera = true;
      _cameraError = null;
      _permissionDenied = false;
      _openedSettingsForPermission = false;
    });

    try {
      final info = await NativeCameraService.startCamera();
      if (!mounted ||
          gen != _cameraGeneration ||
          scanMode == ScanMode.manualInput) {
        await NativeCameraService.stopCamera();
        return;
      }
      await _barcodeSub?.cancel();
      _barcodeSub = NativeCameraService.barcodeStream.listen(_onBarcodeDetected);
      await NativeCameraService.setBarcodeScanningEnabled(
        scanMode == ScanMode.barcode,
      );
      if (!mounted || gen != _cameraGeneration) return;
      setState(() {
        _cameraInfo = info;
        _isStartingCamera = false;
        _cameraError = null;
        _permissionDenied = false;
        flashOn = false;
      });
    } on PlatformException catch (e) {
      if (!mounted || gen != _cameraGeneration) return;
      setState(() {
        _cameraInfo = null;
        _isStartingCamera = false;
        _permissionDenied = e.code == 'PERMISSION_DENIED';
        _cameraError =
            e.message ?? 'Không thể mở camera trên thiết bị này.';
      });
    } catch (e) {
      if (!mounted || gen != _cameraGeneration) return;
      setState(() {
        _cameraInfo = null;
        _isStartingCamera = false;
        _cameraError = 'Lỗi khởi tạo camera: $e';
      });
    }
  }

  Future<void> _stopCamera() async {
    ++_cameraGeneration;
    await _barcodeSub?.cancel();
    _barcodeSub = null;
    if (_cameraInfo == null && !_isStartingCamera) {
      return;
    }
    if (mounted) {
      setState(() {
        _cameraInfo = null;
        _isStartingCamera = false;
        flashOn = false;
      });
    }
    await NativeCameraService.stopCamera();
  }

  Future<void> _onBarcodeDetected(String code) async {
    if (!mounted) return;
    if (scanMode != ScanMode.barcode ||
        _isHandlingAutoScan ||
        _isPickingGallery ||
        _isCapturingOcr ||
        _readScanViewModel().isLoading) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (!BarcodeValidator.isValid(code)) return;

    _isHandlingAutoScan = true;
    try {
      HapticFeedback.mediumImpact();
      setState(() {
        barcodeController.text = code;
        _barcodeError = null;
      });
      await _submitBarcode(code);
    } finally {
      _isHandlingAutoScan = false;
    }
  }

  void _switchMode(ScanMode nextMode) {
    final wasManual = scanMode == ScanMode.manualInput;
    final willBeManual = nextMode == ScanMode.manualInput;
    setState(() {
      scanMode = nextMode;
    });
    if (!NativeCameraService.isSupported) return;
    if (willBeManual) {
      _stopCamera();
    } else if (wasManual || _cameraInfo == null) {
      _initCamera();
    } else {
      NativeCameraService.setBarcodeScanningEnabled(
        nextMode == ScanMode.barcode,
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _barcodeSub?.cancel();
    NativeCameraService.stopCamera();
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
        _switchMode(ScanMode.manualInput);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vui lòng nhập hoặc quét mã vạch sản phẩm.'),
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

    final vm = _readScanViewModel();
    final activeUserId = _readActiveUserId();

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
            builder: (_) => LookupNotFoundPage(
              barcode: clean,
              onUseOcr: () => _switchMode(ScanMode.ingredientList),
            ),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LookupErrorPage(
              barcode: clean,
              errorMessage: vm.errorMessage,
              onRetry: () => _submitBarcode(clean),
              onUseOcr: () => _switchMode(ScanMode.ingredientList),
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
            onUseOcr: () => _switchMode(ScanMode.ingredientList),
          ),
        ),
      );
    }
  }

  ScanViewModel _readScanViewModel() {
    try {
      return context.read<ScanViewModel>();
    } catch (_) {
      return ScanViewModel();
    }
  }

  int? _readActiveUserId() {
    try {
      final id = context.read<ProfileViewModel>().activeUserId;
      if (id != null) return id;
    } catch (_) {}
    try {
      return context.read<AuthViewModel>().currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _buildNutritionMap({
    double? sugarVal,
    double? saltVal,
    double? caloriesVal,
    double? proteinVal,
    double? fatVal,
    double? fiberVal,
  }) {
    final Map<String, dynamic> map = {};
    if (sugarVal != null) map['sugars'] = sugarVal;
    if (saltVal != null) {
      map['salt'] = saltVal;
      map['sodium'] = saltVal;
    }
    if (caloriesVal != null) map['calories'] = caloriesVal;
    if (proteinVal != null) map['protein_min'] = proteinVal;
    if (fatVal != null) map['total_fat'] = fatVal;
    if (fiberVal != null) map['fiber'] = fiberVal;
    return map;
  }

  Future<void> _saveAndOpenLabelFood({
    required String productName,
    String brand = 'Quét OCR nhãn',
    String? ingredientsText,
    String? servingSize,
    Map<String, dynamic>? nutritionData,
    String? imageUrl,
  }) async {
    final vm = _readScanViewModel();
    final activeUserId = _readActiveUserId();
    final food = await vm.evaluateAndSaveLabel(
      productName: productName,
      brand: brand,
      ingredientsText: ingredientsText,
      servingSize: servingSize,
      nutritionData: nutritionData,
      imageUrl: imageUrl,
      activeUserId: activeUserId,
    );
    if (!mounted) return;
    try {
      context.read<HistoryViewModel>().loadHistory();
    } catch (_) {}
    widget.onOpenFood(food);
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
                    _switchMode(ScanMode.ingredientList);
                  },
                  leading: const Icon(Icons.document_scanner,
                      color: primaryGreen, size: 26),
                  title: const Text('Quét bảng thành phần (OCR)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: primaryGreen)),
                  subtitle: const Text(
                      'Chụp nhãn thành phần và dinh dưỡng thay mã vạch, rồi lưu lịch sử như quét mã',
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
                    _switchMode(ScanMode.manualInput);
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
                  _switchMode(ScanMode.barcode);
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
                '• Tab Mã vạch: Hướng camera vào mã vạch EAN-8, UPC-A hoặc EAN-13 để tự động nhận diện, hoặc chọn ảnh có sẵn từ thư viện.',
                style: TextStyle(fontSize: 13, color: inkText, height: 1.4),
              ),
              SizedBox(height: 8),
              Text(
                '• Tab Thành phần: Chụp hoặc chọn ảnh bảng thành phần và bảng dinh dưỡng, hoặc nhập tay để đối chiếu dị ứng và đường, muối theo hồ sơ.',
                style: TextStyle(fontSize: 13, color: inkText, height: 1.4),
              ),
              SizedBox(height: 8),
              Text(
                '• Tab Nhập số: Gõ dãy số mã vạch hoặc chọn nhanh sản phẩm mẫu khi mã bị mờ hoặc lóa sáng.',
                style: TextStyle(fontSize: 12, color: subText, height: 1.4),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _captureAndOpenIngredients() async {
    if (_isCapturingOcr) return;
    if (!NativeCameraService.isSupported || _cameraInfo == null) {
      _showIngredientInputSheet();
      return;
    }

    setState(() => _isCapturingOcr = true);
    String? imagePath;
    try {
      imagePath = await NativeCameraService.capturePhoto();
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _isCapturingOcr = false);
      }
    }
    if (!mounted) return;
    await _processOcrFromImagePath(imagePath);
  }

  Future<String?> _pickImageFromGallery() async {
    if (_isPickingGallery || _isCapturingOcr || _readScanViewModel().isLoading) {
      return null;
    }
    if (!NativeCameraService.isGallerySupported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Chọn ảnh từ thư viện hiện chỉ hỗ trợ trên điện thoại Android.',
            ),
          ),
        );
      }
      return null;
    }

    setState(() => _isPickingGallery = true);
    try {
      return await NativeCameraService.pickGalleryImage();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message ?? 'Không thể đọc ảnh từ thư viện.'),
          ),
        );
      }
      return null;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể mở thư viện ảnh lúc này.'),
          ),
        );
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _isPickingGallery = false);
      }
    }
  }

  Future<void> _pickGalleryAndScanBarcode() async {
    final imagePath = await _pickImageFromGallery();
    if (imagePath == null || !mounted) return;

    setState(() => _isPickingGallery = true);
    String? decoded;
    try {
      decoded = await NativeCameraService.decodeBarcodeFromImage(imagePath);
    } catch (_) {
      decoded = null;
    } finally {
      if (mounted) {
        setState(() => _isPickingGallery = false);
      }
    }
    if (!mounted) return;

    if (decoded != null && BarcodeValidator.isValid(decoded)) {
      HapticFeedback.mediumImpact();
      setState(() {
        barcodeController.text = decoded!;
        _barcodeError = null;
      });
      await _submitBarcode(decoded);
      return;
    }

    _showGalleryNoBarcodeSheet(imagePath);
  }

  Future<void> _pickGalleryForOcr() async {
    final imagePath = await _pickImageFromGallery();
    if (imagePath == null || !mounted) return;
    await _processOcrFromImagePath(imagePath);
  }

  Future<void> _processOcrFromImagePath(String? imagePath) async {
    if (!mounted) return;
    AiIngredientOcrResult ocrResult =
        const AiIngredientOcrResult(isFromCloudAi: false);
    if (imagePath != null &&
        AiService.cloudAiConsent &&
        AiService.activeApiKey.isNotEmpty) {
      setState(() => _isCapturingOcr = true);
      try {
        ocrResult = await AiService.extractIngredientsFromImage(
          File(imagePath),
          aiConsent: AiService.cloudAiConsent,
        );
      } catch (_) {
      } finally {
        if (mounted) {
          setState(() => _isCapturingOcr = false);
        }
      }
      if (!mounted) return;
    }

    final ocrNutrition = _buildNutritionMap(
      sugarVal: ocrResult.sugarsPer100g,
      saltVal: ocrResult.saltPer100g,
      caloriesVal: ocrResult.caloriesPer100g,
      proteinVal: ocrResult.proteinPer100g,
      fatVal: ocrResult.fatPer100g,
      fiberVal: ocrResult.fiberPer100g,
    );
    final hasExtractedIngredients =
        ocrResult.ingredientsText?.trim().isNotEmpty ?? false;
    final hasExtractedContent = ocrResult.isFromCloudAi &&
        (hasExtractedIngredients || ocrNutrition.isNotEmpty);

    if (hasExtractedContent) {
      await _saveAndOpenLabelFood(
        productName: ocrResult.productName ?? '',
        brand: 'Quét OCR nhãn',
        ingredientsText: ocrResult.ingredientsText,
        servingSize: ocrResult.servingSize,
        nutritionData: ocrNutrition,
        imageUrl: imagePath,
      );
      return;
    }

    _showIngredientInputSheet(
      capturedImagePath: imagePath,
      initialName: ocrResult.productName,
      initialIngredients: ocrResult.ingredientsText,
      initialServingSize: ocrResult.servingSize,
      initialSugar: ocrResult.sugarsPer100g,
      initialSalt: ocrResult.saltPer100g,
      ocrCalories: ocrResult.caloriesPer100g,
      ocrProtein: ocrResult.proteinPer100g,
      ocrFat: ocrResult.fatPer100g,
      ocrFiber: ocrResult.fiberPer100g,
      extractedByAi: ocrResult.isFromCloudAi,
    );
  }

  void _showGalleryNoBarcodeSheet(String imagePath) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 120,
                    child: Image.file(
                      File(imagePath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Không nhận diện được mã vạch trong ảnh',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: inkText,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Ảnh bạn chọn có thể là bảng thành phần hoặc mã vạch hơi mờ. Bạn muốn xử lý tiếp thế nào?',
                  style: TextStyle(fontSize: 13, color: subText, height: 1.4),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _processOcrFromImagePath(imagePath);
                  },
                  icon: const Icon(Icons.document_scanner_outlined, size: 18),
                  label: const Text('Đọc thành phần & dinh dưỡng (OCR)'),
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryGreen,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _pickGalleryAndScanBarcode();
                  },
                  icon: const Icon(Icons.photo_library_outlined,
                      size: 18, color: primaryGreen),
                  label: const Text(
                    'Chọn ảnh khác',
                    style: TextStyle(color: primaryGreen),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: cardBorder),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _switchMode(ScanMode.manualInput);
                  },
                  icon: const Icon(Icons.keyboard_outlined,
                      size: 18, color: subText),
                  label: const Text(
                    'Nhập số mã vạch thủ công',
                    style: TextStyle(color: subText),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  double? _parseNumberInput(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed;
  }

  void _showIngredientInputSheet({
    String? capturedImagePath,
    String? initialName,
    String? initialIngredients,
    String? initialServingSize,
    double? initialSugar,
    double? initialSalt,
    double? ocrCalories,
    double? ocrProtein,
    double? ocrFat,
    double? ocrFiber,
    bool extractedByAi = false,
  }) {
    final nameController = TextEditingController(text: initialName ?? '');
    final ingredientsController =
        TextEditingController(text: initialIngredients ?? '');
    final sugarController = TextEditingController(
      text: initialSugar != null ? ProfileLabels.formatNumber(initialSugar) : '',
    );
    final saltController = TextEditingController(
      text: initialSalt != null ? ProfileLabels.formatNumber(initialSalt) : '',
    );
    final List<String> extraNutritionNotes = [];
    if (ocrCalories != null) {
      extraNutritionNotes.add('Calo ${ProfileLabels.formatNumber(ocrCalories)} kcal');
    }
    if (ocrProtein != null) {
      extraNutritionNotes.add('Đạm ${ProfileLabels.formatNumber(ocrProtein)} g');
    }
    if (ocrFat != null) {
      extraNutritionNotes.add('Béo ${ProfileLabels.formatNumber(ocrFat)} g');
    }
    if (ocrFiber != null) {
      extraNutritionNotes.add('Xơ ${ProfileLabels.formatNumber(ocrFiber)} g');
    }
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
                    if (capturedImagePath != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 120,
                          width: double.infinity,
                          child: Image.file(
                            File(capturedImagePath),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const Text(
                      'Kiểm tra nhãn & dinh dưỡng',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: inkText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      extractedByAi
                          ? 'Chưa đọc được rõ chữ trên ảnh vừa chụp. Bạn có thể chụp lại rõ hơn hoặc nhập từ ảnh bên trên.'
                          : capturedImagePath != null
                              ? 'Ảnh đã đính kèm. Nhập thành phần cùng chỉ số đường, muối trên 100 g để chấm và lưu vào lịch sử.'
                              : 'Nhập bảng thành phần và chỉ số dinh dưỡng trên 100 g để đối chiếu và lưu vào lịch sử.',
                      style: const TextStyle(fontSize: 12, color: subText),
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
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Bảng thành phần',
                        hintText:
                            'VD: Nước, hạt óc chó 10%, bột sữa tách kem, đường...',
                        errorText: errorMsg,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: sugarController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Đường g/100g',
                              hintText: 'VD: 8,5',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: saltController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Muối g/100g',
                              hintText: 'VD: 0,25',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (extraNutritionNotes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Chỉ số đọc thêm trên 100 g: ${extraNutritionNotes.join(' · ')}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: primaryGreen,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () async {
                        final rawIng = ingredientsController.text.trim();
                        final sugarVal = _parseNumberInput(sugarController.text);
                        final saltVal = _parseNumberInput(saltController.text);
                        final nutritionMap = _buildNutritionMap(
                          sugarVal: sugarVal,
                          saltVal: saltVal,
                          caloriesVal: ocrCalories,
                          proteinVal: ocrProtein,
                          fatVal: ocrFat,
                          fiberVal: ocrFiber,
                        );
                        if (rawIng.isEmpty && nutritionMap.isEmpty) {
                          setSheetState(() {
                            errorMsg = 'Vui lòng nhập nội dung thành phần';
                          });
                          return;
                        }
                        final productName = nameController.text.trim();
                        Navigator.pop(ctx);
                        await _saveAndOpenLabelFood(
                          productName: productName,
                          brand: 'Nhập từ bao bì',
                          ingredientsText: rawIng,
                          servingSize: initialServingSize,
                          nutritionData: nutritionMap,
                          imageUrl: capturedImagePath,
                        );
                      },
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('Đối chiếu & lưu lịch sử'),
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
      sugarController.dispose();
      saltController.dispose();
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
                          onTap: () => _switchMode(ScanMode.barcode),
                        ),
                      ),
                      Expanded(
                        child: _buildModeTab(
                          label: 'Thành phần',
                          icon: Icons.document_scanner_outlined,
                          isSelected: isIngredientMode,
                          onTap: () => _switchMode(ScanMode.ingredientList),
                        ),
                      ),
                      Expanded(
                        child: _buildModeTab(
                          label: 'Nhập số',
                          icon: Icons.keyboard_outlined,
                          isSelected: isManual,
                          onTap: () => _switchMode(ScanMode.manualInput),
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
                              if (_cameraInfo != null)
                                ClipRect(
                                  child: SizedBox.expand(
                                    child: FittedBox(
                                      fit: BoxFit.cover,
                                      child: RotatedBox(
                                        quarterTurns: _cameraInfo!.quarterTurns,
                                        child: SizedBox(
                                          width: _cameraInfo!.width.toDouble(),
                                          height:
                                              _cameraInfo!.height.toDouble(),
                                          child: Texture(
                                            textureId: _cameraInfo!.textureId,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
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
                                color: Colors.black.withAlpha(
                                  _cameraInfo != null
                                      ? (flashOn ? 0 : 25)
                                      : (flashOn ? 10 : 75),
                                ),
                              ),
                              if (NativeCameraService.isSupported &&
                                  _cameraInfo == null &&
                                  (_isStartingCamera || _cameraError != null))
                                Center(
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withAlpha(190),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: _isStartingCamera
                                        ? const Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              SizedBox(height: 10),
                                              Text(
                                                'Đang mở camera...',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.videocam_off_outlined,
                                                color: Colors.white70,
                                                size: 28,
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                _cameraError ??
                                                    'Không thể khởi động camera',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                alignment: WrapAlignment.center,
                                                children: [
                                                  FilledButton(
                                                    onPressed: _initCamera,
                                                    style: FilledButton.styleFrom(
                                                      backgroundColor:
                                                          primaryGreen,
                                                      foregroundColor:
                                                          Colors.white,
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 14,
                                                        vertical: 8,
                                                      ),
                                                    ),
                                                    child: const Text(
                                                      'Cấp quyền & Thử lại',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  if (_permissionDenied)
                                                    OutlinedButton(
                                                      onPressed: () {
                                                        _openedSettingsForPermission =
                                                            true;
                                                        NativeCameraService
                                                            .openAppSettings();
                                                      },
                                                      style: OutlinedButton
                                                          .styleFrom(
                                                        foregroundColor:
                                                            Colors.white,
                                                        side: const BorderSide(
                                                          color: Colors.white54,
                                                        ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 14,
                                                          vertical: 8,
                                                        ),
                                                      ),
                                                      child: const Text(
                                                        'Mở cài đặt',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                  ),
                                ),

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
                                          onPressed: () async {
                                            if (NativeCameraService.isSupported &&
                                                _cameraInfo != null) {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              if (!_cameraInfo!.hasFlash) {
                                                messenger.showSnackBar(
                                                  const SnackBar(
                                                    duration:
                                                        Duration(seconds: 2),
                                                    content: Text(
                                                      'Thiết bị không hỗ trợ đèn flash cho camera sau.',
                                                    ),
                                                  ),
                                                );
                                                return;
                                              }
                                              final nextState = !flashOn;
                                              final ok =
                                                  await NativeCameraService
                                                      .setTorch(nextState);
                                              if (!mounted) return;
                                              if (ok) {
                                                setState(
                                                    () => flashOn = nextState);
                                              } else {
                                                messenger.showSnackBar(
                                                  const SnackBar(
                                                    duration:
                                                        Duration(seconds: 2),
                                                    content: Text(
                                                      'Không thể bật tắt đèn flash lúc này.',
                                                    ),
                                                  ),
                                                );
                                              }
                                              return;
                                            }
                                            setState(() => flashOn = !flashOn);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                duration: Duration(seconds: 2),
                                                content: Text(
                                                  'Camera chưa sẵn sàng để bật đèn flash.',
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
                                    ? 'Giữ nhãn thành phần & dinh dưỡng rõ sáng'
                                    : 'Giữ mã vạch rõ và đủ sáng',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isManual
                                ? 'Hệ thống sẽ tra cứu thông tin sản phẩm trực tiếp từ số mã vạch.'
                                : isIngredientMode
                                    ? 'Chụp hoặc chọn 1 ảnh gồm bảng thành phần và dinh dưỡng để đọc cùng lúc.'
                                    : 'Hướng camera vào mã vạch để tự động quét, hoặc chọn ảnh có sẵn từ thư viện.',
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
                          if (isIngredientMode)
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    key: const Key('scan_preview_sample_button'),
                                    onPressed: (isLookingUp ||
                                            _isCapturingOcr ||
                                            _isPickingGallery)
                                        ? null
                                        : _captureAndOpenIngredients,
                                    icon: _isCapturingOcr
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Icon(
                                            _cameraInfo != null
                                                ? Icons.camera_alt_outlined
                                                : Icons.edit_note,
                                            size: 18,
                                          ),
                                    label: Text(
                                      _isCapturingOcr
                                          ? 'Đang phân tích ảnh...'
                                          : _cameraInfo != null
                                              ? 'Chụp & đọc thành phần, dinh dưỡng'
                                              : 'Nhập thành phần & dinh dưỡng',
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
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: 'Chọn ảnh từ thư viện',
                                  child: OutlinedButton(
                                    key: const Key(
                                        'scan_ingredient_gallery_button'),
                                    onPressed: (isLookingUp ||
                                            _isCapturingOcr ||
                                            _isPickingGallery)
                                        ? null
                                        : _pickGalleryForOcr,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: primaryGreen,
                                      side: const BorderSide(
                                          color: primaryGreen),
                                      minimumSize: const Size(52, 48),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: _isPickingGallery
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: primaryGreen,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.photo_library_outlined,
                                            size: 20,
                                          ),
                                  ),
                                ),
                              ],
                            )
                          else
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: const Key('scan_gallery_button'),
                                onPressed: (isLookingUp ||
                                        _isCapturingOcr ||
                                        _isPickingGallery)
                                    ? null
                                    : _pickGalleryAndScanBarcode,
                                icon: (_isPickingGallery || isLookingUp)
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.photo_library_outlined,
                                        size: 18,
                                      ),
                                label: Text(
                                  _isPickingGallery
                                      ? 'Đang đọc ảnh...'
                                      : isLookingUp
                                          ? 'Đang tra cứu...'
                                          : 'Chọn ảnh từ thư viện',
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
