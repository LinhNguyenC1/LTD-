package com.example.an_lanh

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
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
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

class MainActivity : FlutterActivity() {
	private var cameraManager: CameraControllerManager? = null
	private var pendingPermissionResult: MethodChannel.Result? = null
	private var pendingGalleryResult: MethodChannel.Result? = null

	companion object {
		private const val CAMERA_CHANNEL = "com.anlanh.app/camera"
		private const val CAMERA_EVENTS = "com.anlanh.app/camera_events"
		private const val REQ_CAMERA_PERMISSION = 4001
		private const val REQ_PICK_GALLERY = 4002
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
					"pickGalleryImage" -> {
						pendingGalleryResult?.success(null)
						pendingGalleryResult = result
						try {
							val pickIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
								type = "image/*"
								addCategory(Intent.CATEGORY_OPENABLE)
							}
							startActivityForResult(
								Intent.createChooser(pickIntent, "Chọn ảnh từ thư viện"),
								REQ_PICK_GALLERY
							)
						} catch (e: Exception) {
							pendingGalleryResult = null
							result.error(
								"GALLERY_OPEN_FAILED",
								"Không thể mở thư viện ảnh trên thiết bị này.",
								e.message
							)
						}
					}
					"decodeBarcodeFromImage" -> {
						val path = call.argument<String>("imagePath")
						if (path.isNullOrBlank()) {
							result.success(null)
						} else {
							Thread {
								val decoded = try {
									BarcodeDecoder.decodeFromImageFile(path)
								} catch (_: Exception) {
									null
								}
								runOnUiThread {
									result.success(decoded)
								}
							}.start()
						}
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

	@Suppress("DEPRECATION")
	override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
		super.onActivityResult(requestCode, resultCode, data)
		if (requestCode == REQ_PICK_GALLERY) {
			val pending = pendingGalleryResult
			pendingGalleryResult = null
			if (pending == null) return

			val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
			if (uri == null) {
				pending.success(null)
				return
			}

			Thread {
				val path = copyPickedImageToCache(uri)
				runOnUiThread {
					if (path != null) {
						pending.success(path)
					} else {
						pending.error(
							"GALLERY_READ_FAILED",
							"Không đọc được tệp ảnh đã chọn.",
							null
						)
					}
				}
			}.start()
		}
	}

	private fun copyPickedImageToCache(uri: Uri): String? {
		return try {
			var orientation = ExifInterface.ORIENTATION_NORMAL
			if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
				contentResolver.openInputStream(uri)?.use { exifStream ->
					orientation = ExifInterface(exifStream).getAttributeInt(
						ExifInterface.TAG_ORIENTATION,
						ExifInterface.ORIENTATION_NORMAL
					)
				}
			}

			val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
			contentResolver.openInputStream(uri)?.use { stream ->
				BitmapFactory.decodeStream(stream, null, bounds)
			}

			val outFile = File(cacheDir, "gallery_pick_${System.currentTimeMillis()}.jpg")
			if (bounds.outWidth > 0 && bounds.outHeight > 0) {
				var sample = 1
				while (max(bounds.outWidth, bounds.outHeight) / sample > 1800) {
					sample *= 2
				}
				val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
				val decoded = contentResolver.openInputStream(uri)?.use { stream ->
					BitmapFactory.decodeStream(stream, null, decodeOpts)
				}
				if (decoded != null) {
					val rotated = applyExifRotation(decoded, orientation)
					FileOutputStream(outFile).use { fos ->
						rotated.compress(Bitmap.CompressFormat.JPEG, 92, fos)
					}
					if (rotated !== decoded) decoded.recycle()
					rotated.recycle()
					return outFile.absolutePath
				}
			}

			contentResolver.openInputStream(uri)?.use { input ->
				FileOutputStream(outFile).use { output ->
					input.copyTo(output)
				}
			} ?: return null
			outFile.absolutePath
		} catch (_: Exception) {
			null
		}
	}

	private fun applyExifRotation(bitmap: Bitmap, orientation: Int): Bitmap {
		val matrix = Matrix()
		when (orientation) {
			ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
			ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
			ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
			else -> return bitmap
		}
		return try {
			Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
		} catch (_: Exception) {
			bitmap
		}
	}

	override fun onPause() {
		super.onPause()
		cameraManager?.stopCamera()
	}

	override fun onDestroy() {
		pendingGalleryResult?.success(null)
		pendingGalleryResult = null
		cameraManager?.stopCamera()
		cameraManager = null
		super.onDestroy()
	}
}
