package com.just2jb.just_board

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StrikethroughSpan
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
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
      views.setOnClickPendingIntent(R.id.todos_add, quickMemoIntent(context))
      fill(context, views, id, raw, System.currentTimeMillis())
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

    // 1) 바로: 체크 표시(☑ + 취소선)로 바꾸고 체크 목록에 쌓는다. 서버를 기다리지 않는다
    val done = runCatching { JSONArray(prefs.getString(DONE_KEY, "[]")) }.getOrElse { JSONArray() }
    done.put(noteId)
    prefs.edit().putString(DONE_KEY, done.toString()).commit()
    editTodos(prefs, noteId) { it.put("x", true) }
    redraw(context, prefs)

    // 서버에 보내기는 Dart 쪽에서. 앱을 한 번도 안 열었으면 콜백이 없어서 그냥 넘어간다
    runCatching {
      val loader = FlutterInjector.instance().flutterLoader()
      loader.startInitialization(context)
      loader.ensureInitializationComplete(context, null)
      HomeWidgetBackgroundWorker.enqueueWork(context, Intent().setData(uri))
    }

    // 2) 잠깐 체크된 모습을 보여 준 뒤 목록에서 빼면 아래 줄이 올라온다
    val pending = goAsync()
    Handler(Looper.getMainLooper()).postDelayed({
      try {
        editTodos(prefs, noteId, remove = true) {}
        redraw(context, prefs)
      } finally {
        pending.finish()
      }
    }, CHECK_HOLD_MS)
  }

  /** 위젯 JSON의 할 일 하나를 고치거나 뺀다 */
  private fun editTodos(
      prefs: SharedPreferences,
      noteId: String,
      remove: Boolean = false,
      change: (JSONObject) -> Unit,
  ) {
    val json = prefs.getString(DATA_KEY, null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return
    val todos = json.optJSONArray("todos") ?: return
    val out = JSONArray()
    var removed = false
    for (i in 0 until todos.length()) {
      val t = todos.getJSONObject(i)
      if (t.optString("id") != noteId) out.put(t)
      else if (remove) removed = true
      else out.put(t.also(change))
    }
    json.put("todos", out)
    if (removed) json.put("todoCount", maxOf(0, json.optInt("todoCount") - 1))
    prefs.edit().putString(DATA_KEY, json.toString()).commit()
  }

  private fun redraw(context: Context, prefs: SharedPreferences) {
    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
    onUpdate(context, manager, ids, prefs)
  }

  private fun quickMemoIntent(context: Context): PendingIntent =
      PendingIntent.getActivity(
          context,
          3,
          Intent(context, QuickMemoActivity::class.java)
              .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
          PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )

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

  private fun fill(context: Context, views: RemoteViews, widgetId: Int, raw: String?, now: Long) {
    val today = startOfDay(now)
    views.setTextViewText(R.id.widget_date, koreanDate(now))
    views.setTextViewText(R.id.widget_next, "")

    val json = raw?.let { runCatching { JSONObject(it) }.getOrNull() }
    if (json == null) return message(views, "앱을 한 번 열면 오늘 일정이 여기 떠")
    if (json.optBoolean("login")) return message(views, "앱에서 로그인하면 일정이 떠")
    views.setViewVisibility(R.id.widget_message, View.GONE)
    views.setViewVisibility(R.id.widget_body, View.VISIBLE)

    // 앱이 넘긴 날부터 며칠 지났는지. 지난 날 일정은 버리고 남은 날을 앞으로 당긴다
    val shift = daysBetween(json.optLong("day"), today)
    val byDay = sortedMapOf<Int, MutableList<Event>>()
    val all = json.optJSONArray("events") ?: JSONArray()
    for (i in 0 until all.length()) {
      val e = all.getJSONObject(i)
      val day = e.optInt("o") - shift
      if (day < 0) continue
      byDay.getOrPut(day) { mutableListOf() }
          .add(Event(e.optLong("s"), e.optLong("e"), e.optString("t"), e.optBoolean("a")))
    }

    // 오늘: 하루 종일 일정 + 아직 안 끝난 일정
    val todayAll = byDay.remove(0).orEmpty()
    val left = todayAll.filter { it.allDay || it.end > now }
    val next = left.firstOrNull { !it.allDay }
    if (next != null) {
      views.setTextViewText(R.id.widget_next, if (next.start <= now) "진행 중" else timeUntil(next.start, now))
    }

    val lines = mutableListOf<CharSequence>()
    if (left.isNotEmpty()) left.forEach { lines.add(eventLine(it)) }
    else lines.add(muted(if (todayAll.isEmpty()) "오늘 일정 없음" else "오늘 일정 끝"))
    for ((day, list) in byDay) {
      lines.add(header(dayLabel(addDays(today, day), day)))
      list.forEach { lines.add(eventLine(it)) }
    }
    if (byDay.isEmpty() && shift < WIDGET_DAYS) lines.add(muted("2주 동안 다른 일정 없음"))
    if (shift > 0) lines.add(muted("앱을 열면 새로 받아 와"))

    val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setViewTypeCount(1)
    for ((i, line) in lines.withIndex()) {
      val row = RemoteViews(context.packageName, R.layout.widget_event_item)
      row.setTextViewText(R.id.event_item, line)
      row.setOnClickFillInIntent(R.id.event_item, Intent())
      items.addItem(i.toLong(), row)
    }
    RemoteViewsCompat.setRemoteAdapter(context, views, widgetId, R.id.events_list, items.build())
    // 목록 줄을 눌러도 앱이 열리게 (목록은 위젯 전체 클릭을 가로챈다)
    views.setPendingIntentTemplate(R.id.events_list, openTemplate(context))

    val todos = json.optJSONArray("todos") ?: JSONArray()
    val total = maxOf(json.optInt("todoCount"), todos.length())
    val open = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
    // 칸이 모자라면 마지막 줄은 "+N개 더"
    val overflow = total > TODO_ROWS.size
    for ((i, ids) in TODO_ROWS.withIndex()) {
      val (row, box, text) = ids
      val t = todos.optJSONObject(i)
      when {
        overflow && i == TODO_ROWS.lastIndex -> {
          views.setViewVisibility(box, View.GONE)
          views.setTextViewText(text, muted("+${total - TODO_ROWS.size + 1}개 더"))
          views.setOnClickPendingIntent(text, open)
        }
        t == null && i == 0 -> {
          views.setViewVisibility(box, View.GONE)
          views.setTextViewText(text, muted("다 했어"))
          views.setOnClickPendingIntent(text, open)
        }
        t == null -> {
          views.setViewVisibility(row, View.GONE)
          continue
        }
        else -> {
          val noteId = t.optString("id")
          val done = t.optBoolean("x")
          views.setViewVisibility(box, View.VISIBLE)
          // 앱과 같은 둥근 네모. 체크하면 보라로 채우고 ✓
          views.setTextViewText(box, if (done) "✓" else "")
          views.setInt(box, "setBackgroundResource", if (done) R.drawable.widget_check_on else R.drawable.widget_check_off)
          views.setTextViewText(text, if (done) checked(t.optString("t")) else t.optString("t"))
          // 네모 칸: 체크 (방금 체크한 건 다시 안 눌림)
          views.setOnClickPendingIntent(
              box,
              if (done || noteId.isEmpty()) open else doneIntent(context, noteId),
          )
          // 글자: 앱에서 그 메모를 연다
          views.setOnClickPendingIntent(
              text,
              if (noteId.isEmpty()) open
              else HomeWidgetLaunchIntent.getActivity(
                  context,
                  MainActivity::class.java,
                  Uri.parse("justboard://open?id=" + Uri.encode(noteId)),
              ),
          )
        }
      }
      views.setViewVisibility(row, View.VISIBLE)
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

  private fun eventLine(e: Event): CharSequence =
      accent(if (e.allDay) "종일 " else "${hhmm(e.start)} ", e.title)

  private fun accent(prefix: String, rest: String): CharSequence =
      SpannableStringBuilder(prefix + rest).apply {
        setSpan(ForegroundColorSpan(ACCENT), 0, prefix.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  private fun header(text: String): CharSequence =
      SpannableStringBuilder(text).apply {
        setSpan(ForegroundColorSpan(MUTED), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        setSpan(RelativeSizeSpan(0.85f), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  /** 목록 줄 클릭용. 줄마다 빈 fill-in을 붙이므로 변경 가능한 PendingIntent여야 한다 */
  private fun openTemplate(context: Context): PendingIntent {
    val intent =
        Intent(context, MainActivity::class.java)
            .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    var flags = PendingIntent.FLAG_UPDATE_CURRENT
    if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
    return PendingIntent.getActivity(context, 1, intent, flags)
  }

  /** 방금 체크한 할 일 제목: 취소선, 흐리게 (☑는 네모 칸에) */
  private fun checked(title: String): CharSequence =
      SpannableStringBuilder(title).apply {
        setSpan(ForegroundColorSpan(MUTED), 0, title.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        setSpan(StrikethroughSpan(), 0, title.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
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
    private const val CHECK_HOLD_MS = 700L // 체크된 모습을 보여 주는 시간
    private const val WIDGET_DAYS = 14

    /** 할 일 줄: (줄, 네모 칸, 글자) */
    private val TODO_ROWS = listOf(
        Triple(R.id.td0, R.id.td0_box, R.id.td0_text),
        Triple(R.id.td1, R.id.td1_box, R.id.td1_text),
        Triple(R.id.td2, R.id.td2_box, R.id.td2_text),
        Triple(R.id.td3, R.id.td3_box, R.id.td3_text),
    ) // home_widget_sync.dart의 widgetDays

    /** 두 날(각 0시) 사이 일수 */
    fun daysBetween(from: Long, to: Long): Int = Math.round((to - from) / 86_400_000.0).toInt()

    /** 내일 · 11.8 일 / 11.10 화 */
    fun dayLabel(day: Long, offset: Int): String {
      val c = cal(day)
      val date = "${c.get(Calendar.MONTH) + 1}.${c.get(Calendar.DAY_OF_MONTH)} ${WEEKDAYS[c.get(Calendar.DAY_OF_WEEK) - 1]}"
      return if (offset == 1) "내일 · $date" else date
    }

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
