package it.pasqc.gt7racetactician_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.speech.tts.TextToSpeech
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val GOOGLE_TTS = "com.google.android.tts"

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The driver glances at the dashboard without touching it for a whole
        // race: keep the screen on while the app is in the foreground. The
        // flag is tied to this window, so it lapses as soon as the app is
        // backgrounded and needs no permission or plugin.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The voice check (voice_check.dart) sends the driver to fix a missing
        // English voice or speech engine.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gt7/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installVoiceData" -> {
                        if (!open(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA))) {
                            openTtsSettings()
                        }
                        result.success(null)
                    }
                    "installEngine" -> {
                        if (!open(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$GOOGLE_TTS")))) {
                            open(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$GOOGLE_TTS")))
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun openTtsSettings() {
        open(Intent("com.android.settings.TTS_SETTINGS"))
    }

    private fun open(intent: Intent): Boolean = try {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    override fun onPostResume() {
        super.onPostResume()
        // When a new page opens (the race report) the Flutter view takes the
        // focus, and outside touch mode Android draws its default focus
        // highlight around it: a thin lime frame round the whole app. Flutter
        // draws its own focus cues, so the system one is switched off.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            disableFocusHighlight(window.decorView)
        }
    }

    private fun disableFocusHighlight(view: View) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        view.defaultFocusHighlightEnabled = false
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                disableFocusHighlight(view.getChildAt(i))
            }
        }
    }
}
