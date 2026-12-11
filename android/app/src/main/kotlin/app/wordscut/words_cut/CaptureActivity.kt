package app.wordscut.words_cut

import android.app.Activity
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.view.Gravity
import android.widget.*
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import java.util.UUID
import java.security.MessageDigest

class CaptureActivity : Activity() {
    private val db by lazy { openClips(this) }
    private lateinit var id: String
    private lateinit var editor: EditText
    private lateinit var status: TextView
    private lateinit var done: Button
    private lateinit var photo: Button
    private var reading = false
    private var applying = false
    private var closed = false
    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val shared = intent.action == Intent.ACTION_SEND
        val existing = state?.getString("id") ?: if (!shared && componentName.className.endsWith(".CaptureActivity")) intent.getStringExtra("id") else null
        id = existing ?: UUID.randomUUID().toString()
        val text = if (shared) intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty() else ""
        if (existing == null) db.execSQL("INSERT INTO clips(id,created,body) VALUES(?,?,?)", arrayOf(id,System.currentTimeMillis(),text))
        val initial = db.rawQuery("SELECT body,reading FROM clips WHERE id=? AND draft=1",arrayOf(id)).use {
            if (!it.moveToFirst()) { finish(); return }
            reading = it.getInt(1) == 1
            it.getString(0)
        }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20),dp(20),dp(20),dp(16))
            setBackgroundColor(0xfffaf8f2.toInt())
            fitsSystemWindows = true
        }
        val bar = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        val heading=TextView(this).apply { this.text="剪报草稿"; textSize=23f }
        done=Button(this).apply { this.text="完成"; setOnClickListener { save() } }
        bar.addView(heading,LinearLayout.LayoutParams(0,-2,1f)); bar.addView(done)
        root.addView(bar)
        editor=EditText(this).apply {
            gravity=Gravity.TOP; setText(initial); textSize=18f; background=null
            hint="输入或粘贴文字"; setPadding(0,dp(16),0,dp(8))
            setLineSpacing(dp(5).toFloat(),1f)
        }
        root.addView(editor,LinearLayout.LayoutParams(-1,0,1f))
        status=TextView(this); root.addView(status)
        photo=Button(this).apply {
            this.text="从相册选截图"
            setOnClickListener { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE),1) }
        }
        root.addView(photo); setContentView(root)
        status.text=if(reading) "识别中断，可重新选择截图或保存已有文字" else "草稿已保存"
        done.isEnabled=initial.isNotBlank()
        editor.addTextChangedListener(object: TextWatcher {
            override fun beforeTextChanged(s:CharSequence?,start:Int,count:Int,after:Int) {}
            override fun onTextChanged(s:CharSequence?,start:Int,before:Int,count:Int) {}
            override fun afterTextChanged(s:Editable?) {
                if(applying || closed) return
                db.execSQL("UPDATE clips SET body=? WHERE id=? AND draft=1", arrayOf(s.toString(),id))
                done.isEnabled=!s.isNullOrBlank()
            }
        })
        if (existing == null && shared && intent.type?.startsWith("image/")==true) {
            @Suppress("DEPRECATION")
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (uri != null) recognize(uri)
        }
    }
    private fun recognize(uri:Uri) {
        if(uri.scheme!="content") { status.text="无法读取这张图片"; return }
        reading=true; photo.isEnabled=false; done.text="保存当前文字"; status.text="正在识别截图"
        db.execSQL("UPDATE clips SET reading=1 WHERE id=?",arrayOf(id))
        val recognizer=TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
        try {
            recognizer.process(InputImage.fromFilePath(this,uri))
                .addOnSuccessListener { page ->
                    if(closed || isDestroyed || isFinishing) return@addOnSuccessListener
                    addBlocks(page.textBlocks.map { it.text }, 0)
                }
                .addOnFailureListener { if(!closed && !isDestroyed) { status.text="识别未完成，可重选截图"; photo.isEnabled=true } }
                .addOnCompleteListener { recognizer.close() }
        } catch(e:Exception) {
            recognizer.close(); photo.isEnabled=true; status.text="图片读取失败，可重新选图"
        }
    }
    private fun addBlocks(blocks: List<String>, index: Int) {
        if (closed || isDestroyed || isFinishing) return
        if (index == blocks.size) {
            db.execSQL("UPDATE clips SET reading=0 WHERE id=?", arrayOf(id))
            reading = false
            status.text = if (blocks.isEmpty()) "未识别到文字，可重新选图" else "草稿已保存"
            photo.isEnabled = true
            done.text = "完成"
            return
        }
        val text = blocks[index]
        val hash = MessageDigest.getInstance("SHA-256").digest(text.toByteArray())
        val key = index.toString() + ":" + android.util.Base64.encodeToString(hash, android.util.Base64.NO_WRAP)
        var addition = ""
        db.beginTransaction()
        try {
            val marker = android.content.ContentValues().apply { put("clip", id); put("block", key) }
            if (db.insertWithOnConflict("seen", null, marker, SQLiteDatabase.CONFLICT_IGNORE) != -1L) {
                addition = (if (editor.length() > 0) "\n\n" else "") + text
                db.execSQL("UPDATE clips SET body=body || ? WHERE id=? AND draft=1", arrayOf(addition, id))
            }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
        applying = true
        editor.text.append(addition)
        applying = false
        done.isEnabled = editor.text.isNotBlank()
        editor.post { addBlocks(blocks, index + 1) }
    }
    private fun save() {
        if(editor.text.isBlank() || closed) return
        db.execSQL("UPDATE clips SET body=?,draft=0,reading=0,pending=1 WHERE id=? AND draft=1",arrayOf(editor.text.toString(),id))
        closed=true; finish()
    }
    override fun onSaveInstanceState(outState:Bundle) { outState.putString("id",id); super.onSaveInstanceState(outState) }
    @Deprecated("Activity callback")
    override fun onActivityResult(code:Int,result:Int,data:Intent?) {
        super.onActivityResult(code,result,data)
        if(code==1 && result==RESULT_OK) data?.data?.let { recognize(it) }
    }
    override fun onDestroy() { db.close(); super.onDestroy() }
}

