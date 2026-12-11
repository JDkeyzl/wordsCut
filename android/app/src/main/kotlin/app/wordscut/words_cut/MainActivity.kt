package app.wordscut.words_cut

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

internal fun openClips(ctx: Context): SQLiteDatabase {
    val db = ctx.openOrCreateDatabase("clips.db", Context.MODE_PRIVATE, null)
    db.execSQL("CREATE TABLE IF NOT EXISTS clips (id TEXT PRIMARY KEY, body TEXT NOT NULL DEFAULT '', created INTEGER NOT NULL, draft INTEGER NOT NULL DEFAULT 1, category TEXT, tags TEXT NOT NULL DEFAULT '[]', pending INTEGER NOT NULL DEFAULT 0, reading INTEGER NOT NULL DEFAULT 0)")
    db.execSQL("CREATE TABLE IF NOT EXISTS seen (clip TEXT, block TEXT, PRIMARY KEY(clip,block))")
    return db
}

class MainActivity : FlutterActivity() {
    private lateinit var channel: MethodChannel
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "words_cut/capture")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "database" -> { openClips(this).close(); result.success(getDatabasePath("clips.db").path) }
                "edit" -> {
                    startActivity(Intent(this, CaptureActivity::class.java).putExtra("id", call.arguments as? String))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onResume() {
        super.onResume()
        if (::channel.isInitialized) channel.invokeMethod("changed", null)
    }
}

