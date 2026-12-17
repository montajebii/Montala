package ir.m0nt.montala

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import ir.m0nt.montala.widgets.WidgetData
import ir.m0nt.montala.widgets.refreshAllWidgets

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WidgetData.CHANNEL)
            .setMethodCallHandler { call, result ->
                val key = call.argument<String>("key")
                if (key == null) {
                    result.error("bad_args", "key is required", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "publish" -> {
                        val payload = call.argument<String>("payload")
                        if (payload == null) {
                            result.error("bad_args", "payload is required", null)
                            return@setMethodCallHandler
                        }
                        WidgetData.write(this, key, payload)
                        refreshAllWidgets(this)
                        result.success(null)
                    }
                    "read" -> result.success(WidgetData.readRaw(this, key))
                    else -> result.notImplemented()
                }
            }
    }
}
