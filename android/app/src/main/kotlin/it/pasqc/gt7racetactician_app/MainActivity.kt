package it.pasqc.gt7racetactician_app

import android.os.Bundle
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
}
