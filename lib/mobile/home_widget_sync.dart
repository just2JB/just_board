import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/models.dart';
import '../data/sample_data.dart';

/// 안드로이드 홈 화면 위젯(오늘 일정 · 할 일)에 데이터를 넘긴다.
///
/// 앱이 켜져 있을 때 데이터가 바뀌면 오늘 · 내일 일정과 안 끝난 할 일을
/// JSON 한 덩어리로 저장한다. 어떤 일정이 지났는지는 위젯(Kotlin)이
/// 그릴 때마다 지금 시각으로 다시 걸러서, 앱을 안 열어도 끝난 일정은 사라진다.
/// 그래서 일정이 끝나는 시각과 자정에 위젯을 다시 그리도록 예약해 둔다.
class HomeWidgetSync {
  HomeWidgetSync._();

  static const _provider = 'com.just2jb.just_board.TodayWidgetProvider';
  static const _key = 'today_widget';

  static String? _last;
  static Timer? _debounce;

  /// 폰에서만 켠다. 노트북과 테스트에서는 아무것도 안 한다
  static void start() {
    if (kIsWeb || !Platform.isAndroid) return;
    SampleData.instance.addListener(_changed);
    _changed();
  }

  // 타자 칠 때마다 쓰지 않게 잠깐 모았다가 한 번에
  static void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _push);
  }

  static Future<void> _push() async {
    final data = SampleData.instance;
    final json = jsonEncode(snapshot(data, DateTime.now()));
    if (json == _last) return; // 1분마다 시계만 바뀐 경우
    _last = json;
    try {
      await HomeWidget.saveWidgetData<String>(_key, json);
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
      await HomeWidget.scheduleWidgetUpdates(
        refreshTimes(data, DateTime.now()),
        qualifiedAndroidName: _provider,
      );
    } catch (e) {
      // 위젯이 없거나 실패해도 앱은 그대로 돈다
      debugPrint('홈 위젯 갱신 실패: $e');
    }
  }

  /// 위젯에 넘길 내용. 시각은 epoch 밀리초
  @visibleForTesting
  static Map<String, dynamic> snapshot(SampleData data, DateTime now) {
    final today = SampleData.dateOnly(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    Map<String, dynamic> event(CalendarEvent e) => {
      's': e.start.millisecondsSinceEpoch,
      'e': e.end.millisecondsSinceEpoch,
      't': e.title,
      if (e.allDay) 'a': true,
      if (e.isClass) 'c': true,
    };
    return {
      'login': data.needsLogin,
      'day': today.millisecondsSinceEpoch,
      'events': [
        for (final e in data.eventsOn(today)) event(e),
        // 오늘 일정이 다 끝나면 위젯이 내일 첫 일정을 미리 보여 준다
        for (final e in data.eventsOn(tomorrow)) {...event(e), 'n': true},
      ],
      'todos': [
        for (final n in data.openNotes.take(6))
          {'t': n.title, if (n.pinned) 'p': true},
      ],
      'todoCount': data.openNotes.length,
    };
  }

  /// 위젯을 다시 그릴 시각: 오늘 일정이 끝나는 때와 자정
  @visibleForTesting
  static List<DateTime> refreshTimes(SampleData data, DateTime now) {
    final today = SampleData.dateOnly(now);
    final midnight = DateTime(today.year, today.month, today.day + 1);
    final ends = {
      for (final e in data.eventsOn(today))
        if (!e.allDay && e.end.isAfter(now)) e.end,
      midnight,
    }.toList()..sort();
    return ends;
  }
}
