package com.just2jb.just_board

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import es.antonborri.home_widget.HomeWidgetBackgroundWorker
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.FlutterInjector
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * 위젯의 + 로 뜨는 메모 한 줄 입력창. 앱을 열지 않는다.
 *
 * 넣으면 바로(낙관적으로) 위젯 할 일 맨 위에 보이고, 새 메모 목록에 쌓인다.
 * 서버에는 Dart 쪽(widgetTapped)이 뒤에서 바로 보내 보고, 못 보내면 앱을 열 때 들어간다.
 */
class QuickMemoActivity : Activity() {

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContentView(R.layout.quick_memo)
    setFinishOnTouchOutside(true)

    val text = findViewById<EditText>(R.id.quick_memo_text)
    findViewById<Button>(R.id.quick_memo_cancel).setOnClickListener { finish() }
    findViewById<Button>(R.id.quick_memo_add).setOnClickListener { add(text.text.toString()) }
    text.setOnEditorActionListener { _, action, _ ->
      if (action == EditorInfo.IME_ACTION_DONE) {
        add(text.text.toString())
        true
      } else {
        false
      }
    }
    text.requestFocus()
  }

  private fun add(input: String) {
    val title = input.trim()
    if (title.isEmpty()) return finish()
    val id = UUID.randomUUID().toString()
    val prefs = HomeWidgetPlugin.getData(this)

    val pending = runCatching { JSONArray(prefs.getString(NEW_KEY, "[]")) }.getOrElse { JSONArray() }
    pending.put(JSONObject().put("id", id).put("t", title))
    val editor = prefs.edit().putString(NEW_KEY, pending.toString())

    // 위젯 할 일 맨 위에 바로 보이게
    prefs.getString(DATA_KEY, null)?.let { raw ->
      runCatching { JSONObject(raw) }.getOrNull()?.let { json ->
        val old = json.optJSONArray("todos") ?: JSONArray()
        val todos = JSONArray().put(JSONObject().put("id", id).put("t", title))
        for (i in 0 until old.length()) todos.put(old.get(i))
        json.put("todos", todos)
        json.put("todoCount", json.optInt("todoCount") + 1)
        editor.putString(DATA_KEY, json.toString())
      }
    }
    editor.commit()

    val manager = AppWidgetManager.getInstance(this)
    val ids = manager.getAppWidgetIds(ComponentName(this, TodayWidgetProvider::class.java))
    sendBroadcast(
        Intent(this, TodayWidgetProvider::class.java)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
    )

    // 서버에 보내기 (앱을 한 번도 안 열었으면 콜백이 없어서 넘어가고, 앱을 열 때 들어간다)
    runCatching {
      val loader = FlutterInjector.instance().flutterLoader()
      loader.startInitialization(this)
      loader.ensureInitializationComplete(this, null)
      val uri = Uri.parse("justboard://note?id=$id&t=" + Uri.encode(title))
      HomeWidgetBackgroundWorker.enqueueWork(this, Intent().setData(uri))
    }
    finish()
  }

  companion object {
    private const val DATA_KEY = "today_widget"
    private const val NEW_KEY = "widget_new_notes"
  }
}
