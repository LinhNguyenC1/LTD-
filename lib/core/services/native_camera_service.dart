import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeCameraInfo {
  final int textureId;
  final int width;
  final int height;
  final int sensorOrientation;
  final bool hasFlash;

  const NativeCameraInfo({
    required this.textureId,
    required this.width,
    required this.height,
    required this.sensorOrientation,
    required this.hasFlash,
  });

  int get quarterTurns => ((sensorOrientation % 360) ~/ 90) % 4;
}

class NativeCameraService {
  static const MethodChannel _channel = MethodChannel('com.anlanh.app/camera');
  static const EventChannel _events =
      EventChannel('com.anlanh.app/camera_events');

  @visibleForTesting
  static Future<String?> Function()? debugPickGalleryImageOverride;
  @visibleForTesting
  static Future<String?> Function(String imagePath)? debugDecodeBarcodeOverride;

  static bool get isSupported {
    if (kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid;
  }

  static bool get isGallerySupported =>
      isSupported || debugPickGalleryImageOverride != null;

  static Stream<String> get barcodeStream {
    if (!isSupported) return const Stream.empty();
    return _events
        .receiveBroadcastStream()
        .map((event) => event?.toString() ?? '')
        .where((code) => code.isNotEmpty);
  }

  static Future<NativeCameraInfo> startCamera() async {
    final map = await _channel.invokeMapMethod<String, dynamic>('startCamera');
    if (map == null) {
      throw PlatformException(
        code: 'NO_CAMERA_DATA',
        message: 'Không nhận được dữ liệu khởi tạo camera.',
      );
    }
    return NativeCameraInfo(
      textureId: (map['textureId'] as num).toInt(),
      width: (map['width'] as num).toInt(),
      height: (map['height'] as num).toInt(),
      sensorOrientation: (map['sensorOrientation'] as num?)?.toInt() ?? 90,
      hasFlash: map['hasFlash'] == true,
    );
  }

  static Future<void> stopCamera() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stopCamera');
    } catch (_) {}
  }

  static Future<bool> setTorch(bool enabled) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setTorch',
        {'enabled': enabled},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setBarcodeScanningEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>(
        'setBarcodeScanningEnabled',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  static Future<String?> capturePhoto() async {
    if (!isSupported) return null;
    return await _channel.invokeMethod<String>('capturePhoto');
  }

  static Future<String?> pickGalleryImage() async {
    final override = debugPickGalleryImageOverride;
    if (override != null) return await override();
    if (!isSupported) return null;
    return await _channel.invokeMethod<String>('pickGalleryImage');
  }

  static Future<String?> decodeBarcodeFromImage(String imagePath) async {
    final override = debugDecodeBarcodeOverride;
    if (override != null) return await override(imagePath);
    if (!isSupported) return null;
    return await _channel.invokeMethod<String>(
      'decodeBarcodeFromImage',
      {'imagePath': imagePath},
    );
  }

  static Future<void> openAppSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (_) {}
  }
}
