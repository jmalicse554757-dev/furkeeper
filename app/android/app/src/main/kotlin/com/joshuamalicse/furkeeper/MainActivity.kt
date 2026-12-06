package com.joshuamalicse.furkeeper

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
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

        // P1d: the Buddy stays quiet when the phone is on silent/vibrate or
        // Do Not Disturb. Reading these needs no permission.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "furkeeper/sound_mode")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSilenced" -> {
                        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val notes =
                            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        val muted = audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
                        val filter = notes.currentInterruptionFilter
                        val dnd = filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                            filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
                        result.success(muted || dnd)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
