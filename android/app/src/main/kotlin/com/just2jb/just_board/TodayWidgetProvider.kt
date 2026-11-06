package com.just2jb.just_board

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundWorker
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import io.flutter.FlutterInjector
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * 홈 화면 위젯: 오늘 남은 일정과 안 끝난 할 일.
 *
 * 앱(lib/mobile/home_widget_sync.dart)이 오늘 · 내일 일정을 통째로 넘기고,
 * 여기서 그릴 때마다 지금 시각으로 끝난 일정을 걸러 낸다.
 * 그래서 앱을 안 열어도 일정이 끝나면 위젯에서 사라지고, 자정이 지나면 내일 일정이 오늘이 된다.
 */
class TodayWidgetProvider : HomeWidgetProvider() {

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val raw = widgetData.getString("today_widget", null)
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.widget_today)
      views.setOnClickPendingIntent(
          R.id.widget_root,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
      )
      // 배경 불투명도 0~255. 앱에서 정하고, 안 정했으면 살짝 비치게
      val alpha = widgetData.getString(ALPHA_KEY, null)?.toIntOrNull() ?: DEFAULT_ALPHA
      views.setInt(R.id.widget_bg, "setImageAlpha", alpha.coerceIn(0, 255))
      fill(context, views, raw, System.currentTimeMillis())
      appWidgetManager.updateAppWidget(id, views)
    }
  }

  /**
   * 할 일 줄을 누르면: 위젯에서 바로 빼고(앱을 기다리지 않음) 체크 목록에 쌓은 다음,
   * 앱의 Dart 코드(widgetTapped)를 뒤에서 깨워 서버에 보내게 한다.
   */
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != ACTION_DONE) return super.onReceive(context, intent)
    val uri = intent.data ?: return
    val noteId = uri.getQueryParameter("id") ?: return
    val prefs = HomeWidgetPlugin.getData(context)

    val done = runCatching { JSONArray(prefs.getString(DONE_KEY, "[]")) }.getOrElse { JSONArray() }
    done.put(noteId)
    val editor = prefs.edit().putString(DONE_KEY, done.toString())
    prefs.getString(DATA_KEY, null)?.let { raw ->
      runCatching { JSONObject(raw) }.getOrNull()?.let { json ->
        val todos = json.optJSONArray("todos") ?: JSONArray()
        val left = JSONArray()
        var removed = false
        for (i in 0 until todos.length()) {
          val t = todos.getJSONObject(i)
          if (t.optString("id") == noteId) removed = true else left.put(t)
        }
        json.put("todos", left)
        if (removed) json.put("todoCount", maxOf(0, json.optInt("todoCount") - 1))
        editor.putString(DATA_KEY, json.toString())
      }
    }
    editor.commit()

    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
    onUpdate(context, manager, ids, prefs)

    // 서버에 보내기는 Dart 쪽에서. 앱을 한 번도 안 열었으면 콜백이 없어서 그냥 넘어간다
    runCatching {
      val loader = FlutterInjector.instance().flutterLoader()
      loader.startInitialization(context)
      loader.ensureInitializationComplete(context, null)
      HomeWidgetBackgroundWorker.enqueueWork(context, Intent().setData(uri))
    }
  }

  private fun doneIntent(context: Context, noteId: String): PendingIntent {
    val intent =
        Intent(context, TodayWidgetProvider::class.java)
            .setAction(ACTION_DONE)
            .setData(Uri.parse("justboard://done?id=" + Uri.encode(noteId)))
    return PendingIntent.getBroadcast(
        context,
        0,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
  }

  private fun fill(context: Context, views: RemoteViews, raw: String?, now: Long) {
    val today = startOfDay(now)
    views.setTextViewText(R.id.widget_date, koreanDate(now))
    views.setTextViewText(R.id.widget_next, "")

    val json = raw?.let { runCatching { JSONObject(it) }.getOrNull() }
    if (json == null) return message(views, "앱을 한 번 열면 오늘 일정이 여기 떠")
    if (json.optBoolean("login")) return message(views, "앱에서 로그인하면 일정이 떠")
    views.setViewVisibility(R.id.widget_message, View.GONE)
    views.setViewVisibility(R.id.widget_body, View.VISIBLE)

    // 앱이 넘긴 날과 오늘이 다르면: 하루 지났으면 '내일' 일정이 오늘 일정
    val dataDay = json.optLong("day")
    val all = json.optJSONArray("events") ?: JSONArray()
    val (todayKey, tomorrowKey) =
        when (dataDay) {
          today -> false to true
          addDays(today, -1) -> true to null
          else -> null to null // 이틀 넘게 앱을 안 열었다
        }
    val todayEvents = events(all, todayKey)
    val tomorrowEvents = events(all, tomorrowKey)

    // 하루 종일 일정 + 아직 안 끝난 일정
    val left = todayEvents.filter { it.allDay || it.end > now }
    val next = left.firstOrNull { !it.allDay }
    if (next != null) {
      views.setTextViewText(R.id.widget_next, if (next.start <= now) "진행 중" else timeUntil(next.start, now))
    }

    val evRows = intArrayOf(R.id.ev0, R.id.ev1, R.id.ev2, R.id.ev3)
    val evLines = mutableListOf<CharSequence>()
    when {
      left.isNotEmpty() -> left.forEach { evLines.add(eventLine(it)) }
      todayKey == null -> evLines.add(muted("앱을 열면 새로 받아 와"))
      else -> {
        evLines.add(muted(if (todayEvents.isEmpty()) "오늘 일정 없음" else "오늘 일정 끝"))
        tomorrowEvents.firstOrNull { !it.allDay }?.let {
          evLines.add(muted("내일 ${hhmm(it.start)} ${it.title}"))
        }
      }
    }
    rows(views, evRows, evLines, left.size)

    val todos = json.optJSONArray("todos") ?: JSONArray()
    val tdRows = intArrayOf(R.id.td0, R.id.td1, R.id.td2, R.id.td3)
    val tdLines = mutableListOf<CharSequence>()
    for (i in 0 until todos.length()) {
      val t = todos.getJSONObject(i)
      tdLines.add(accent("☐ ", t.optString("t")))
    }
    if (tdLines.isEmpty()) tdLines.add(muted("다 했어"))
    val total = json.optInt("todoCount")
    rows(views, tdRows, tdLines, total)

    // 할 일 줄을 누르면 체크. "+N개 더"와 빈 줄은 위젯 전체처럼 앱을 연다
    val overflow = maxOf(total, tdLines.size) > tdRows.size
    val open = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
    for ((i, row) in tdRows.withIndex()) {
      val noteId = todos.optJSONObject(i)?.optString("id")
      val isOverflowRow = overflow && i == tdRows.lastIndex
      views.setOnClickPendingIntent(
          row,
          if (noteId.isNullOrEmpty() || isOverflowRow) open else doneIntent(context, noteId),
      )
    }
  }

  /** 줄이 칸보다 많으면 마지막 칸을 "+N개 더"로 */
  private fun rows(views: RemoteViews, ids: IntArray, lines: List<CharSequence>, total: Int) {
    val count = maxOf(total, lines.size)
    for ((i, id) in ids.withIndex()) {
      val text: CharSequence? =
          when {
            i == ids.lastIndex && count > ids.size -> muted("+${count - ids.size + 1}개 더")
            else -> lines.getOrNull(i)
          }
      if (text == null) {
        views.setViewVisibility(id, View.GONE)
      } else {
        views.setTextViewText(id, text)
        views.setViewVisibility(id, View.VISIBLE)
      }
    }
  }

  private fun message(views: RemoteViews, text: String) {
    views.setTextViewText(R.id.widget_message, text)
    views.setViewVisibility(R.id.widget_message, View.VISIBLE)
    views.setViewVisibility(R.id.widget_body, View.GONE)
  }

  private data class Event(val start: Long, val end: Long, val title: String, val allDay: Boolean)

  /** tomorrow: false면 오늘 것, true면 내일 것, null이면 없음 */
  private fun events(all: JSONArray, tomorrow: Boolean?): List<Event> {
    if (tomorrow == null) return emptyList()
    val out = mutableListOf<Event>()
    for (i in 0 until all.length()) {
      val e = all.getJSONObject(i)
      if (e.optBoolean("n") != tomorrow) continue
      out.add(Event(e.optLong("s"), e.optLong("e"), e.optString("t"), e.optBoolean("a")))
    }
    return out
  }

  private fun eventLine(e: Event): CharSequence =
      accent(if (e.allDay) "종일 " else "${hhmm(e.start)} ", e.title)

  private fun accent(prefix: String, rest: String): CharSequence =
      SpannableStringBuilder(prefix + rest).apply {
        setSpan(ForegroundColorSpan(ACCENT), 0, prefix.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  private fun muted(text: String): CharSequence =
      SpannableStringBuilder(text).apply {
        setSpan(ForegroundColorSpan(MUTED), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  companion object {
    private const val ACTION_DONE = "com.just2jb.just_board.WIDGET_TODO_DONE"
    private const val DATA_KEY = "today_widget"
    private const val DONE_KEY = "widget_done"
    private const val ALPHA_KEY = "widget_bg_alpha"
    const val DEFAULT_ALPHA = 242 // 95%
    private val ACCENT = Color.parseColor("#A78BFA")
    private val MUTED = Color.parseColor("#8A8A90")
    private val WEEKDAYS = arrayOf("일", "월", "화", "수", "목", "금", "토")

    private fun cal(ms: Long) = Calendar.getInstance().apply { timeInMillis = ms }

    fun startOfDay(ms: Long): Long =
        cal(ms)
            .apply {
              set(Calendar.HOUR_OF_DAY, 0)
              set(Calendar.MINUTE, 0)
              set(Calendar.SECOND, 0)
              set(Calendar.MILLISECOND, 0)
            }
            .timeInMillis

    fun addDays(day: Long, n: Int): Long = cal(day).apply { add(Calendar.DAY_OF_MONTH, n) }.timeInMillis

    /** 11월 7일 토요일 (앱 제목 줄과 같은 모양) */
    fun koreanDate(ms: Long): String {
      val c = cal(ms)
      return "${c.get(Calendar.MONTH) + 1}월 ${c.get(Calendar.DAY_OF_MONTH)}일 " +
          "${WEEKDAYS[c.get(Calendar.DAY_OF_WEEK) - 1]}요일"
    }

    fun hhmm(ms: Long): String {
      val c = cal(ms)
      return "%02d:%02d".format(c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE))
    }

    /** 25분 뒤, 3시간 뒤 (앱의 timeUntil과 같다) */
    fun timeUntil(target: Long, now: Long): String {
      val m = (target - now) / 60000
      return when {
        m < 1 -> "곧 시작"
        m < 60 -> "${m}분 뒤"
        else -> "${m / 60}시간 뒤"
      }
    }
  }
}
