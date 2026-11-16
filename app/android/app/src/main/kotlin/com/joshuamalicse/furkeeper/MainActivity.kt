package com.joshuamalicse.furkeeper

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Startup check only: does this build have the Google Web client ID
        // that google_sign_in reads when serverClientId is null? Answers
        // yes/no; the ID itself never goes to Dart or the logs.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "furkeeper/app_config")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasDefaultWebClientId" -> {
                        val id = resources.getIdentifier(
                            "default_web_client_id",
                            "string",
                            packageName,
                        )
                        result.success(id != 0 && getString(id).isNotBlank())
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
