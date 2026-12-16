package com.example.appliances_store_app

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
                if (call.method == "supportsSelectionLimit") {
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
