package com.just2jb.just_board

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * 홈 화면 달력 위젯: 이번 달 칸에 그날 일정 수만큼 진한 점 (앱 달력과 같은 규칙).
 *
 * 앱(lib/mobile/home_widget_sync.dart)이 이번 달 1일부터 두 달치 일정 개수를 넘긴다.
 * 그릴 때 지금 날짜로 이번 달을 정해서, 앱을 안 열어도 달이 바뀌면 다음 달로 넘어간다.
 */
class MonthWidgetProvider : HomeWidgetProvider() {

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val json = widgetData.getString(DATA_KEY, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
    val alpha = widgetData.getString(ALPHA_KEY, null)?.toIntOrNull() ?: TodayWidgetProvider.DEFAULT_ALPHA
    val now = System.currentTimeMillis()
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.widget_month)
      views.setInt(R.id.month_bg, "setImageAlpha", alpha.coerceIn(0, 255))
      views.setOnClickPendingIntent(
          R.id.month_root,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
      )
      fill(context, views, id, json?.optJSONObject("cal"), now)
      appWidgetManager.updateAppWidget(id, views)
    }
  }

  private fun fill(context: Context, views: RemoteViews, widgetId: Int, cal: JSONObject?, now: Long) {
    val today = TodayWidgetProvider.startOfDay(now)
    val c = Calendar.getInstance().apply { timeInMillis = today }
    val year = c.get(Calendar.YEAR)
    val month = c.get(Calendar.MONTH)
    views.setTextViewText(R.id.month_title, "${year}년 ${month + 1}월")

    // 이번 달 1일과 그 주 일요일
    val first = Calendar.getInstance().apply {
      timeInMillis = today
      set(Calendar.DAY_OF_MONTH, 1)
    }
    val lead = first.get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY // 일요일 시작
    val daysInMonth = first.getActualMaximum(Calendar.DAY_OF_MONTH)
    val weeks = (lead + daysInMonth + 6) / 7

    val start = cal?.optLong("start") ?: 0L
    val counts = cal?.optJSONArray("counts") ?: JSONArray()
    val ddays = mutableSetOf<Int>()
    cal?.optJSONArray("ddays")?.let { for (i in 0 until it.length()) ddays.add(it.getInt(i)) }

    val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setViewTypeCount(1)
    for (cell in 0 until weeks * 7) {
      val dayNum = cell - lead + 1
      val row = RemoteViews(context.packageName, R.layout.widget_month_day)
      if (dayNum < 1 || dayNum > daysInMonth) {
        row.setTextViewText(R.id.day_num, "")
        row.setTextViewText(R.id.day_dot, "")
        row.setInt(R.id.day_cell, "setBackgroundResource", 0)
      } else {
        val day = TodayWidgetProvider.addDays(first.timeInMillis, dayNum - 1)
        val index = if (start == 0L) -1 else TodayWidgetProvider.daysBetween(start, day)
        val count = if (index in 0 until counts.length()) counts.optInt(index) else 0
        val isToday = day == today
        val isDDay = index in ddays

        row.setTextViewText(R.id.day_num, dayNum.toString())
        row.setTextColor(
            R.id.day_num,
            when {
              day < today -> MUTED // 지난 날은 흐리게
              cell % 7 == 0 -> SUNDAY
              else -> TEXT
            },
        )
        if (isToday) row.setTextViewText(R.id.day_num, bold(dayNum.toString()))
        row.setInt(R.id.day_cell, "setBackgroundResource", if (isToday) R.drawable.widget_today_cell else 0)

        // 점: 디데이는 크게 보라, 아니면 일정 수만큼 진하게. 없으면 빈칸(높이는 유지)
        row.setTextViewText(R.id.day_dot, if (isDDay || count > 0) "●" else " ")
        row.setTextViewTextSize(R.id.day_dot, TypedValue.COMPLEX_UNIT_SP, if (isDDay) 7f else 5f)
        row.setTextColor(R.id.day_dot, if (isDDay) ACCENT else busyColor(count))
      }
      row.setOnClickFillInIntent(R.id.day_cell, Intent())
      items.addItem(cell.toLong(), row)
    }
    RemoteViewsCompat.setRemoteAdapter(context, views, widgetId, R.id.month_grid, items.build())
    views.setPendingIntentTemplate(R.id.month_grid, openTemplate(context))
  }

  private fun bold(text: String): CharSequence =
      android.text.SpannableString(text).apply {
        setSpan(android.text.style.StyleSpan(Typeface.BOLD), 0, text.length, android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  /** 앱의 busyLevel과 같다: 1개면 0.3, 5개 이상이면 1 */
  private fun busyColor(count: Int): Int {
    if (count <= 0) return Color.TRANSPARENT
    val t = (minOf(count, BUSY_FULL) - 1).toFloat() / (BUSY_FULL - 1)
    val a = ((0.3f + 0.7f * t) * 255).toInt()
    return Color.argb(a, 0xF2, 0xF2, 0xF2)
  }

  private fun openTemplate(context: Context): PendingIntent {
    val intent =
        Intent(context, MainActivity::class.java)
            .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    var flags = PendingIntent.FLAG_UPDATE_CURRENT
    if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
    return PendingIntent.getActivity(context, 2, intent, flags)
  }

  companion object {
    private const val DATA_KEY = "today_widget"
    private const val ALPHA_KEY = "widget_bg_alpha"
    private const val BUSY_FULL = 5
    private val TEXT = Color.parseColor("#F2F2F2")
    private val MUTED = Color.parseColor("#5A5A60")
    private val SUNDAY = Color.parseColor("#FF8A80")
    private val ACCENT = Color.parseColor("#A78BFA")
  }
}
