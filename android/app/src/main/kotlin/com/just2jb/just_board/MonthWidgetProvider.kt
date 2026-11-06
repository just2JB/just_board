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
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.util.Calendar

/**
 * 홈 화면 달력 위젯: 한 달, 일요일 시작, 칸마다 일정 이름 (구글 캘린더 위젯처럼).
 *
 * 앱(lib/mobile/home_widget_sync.dart)이 지난달 1일부터 석 달 뒤까지 날마다 일정 제목을 넘긴다.
 * ‹ › 는 보는 달을 바꾸고(앱 없이 위젯 안에서), 제목을 누르면 이번 달, + 는 앱의 일정 추가를 연다.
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
    val shift = widgetData.getInt(SHIFT_KEY, 0)
    val theme = WidgetTheme(widgetData)
    val now = System.currentTimeMillis()
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.widget_month)
      views.setInt(R.id.month_bg, "setImageAlpha", alpha.coerceIn(0, 255))
      views.setInt(R.id.month_bg, "setColorFilter", theme.background)
      theme.tint(views, R.id.month_add)
      views.setTextColor(R.id.month_add, theme.onAccent)
      views.setOnClickPendingIntent(R.id.month_prev, navIntent(context, -1))
      views.setOnClickPendingIntent(R.id.month_next, navIntent(context, 1))
      views.setOnClickPendingIntent(R.id.month_title_box, navIntent(context, 0))
      views.setOnClickPendingIntent(
          R.id.month_add,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("justboard://add")),
      )
      // 위젯 세로 크기(dp). 칸 높이와 칸에 넣을 일정 수를 여기에 맞춘다
      // 위젯 세로 크기(dp). 삼성 홈은 위젯 전체를 줄여 그리지만 안쪽 dp도 같이 줄어서 이 값 그대로 쓴다
      val height =
          appWidgetManager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
      fill(context, views, id, json?.optJSONObject("cal"), now, shift, if (height > 0) height else 380, theme)
      appWidgetManager.updateAppWidget(id, views)
    }
  }

  /** ‹ › 와 제목: 보는 달을 바꾸고 바로 다시 그린다 */
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != ACTION_NAV) return super.onReceive(context, intent)
    val step = intent.getIntExtra("step", 0)
    val prefs = HomeWidgetPlugin.getData(context)
    val shift = if (step == 0) 0 else (prefs.getInt(SHIFT_KEY, 0) + step).coerceIn(MIN_SHIFT, MAX_SHIFT)
    prefs.edit().putInt(SHIFT_KEY, shift).commit()
    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, MonthWidgetProvider::class.java))
    onUpdate(context, manager, ids, prefs)
  }

  private fun navIntent(context: Context, step: Int): PendingIntent {
    val intent =
        Intent(context, MonthWidgetProvider::class.java).setAction(ACTION_NAV).putExtra("step", step)
    return PendingIntent.getBroadcast(
        context,
        10 + step, // 버튼마다 따로
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
  }

  private fun fill(
      context: Context,
      views: RemoteViews,
      widgetId: Int,
      cal: JSONObject?,
      now: Long,
      shift: Int,
      heightDp: Int,
      theme: WidgetTheme,
  ) {
    val today = TodayWidgetProvider.startOfDay(now)
    // 보는 달 1일
    val first = Calendar.getInstance().apply {
      timeInMillis = today
      set(Calendar.DAY_OF_MONTH, 1)
      add(Calendar.MONTH, shift)
    }
    val year = first.get(Calendar.YEAR)
    views.setTextViewText(R.id.month_title, "${first.get(Calendar.MONTH) + 1}월")
    views.setTextViewText(R.id.month_sub, if (shift == 0) "${year}년" else "${year}년 · 눌러서 이번 달")
    views.setTextColor(R.id.month_prev, if (shift > MIN_SHIFT) NAV else NAV_OFF)
    views.setTextColor(R.id.month_next, if (shift < MAX_SHIFT) NAV else NAV_OFF)

    val lead = first.get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY // 일요일 시작
    val daysInMonth = first.getActualMaximum(Calendar.DAY_OF_MONTH)
    val weeks = (lead + daysInMonth + 6) / 7
    val gridStart = TodayWidgetProvider.addDays(first.timeInMillis, -lead)

    // 한 줄(한 주) 높이는 위젯 높이를 주 수로 나눈 것으로 고정. 칩은 그 안에 들어가는 만큼
    val rowDp = maxOf(MIN_ROW_DP, (heightDp - HEADER_DP) / weeks)
    val fit = ((rowDp - DAY_NUM_DP) / CHIP_DP).coerceIn(0, CHIPS.size)

    val start = cal?.optLong("start") ?: 0L
    val days = cal?.optJSONObject("days")

    fun entryOf(day: Long): JSONObject? =
        if (start == 0L || days == null) null
        else days.optJSONObject(TodayWidgetProvider.daysBetween(start, day).toString())
    val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setViewTypeCount(1)
    for (cell in 0 until weeks * 7) {
      val day = TodayWidgetProvider.addDays(gridStart, cell)
      val c = Calendar.getInstance().apply { timeInMillis = day }
      val inMonth = c.get(Calendar.MONTH) == first.get(Calendar.MONTH)
      val isToday = day == today
      val row = RemoteViews(context.packageName, R.layout.widget_month_day)

      row.setTextViewText(R.id.day_num, c.get(Calendar.DAY_OF_MONTH).toString())
      row.setTextColor(
          R.id.day_num,
          when {
            isToday -> TODAY_TEXT
            !inMonth -> OTHER_MONTH
            cell % 7 == 0 -> SUNDAY
            else -> TEXT
          },
      )
      row.setInt(R.id.day_num, "setBackgroundResource", if (isToday) R.drawable.widget_today_cell else 0)
      if (isToday) theme.tint(row, R.id.day_num)

      val entry = entryOf(day)
      val chips = entry?.optJSONArray("e")
      val total = entry?.optInt("n") ?: 0
      // 들어가는 만큼 칩, 못 보여 준 개수는 날짜 옆에 +N
      val shown = minOf(total, fit)
      for ((i, chipId) in CHIPS.withIndex()) {
        val chip = if (i < shown) chips?.optJSONArray(i) else null
        if (chip == null) {
          row.setViewVisibility(chipId, View.GONE)
          continue
        }
        row.setTextViewText(chipId, chip.optString(0))
        // 다른 달 날짜는 흐린 칩
        val timed = chip.optInt(1) == 0
        row.setInt(
            chipId,
            "setBackgroundResource",
            when {
              timed && inMonth -> R.drawable.widget_chip_purple
              timed -> R.drawable.widget_chip_purple_dim
              inMonth -> R.drawable.widget_chip_teal
              else -> R.drawable.widget_chip_teal_dim
            },
        )
        // 시간 있는 일정 칩은 포인트 색 (흐린 칩은 그림 자체가 반투명이라 그대로 흐리게)
        if (timed) theme.tint(row, chipId)
        row.setTextColor(
            chipId,
            when {
              !inMonth -> OTHER_CHIP_TEXT
              timed -> theme.onAccent
              else -> Color.WHITE
            },
        )
        row.setViewVisibility(chipId, View.VISIBLE)
      }
      if (total > shown) {
        row.setTextViewText(R.id.day_more, "+${total - shown}")
        row.setViewVisibility(R.id.day_more, View.VISIBLE)
      } else {
        row.setViewVisibility(R.id.day_more, View.GONE)
      }
      if (Build.VERSION.SDK_INT >= 31) {
        row.setViewLayoutHeight(R.id.day_cell, rowDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
      }

      row.setOnClickFillInIntent(R.id.day_cell, Intent())
      items.addItem(cell.toLong(), row)
    }
    RemoteViewsCompat.setRemoteAdapter(context, views, widgetId, R.id.month_grid, items.build())
    views.setPendingIntentTemplate(R.id.month_grid, openTemplate(context))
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
    private const val ACTION_NAV = "com.just2jb.just_board.WIDGET_MONTH_NAV"
    private const val DATA_KEY = "today_widget"
    private const val ALPHA_KEY = "widget_bg_alpha"
    private const val SHIFT_KEY = "month_shift"

    // 앱이 넘기는 범위: 지난달 ~ 석 달 뒤 (home_widget_sync.dart의 calendar)
    private const val MIN_SHIFT = -1
    private const val MAX_SHIFT = 3

    // 높이 계산용 (dp): 제목 + 요일 줄 + 위아래 여백, 날짜 숫자 줄, 칩 한 개
    // 갤럭시 A54 화면에서 잰 값
    private const val HEADER_DP = 100
    private const val DAY_NUM_DP = 25
    private const val CHIP_DP = 15
    private const val MIN_ROW_DP = 32

    private val CHIPS = intArrayOf(
        R.id.chip0, R.id.chip1, R.id.chip2, R.id.chip3,
        R.id.chip4, R.id.chip5, R.id.chip6, R.id.chip7,
    )
    private val TEXT = Color.parseColor("#F2F2F2")
    private val OTHER_MONTH = Color.parseColor("#6B6B72")
    private val OTHER_CHIP_TEXT = Color.argb(170, 255, 255, 255) // 흐린 칩 위에서도 읽히게
    private val SUNDAY = Color.parseColor("#FF8A80")
    private val TODAY_TEXT = Color.parseColor("#0B0B0C")
    private val NAV = Color.parseColor("#C8C8CC")
    private val NAV_OFF = Color.parseColor("#4A4A50")
  }
}
