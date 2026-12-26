package com.example.appliances_store_app

import android.location.Geocoder
import java.util.Locale
import android.os.Build
import android.os.ext.SdkExtensions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var photoPickerChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        photoPickerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "appliances_store_app/product_photo_picker"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "shopAddress") {
                    val lat = call.argument<Double>("latitude")
                    val lng = call.argument<Double>("longitude")
                    if (lat == null || lng == null || !Geocoder.isPresent()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val address = runCatching {
                            @Suppress("DEPRECATION")
                            val a = Geocoder(applicationContext, Locale("ar","IQ"))
                                .getFromLocation(lat, lng, 1)?.firstOrNull()
                            a?.let {
                                listOfNotNull(it.adminArea, it.subAdminArea, it.locality,
                                    it.subLocality, it.thoroughfare).filter { part -> part.isNotBlank() }
                                    .distinct().joinToString(" • ").ifBlank { it.getAddressLine(0).orEmpty() }
                            }
                        }.getOrNull()
                        runOnUiThread { result.success(address) }
                    }.start()
                } else if (call.method == "supportsSelectionLimit") {
                    result.success(
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
                            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)
                    )
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        photoPickerChannel?.setMethodCallHandler(null)
        photoPickerChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
