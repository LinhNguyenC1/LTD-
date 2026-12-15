package com.example.an_lanh

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.graphics.YuvImage
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.Image
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Size
import android.view.Surface
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import kotlin.math.abs

class CameraControllerManager(
	private val context: Context,
	private val textureRegistry: TextureRegistry
) {
	private var backgroundThread: HandlerThread? = null
	private var backgroundHandler: Handler? = null
	private val mainHandler = Handler(Looper.getMainLooper())

	private var surfaceProducer: TextureRegistry.SurfaceProducer? = null
	private var cameraDevice: CameraDevice? = null
	private var captureSession: CameraCaptureSession? = null
	private var imageReader: ImageReader? = null
	private var previewBuilder: CaptureRequest.Builder? = null

	private var activeCameraId: String? = null
	private var sensorOrientation: Int = 90
	private var hasFlash: Boolean = false
	private var torchEnabled: Boolean = false
	@Volatile
	private var barcodeScanningEnabled: Boolean = true
	@Volatile
	private var lastAnalysisMs: Long = 0L
	@Volatile
	private var lastEmittedCode: String? = null
	@Volatile
	private var lastEmittedMs: Long = 0L

	private var eventSink: EventChannel.EventSink? = null
	@Volatile
	private var pendingPhotoResult: MethodChannel.Result? = null
	private var isStopping = false

	fun setEventSink(sink: EventChannel.EventSink?) {
		eventSink = sink
	}

	fun setBarcodeScanningEnabled(enabled: Boolean) {
		barcodeScanningEnabled = enabled
		if (enabled) {
			lastEmittedCode = null
			lastEmittedMs = 0L
		}
	}

	@SuppressLint("MissingPermission")
	fun startCamera(result: MethodChannel.Result) {
		stopCameraInternal()
		isStopping = false
		startBackgroundThread()

		val cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
		var chosenId: String? = null
		var chosenChars: CameraCharacteristics? = null

		try {
			for (id in cameraManager.cameraIdList) {
				val chars = cameraManager.getCameraCharacteristics(id)
				val facing = chars.get(CameraCharacteristics.LENS_FACING)
				if (facing == CameraCharacteristics.LENS_FACING_BACK) {
					chosenId = id
					chosenChars = chars
					break
				}
			}
			if (chosenId == null && cameraManager.cameraIdList.isNotEmpty()) {
				chosenId = cameraManager.cameraIdList[0]
				chosenChars = cameraManager.getCameraCharacteristics(chosenId)
			}
		} catch (e: Exception) {
			result.error("CAMERA_INIT_FAILED", e.message, null)
			return
		}

		if (chosenId == null || chosenChars == null) {
			result.error("NO_CAMERA", "Không tìm thấy camera trên thiết bị.", null)
			return
		}

		activeCameraId = chosenId
		sensorOrientation = chosenChars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
		hasFlash = chosenChars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
		torchEnabled = false

		val streamMap = chosenChars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
		val previewSize = chooseBestSize(
			streamMap?.getOutputSizes(SurfaceTexture::class.java),
			1280,
			720
		)
		val analysisSize = chooseBestSize(
			streamMap?.getOutputSizes(ImageFormat.YUV_420_888),
			1280,
			720
		)

		val producer = textureRegistry.createSurfaceProducer()
		producer.setSize(previewSize.width, previewSize.height)
		producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
			override fun onSurfaceDestroyed() {
				stopCameraInternal()
			}
		})
		surfaceProducer = producer

		val reader = ImageReader.newInstance(
			analysisSize.width,
			analysisSize.height,
			ImageFormat.YUV_420_888,
			2
		)
		reader.setOnImageAvailableListener({ r ->
			val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
			try {
				handleImageFrame(image)
			} finally {
				image.close()
			}
		}, backgroundHandler)
		imageReader = reader

		var resultDelivered = false
		try {
			cameraManager.openCamera(chosenId, object : CameraDevice.StateCallback() {
				override fun onOpened(camera: CameraDevice) {
					if (isStopping) {
						camera.close()
						return
					}
					cameraDevice = camera
					createCaptureSession(
						camera = camera,
						previewSurface = producer.surface,
						analysisSurface = reader.surface,
						chars = chosenChars,
						onReady = {
							if (!resultDelivered) {
								resultDelivered = true
								mainHandler.post {
									result.success(
										mapOf(
											"textureId" to producer.id(),
											"width" to previewSize.width,
											"height" to previewSize.height,
											"sensorOrientation" to sensorOrientation,
											"hasFlash" to hasFlash
										)
									)
								}
							}
						},
						onError = { msg ->
							if (!resultDelivered) {
								resultDelivered = true
								mainHandler.post {
									result.error("SESSION_FAILED", msg, null)
								}
							}
						}
					)
				}

				override fun onDisconnected(camera: CameraDevice) {
					camera.close()
					cameraDevice = null
				}

				override fun onError(camera: CameraDevice, error: Int) {
					camera.close()
					cameraDevice = null
					if (!resultDelivered) {
						resultDelivered = true
						mainHandler.post {
							result.error("CAMERA_ERROR", "Lỗi phần cứng camera ($error)", null)
						}
					}
				}
			}, backgroundHandler)
		} catch (e: Exception) {
			stopCameraInternal()
			if (!resultDelivered) {
				resultDelivered = true
				result.error("OPEN_CAMERA_FAILED", e.message, null)
			}
		}
	}

	@Suppress("DEPRECATION")
	private fun createCaptureSession(
		camera: CameraDevice,
		previewSurface: Surface,
		analysisSurface: Surface,
		chars: CameraCharacteristics,
		onReady: () -> Unit,
		onError: (String) -> Unit
	) {
		try {
			val builder = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
			builder.addTarget(previewSurface)
			builder.addTarget(analysisSurface)

			val afModes = chars.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES)
			if (afModes != null && afModes.contains(CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE)) {
				builder.set(
					CaptureRequest.CONTROL_AF_MODE,
					CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE
				)
			}
			builder.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
			previewBuilder = builder

			camera.createCaptureSession(
				listOf(previewSurface, analysisSurface),
				object : CameraCaptureSession.StateCallback() {
					override fun onConfigured(session: CameraCaptureSession) {
						if (isStopping || cameraDevice == null) {
							session.close()
							return
						}
						captureSession = session
						try {
							session.setRepeatingRequest(builder.build(), null, backgroundHandler)
							onReady()
						} catch (e: Exception) {
							onError(e.message ?: "Không thể bắt đầu luồng camera")
						}
					}

					override fun onConfigureFailed(session: CameraCaptureSession) {
						onError("Không thể cấu hình phiên camera")
					}
				},
				backgroundHandler
			)
		} catch (e: Exception) {
			onError(e.message ?: "Lỗi tạo phiên camera")
		}
	}

	private fun handleImageFrame(image: Image) {
		val photoCallback = pendingPhotoResult
		if (photoCallback != null) {
			pendingPhotoResult = null
			saveImageAsJpeg(image, photoCallback)
			return
		}

		if (!barcodeScanningEnabled) return
		val now = System.currentTimeMillis()
		if (now - lastAnalysisMs < 180L) return
		lastAnalysisMs = now

		val plane = image.planes[0]
		val buffer = plane.buffer
		val yBytes = ByteArray(buffer.remaining())
		buffer.get(yBytes)

		val decoded = BarcodeDecoder.decodeFromYPlane(
			yData = yBytes,
			width = image.width,
			height = image.height,
			rowStride = plane.rowStride
		) ?: return

		if (decoded == lastEmittedCode && (now - lastEmittedMs) < 1800L) {
			return
		}
		lastEmittedCode = decoded
		lastEmittedMs = now

		mainHandler.post {
			eventSink?.success(decoded)
		}
	}

	private fun saveImageAsJpeg(image: Image, result: MethodChannel.Result) {
		try {
			val nv21 = yuv420ToNv21(image)
			val yuvImage = YuvImage(nv21, ImageFormat.NV21, image.width, image.height, null)
			val rawOut = ByteArrayOutputStream()
			yuvImage.compressToJpeg(Rect(0, 0, image.width, image.height), 92, rawOut)
			val rawBytes = rawOut.toByteArray()

			val bitmap = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size)
			val rotated = if (sensorOrientation != 0 && bitmap != null) {
				val matrix = Matrix().apply { postRotate(sensorOrientation.toFloat()) }
				val res = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
				if (res !== bitmap) bitmap.recycle()
				res
			} else {
				bitmap
			}

			val captureDir = File(context.filesDir, "ocr_captures").apply { mkdirs() }
			val file = File(captureDir, "ocr_capture_${System.currentTimeMillis()}.jpg")
			FileOutputStream(file).use { fos ->
				rotated?.compress(Bitmap.CompressFormat.JPEG, 90, fos)
			}
			rotated?.recycle()

			mainHandler.post {
				result.success(file.absolutePath)
			}
		} catch (e: Exception) {
			mainHandler.post {
				result.error("CAPTURE_FAILED", e.message, null)
			}
		}
	}

	private fun yuv420ToNv21(image: Image): ByteArray {
		val width = image.width
		val height = image.height
		val ySize = width * height
		val uvSize = width * height / 4
		val nv21 = ByteArray(ySize + uvSize * 2)

		val yPlane = image.planes[0]
		val uPlane = image.planes[1]
		val vPlane = image.planes[2]

		val yBuffer = yPlane.buffer.apply { rewind() }
		val yRowStride = yPlane.rowStride
		var pos = 0
		if (yRowStride == width && yBuffer.remaining() >= ySize) {
			yBuffer.get(nv21, 0, ySize)
			pos = ySize
		} else {
			for (row in 0 until height) {
				val rowStart = row * yRowStride
				if (rowStart >= yBuffer.limit()) break
				yBuffer.position(rowStart)
				val toRead = minOf(width, yBuffer.remaining())
				yBuffer.get(nv21, pos, toRead)
				pos += width
			}
		}

		val uBuffer = uPlane.buffer.apply { rewind() }
		val vBuffer = vPlane.buffer.apply { rewind() }
		val uvRowStride = vPlane.rowStride
		val uvPixelStride = vPlane.pixelStride
		val halfH = height / 2
		val halfW = width / 2

		for (row in 0 until halfH) {
			for (col in 0 until halfW) {
				val uvIndex = row * uvRowStride + col * uvPixelStride
				if (pos + 1 >= nv21.size) break
				nv21[pos++] = if (uvIndex < vBuffer.limit()) vBuffer.get(uvIndex) else 128.toByte()
				nv21[pos++] = if (uvIndex < uBuffer.limit()) uBuffer.get(uvIndex) else 128.toByte()
			}
		}
		return nv21
	}

	fun setTorch(enabled: Boolean): Boolean {
		if (!hasFlash) return false
		val session = captureSession ?: return false
		val builder = previewBuilder ?: return false
		return try {
			torchEnabled = enabled
			builder.set(
				CaptureRequest.FLASH_MODE,
				if (enabled) CaptureRequest.FLASH_MODE_TORCH else CaptureRequest.FLASH_MODE_OFF
			)
			session.setRepeatingRequest(builder.build(), null, backgroundHandler)
			true
		} catch (_: Exception) {
			false
		}
	}

	fun capturePhoto(result: MethodChannel.Result) {
		if (cameraDevice == null || imageReader == null) {
			result.error("CAMERA_NOT_READY", "Camera chưa sẵn sàng để chụp ảnh.", null)
			return
		}
		val previous = pendingPhotoResult
		pendingPhotoResult = result
		previous?.error("CAPTURE_SUPERSEDED", "Yêu cầu chụp trước đó đã bị thay thế.", null)
	}

	fun stopCamera() {
		stopCameraInternal()
	}

	private fun stopCameraInternal() {
		isStopping = true
		val pending = pendingPhotoResult
		pendingPhotoResult = null
		if (pending != null) {
			mainHandler.post {
				pending.error("CAMERA_STOPPED", "Camera đã đóng trước khi chụp xong.", null)
			}
		}

		try {
			captureSession?.stopRepeating()
		} catch (_: Exception) {
		}
		try {
			captureSession?.close()
		} catch (_: Exception) {
		}
		captureSession = null

		try {
			cameraDevice?.close()
		} catch (_: Exception) {
		}
		cameraDevice = null

		try {
			imageReader?.close()
		} catch (_: Exception) {
		}
		imageReader = null

		try {
			surfaceProducer?.release()
		} catch (_: Exception) {
		}
		surfaceProducer = null
		previewBuilder = null
		torchEnabled = false

		stopBackgroundThread()
	}

	private fun startBackgroundThread() {
		if (backgroundThread != null) return
		val thread = HandlerThread("AnLanhCameraThread").apply { start() }
		backgroundThread = thread
		backgroundHandler = Handler(thread.looper)
	}

	private fun stopBackgroundThread() {
		val thread = backgroundThread ?: return
		thread.quitSafely()
		try {
			thread.join(300)
		} catch (_: InterruptedException) {
		}
		backgroundThread = null
		backgroundHandler = null
	}

	private fun chooseBestSize(sizes: Array<Size>?, targetW: Int, targetH: Int): Size {
		if (sizes == null || sizes.isEmpty()) return Size(targetW, targetH)
		val targetRatio = targetW.toFloat() / targetH.toFloat()
		var best: Size? = null
		var bestScore = Float.MAX_VALUE

		for (s in sizes) {
			if (s.width < 480 || s.height < 360 || s.width > 1920 || s.height > 1080) continue
			val ratio = s.width.toFloat() / s.height.toFloat()
			val ratioDiff = abs(ratio - targetRatio)
			val areaDiff = abs(s.width * s.height - targetW * targetH).toFloat() / (targetW * targetH)
			val score = ratioDiff * 5.0f + areaDiff
			if (score < bestScore) {
				bestScore = score
				best = s
			}
		}
		return best ?: sizes.firstOrNull { it.width <= 1280 && it.height <= 960 } ?: sizes[0]
	}
}
