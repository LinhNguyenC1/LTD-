package com.example.an_lanh

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode

class MainActivity : FlutterActivity() {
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
}
