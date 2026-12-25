package com.cleantv.m3uplayer

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "m3uplayer").setMethodCallHandler { call, result ->
            if (call.method == "filesDir") result.success(filesDir.path) else result.notImplemented()
        }
    }
}
