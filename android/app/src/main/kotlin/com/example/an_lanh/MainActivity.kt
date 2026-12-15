package com.example.an_lanh

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
	private var cameraManager: CameraControllerManager? = null
	private var pendingPermissionResult: MethodChannel.Result? = null

	companion object {
		private const val CAMERA_CHANNEL = "com.anlanh.app/camera"
		private const val CAMERA_EVENTS = "com.anlanh.app/camera_events"
		private const val REQ_CAMERA_PERMISSION = 4001
	}

	private fun isEmulator(): Boolean {
		return (Build.BRAND.startsWith("generic") && Build.DEVICE.startsWith("generic")) ||
			Build.FINGERPRINT.startsWith("generic") ||
			Build.FINGERPRINT.startsWith("unknown") ||
			Build.HARDWARE.contains("goldfish") ||
			Build.HARDWARE.contains("ranchu") ||
			Build.MODEL.contains("google_sdk") ||
			Build.MODEL.contains("Emulator") ||
			Build.MODEL.contains("Android SDK built for x86") ||
			Build.MANUFACTURER.contains("Genymotion") ||
			Build.PRODUCT.contains("sdk_gphone") ||
			Build.PRODUCT.contains("emulator") ||
			Build.PRODUCT.contains("simulator")
	}

	override fun getRenderMode(): RenderMode {
		return if (isEmulator()) RenderMode.texture else RenderMode.surface
	}

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		val manager = CameraControllerManager(this, flutterEngine.renderer)
		cameraManager = manager

		EventChannel(flutterEngine.dartExecutor.binaryMessenger, CAMERA_EVENTS)
			.setStreamHandler(object : EventChannel.StreamHandler {
				override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
					manager.setEventSink(events)
				}

				override fun onCancel(arguments: Any?) {
					manager.setEventSink(null)
				}
			})

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAMERA_CHANNEL)
			.setMethodCallHandler { call, result ->
				when (call.method) {
					"startCamera" -> {
						val granted = ContextCompat.checkSelfPermission(
							this,
							Manifest.permission.CAMERA
						) == PackageManager.PERMISSION_GRANTED
						if (granted) {
							manager.startCamera(result)
						} else {
							pendingPermissionResult?.error(
								"CANCELLED",
								"Yêu cầu quyền camera bị thay thế.",
								null
							)
							pendingPermissionResult = result
							ActivityCompat.requestPermissions(
								this,
								arrayOf(Manifest.permission.CAMERA),
								REQ_CAMERA_PERMISSION
							)
						}
					}
					"stopCamera" -> {
						manager.stopCamera()
						result.success(null)
					}
					"setTorch" -> {
						val enabled = call.argument<Boolean>("enabled") ?: false
						result.success(manager.setTorch(enabled))
					}
					"setBarcodeScanningEnabled" -> {
						val enabled = call.argument<Boolean>("enabled") ?: true
						manager.setBarcodeScanningEnabled(enabled)
						result.success(null)
					}
					"capturePhoto" -> {
						manager.capturePhoto(result)
					}
					"openAppSettings" -> {
						val intent = Intent(
							Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
							Uri.fromParts("package", packageName, null)
						)
						startActivity(intent)
						result.success(null)
					}
					else -> result.notImplemented()
				}
			}
	}

	override fun onRequestPermissionsResult(
		requestCode: Int,
		permissions: Array<out String>,
		grantResults: IntArray
	) {
		super.onRequestPermissionsResult(requestCode, permissions, grantResults)
		if (requestCode == REQ_CAMERA_PERMISSION) {
			val pending = pendingPermissionResult
			pendingPermissionResult = null
			if (pending != null) {
				val granted = grantResults.isNotEmpty() &&
					grantResults[0] == PackageManager.PERMISSION_GRANTED
				if (granted) {
					cameraManager?.startCamera(pending)
				} else {
					pending.error(
						"PERMISSION_DENIED",
						"Ứng dụng cần quyền Camera để quét mã vạch và chụp bảng thành phần.",
						null
					)
				}
			}
		}
	}

	override fun onPause() {
		super.onPause()
		cameraManager?.stopCamera()
	}

	override fun onDestroy() {
		cameraManager?.stopCamera()
		cameraManager = null
		super.onDestroy()
	}
}
