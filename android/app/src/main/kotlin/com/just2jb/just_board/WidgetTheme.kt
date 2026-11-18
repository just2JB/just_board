package com.just2jb.just_board

import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Build
import android.widget.RemoteViews

/**
 * 위젯 색: 배경색과 포인트 색. 앱의 위젯 설정(lib/mobile/home_widget_sync.dart)에서 고른다.
 * 안 골랐으면 앱 기본색 (카드 #151515, 흑백 테마의 흰색 #F2F2F2).
 */
class WidgetTheme(prefs: SharedPreferences) {
  val background: Int = parse(prefs.getString(BG_KEY, null), DEFAULT_BG)
  val accent: Int = parse(prefs.getString(ACCENT_KEY, null), DEFAULT_ACCENT)

  /** 포인트 색 위에 올리는 글자색: 흰색처럼 밝은 포인트면 어둡게 */
  val onAccent: Int =
      if (Color.luminance(accent) > 0.5f) Color.parseColor("#111113") else Color.WHITE

  /** 둥근 칩 · 버튼 · 체크 칸 같은 배경 그림을 포인트 색으로 (그림의 투명도는 그대로) */
  fun tint(views: RemoteViews, viewId: Int, color: Int = accent) {
    if (Build.VERSION.SDK_INT >= 31) {
      views.setColorStateList(viewId, "setBackgroundTintList", ColorStateList.valueOf(color))
    }
  }

  companion object {
    private const val BG_KEY = "widget_bg_color"
    private const val ACCENT_KEY = "widget_accent"
    private val DEFAULT_BG = Color.parseColor("#151515")
    private val DEFAULT_ACCENT = Color.parseColor("#F2F2F2")

    private fun parse(raw: String?, fallback: Int): Int =
        raw?.let { runCatching { Color.parseColor(it) }.getOrNull() } ?: fallback
  }
}
