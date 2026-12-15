package dev.movex.movex

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val appChannel = "dev.movex/app_manager"
    private val fgChannel = "dev.movex/foreground_service"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appChannel)
            .setMethodCallHandler(AppManagerPlugin(applicationContext))

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, fgChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startService" -> {
                        val title = call.argument<String>("title") ?: "Movex"
                        val body = call.argument<String>("body") ?: "Transferring..."
                        TransferForegroundService.startOrUpdate(applicationContext, title, body)
                        result.success(null)
                    }
                    "updateProgress" -> {
                        val title = call.argument<String>("title") ?: "Movex"
                        val body = call.argument<String>("body") ?: ""
                        val progress = call.argument<Int>("progress") ?: 0
                        val max = call.argument<Int>("max") ?: 0
                        TransferForegroundService.startOrUpdate(
                            applicationContext,
                            title,
                            body,
                            progress,
                            max
                        )
                        result.success(null)
                    }
                    "stopService" -> {
                        TransferForegroundService.stop(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
