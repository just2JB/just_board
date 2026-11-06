package com.just2jb.just_board

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * 위젯 할 일 목록의 줄을 눌렀을 때 거쳐 가는 보이지 않는 화면.
 *
 * 스크롤 목록은 줄마다 다른 PendingIntent를 못 달고 하나(템플릿)에 주소만 바꿔 끼운다.
 * 체크(justboard://done)는 위젯에 넘기고 바로 닫고, 메모 열기(justboard://open)는 앱을 연다.
 */
class WidgetActionActivity : Activity() {

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    val uri = intent?.data
    when (uri?.host) {
      "done" ->
          sendBroadcast(
              Intent(this, TodayWidgetProvider::class.java)
                  .setAction(TodayWidgetProvider.ACTION_DONE)
                  .setData(uri)
          )
      else ->
          startActivity(
              Intent(this, MainActivity::class.java)
                  .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
                  .setData(if (uri?.host == "open") uri else null)
                  .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
          )
    }
    finish()
    @Suppress("DEPRECATION") overridePendingTransition(0, 0)
  }

  companion object {
    /** 목록 줄들이 공유하는 클릭. 줄마다 주소(fill-in)를 끼워야 해서 변경 가능해야 한다 */
    fun template(context: Context): PendingIntent {
      var flags = PendingIntent.FLAG_UPDATE_CURRENT
      if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
      return PendingIntent.getActivity(
          context,
          4,
          Intent(context, WidgetActionActivity::class.java)
              .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION),
          flags,
      )
    }
  }
}
