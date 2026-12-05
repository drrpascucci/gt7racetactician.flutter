package it.pasqc.gt7racetactician_app

import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The driver glances at the dashboard without touching it for a whole
        // race: keep the screen on while the app is in the foreground. The
        // flag is tied to this window, so it lapses as soon as the app is
        // backgrounded and needs no permission or plugin.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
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
