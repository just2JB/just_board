import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../data/models.dart';
import '../data/remote.dart';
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

  /// 따로 올리는 달력 위젯. 같은 데이터('cal' 부분)를 쓴다
  static const _monthProvider = 'com.just2jb.just_board.MonthWidgetProvider';

  static Future<void> _updateAll() async {
    await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
    await HomeWidget.updateWidget(qualifiedAndroidName: _monthProvider);
  }

  static const _key = 'today_widget';

  /// 위젯에서 체크한 할 일 id 목록 (JSON 배열). 위젯(Kotlin)이 쌓고 앱이 비운다
  static const _doneKey = 'widget_done';

  /// 위젯 입력창에서 넣은 새 메모 ([{id, t}]). 위젯(Kotlin)이 쌓고 앱이 비운다
  static const _newKey = 'widget_new_notes';

  static String? _last;
  static Timer? _debounce;

  /// 폰에서만 켠다. 노트북과 테스트에서는 아무것도 안 한다
  static void start() {
    if (kIsWeb || !Platform.isAndroid) return;
    SampleData.instance.addListener(_changed);
    _changed();
    unawaited(
      _safe(() => HomeWidget.registerInteractivityCallback(widgetTapped)),
    );
    unawaited(applyWidgetChecks());
    // 앱이 뒤에 있다가 돌아올 때도 위젯에서 체크한 걸 반영한다
    _lifecycle ??= AppLifecycleListener(onResume: applyWidgetChecks);
  }

  static AppLifecycleListener? _lifecycle;

  /// 위젯을 눌러 앱이 열린 주소: 처음 켜질 때 한 번 + 켜져 있을 때 누를 때마다.
  /// 안드로이드가 아니면 아무것도 안 온다
  static Stream<Uri?> launches() async* {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      yield await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {}
    yield* HomeWidget.widgetClicked;
  }

  /// 위젯에 넘기는 일정 기간 (오늘 포함)
  static const widgetDays = 14;

  static const _alphaKey = 'widget_bg_alpha';

  /// 위젯 배경 투명도 0(불투명) ~ 100(완전 투명). 처음엔 5
  static const defaultTransparency = 5;

  static Future<int> transparency() async {
    try {
      final raw = await HomeWidget.getWidgetData<String>(_alphaKey);
      final alpha = int.tryParse(raw ?? '');
      if (alpha != null) return 100 - (alpha * 100 / 255).round();
    } catch (_) {}
    return defaultTransparency;
  }

  /// 위젯 배경색 · 포인트 색 고르기. 어두운 배경만 둔다 (위젯 글자가 밝은색이라)
  static const backgrounds = [
    '#151517', // 기본 (앱 카드색)
    '#000000',
    '#1E1B2E',
    '#10202A',
    '#13241C',
    '#2A1A1A',
  ];
  static const accents = [
    '#A78BFA', // 기본 (메타몽 퍼플)
    '#60A5FA',
    '#34D399',
    '#F87171',
    '#F2F2F2', // 흰색: 칩 글자는 위젯이 알아서 어둡게
    '#2B8FC4', // 어두운 하늘색
    '#6D4FC2', // 진보라
    '#1F7A6B', // 진청록
    '#1E4FA8', // 진한 청색
    '#CFE8F7', // 하얀색에 가까운 하늘색 (칩 글자는 어둡게)
  ];

  static const _bgKey = 'widget_bg_color';
  static const _accentKey = 'widget_accent';

  static Future<(String, String)> colors() async {
    try {
      final bg = await HomeWidget.getWidgetData<String>(_bgKey);
      final accent = await HomeWidget.getWidgetData<String>(_accentKey);
      return (bg ?? backgrounds.first, accent ?? accents.first);
    } catch (_) {
      return (backgrounds.first, accents.first);
    }
  }

  static Future<void> setColors({String? background, String? accent}) =>
      _safe(() async {
        if (background != null) {
          await HomeWidget.saveWidgetData<String>(_bgKey, background);
        }
        if (accent != null) {
          await HomeWidget.saveWidgetData<String>(_accentKey, accent);
        }
        await _updateAll();
      });

  static Future<void> setTransparency(int percent) => _safe(() async {
    final alpha = ((100 - percent.clamp(0, 100)) * 255 / 100).round();
    await HomeWidget.saveWidgetData<String>(_alphaKey, '$alpha');
    await _updateAll();
  });

  /// 위젯에서 체크한 할 일을 앱 데이터에 반영한다 (서버 · 노트북까지 보내짐)
  static Future<void> applyWidgetChecks() => _safe(() async {
    // 위젯에서 넣은 메모 먼저 (넣고 바로 체크했을 수도 있어서)
    final added = await HomeWidget.getWidgetData<String>(_newKey);
    if (added != null && added != '[]') {
      await HomeWidget.saveWidgetData<String>(_newKey, '[]');
      final data = SampleData.instance;
      for (final m
          in (jsonDecode(added) as List).cast<Map<String, dynamic>>()) {
        final id = m['id'] as String;
        // 뒤에서 이미 서버에 들어갔으면 불러온 목록에 벌써 있다
        if (data.noteById(id) == null) data.addNote(m['t'] as String, id: id);
      }
    }
    final raw = await HomeWidget.getWidgetData<String>(_doneKey);
    if (raw == null || raw == '[]') return;
    await HomeWidget.saveWidgetData<String>(_doneKey, '[]');
    final data = SampleData.instance;
    for (final id in (jsonDecode(raw) as List).cast<String>()) {
      final note = data.noteById(id);
      if (note != null && !note.done) data.toggle(note);
    }
  });

  static Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('홈 위젯: $e');
    }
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
      await _updateAll();
      // 달력은 자정에 오늘 칸만 옮기면 된다
      await HomeWidget.scheduleWidgetUpdates([
        refreshTimes(data, DateTime.now()).last,
      ], qualifiedAndroidName: _monthProvider);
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
    final open = data.sortedNotes.where((n) => !n.done).toList();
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
        // 오늘부터 2주. 'o'는 오늘에서 며칠 뒤인지. 위젯에서 스크롤해서 본다
        for (var o = 0; o < widgetDays; o++)
          for (final e in data.eventsOn(
            DateTime(today.year, today.month, today.day + o),
          ))
            {...event(e), 'o': o},
      ],
      'todos': [
        // 위젯에서 스크롤해서 다 본다
        for (final n in open.take(50))
          {'id': n.id, 't': n.title, if (n.pinned) 'p': true},
      ],
      'todoCount': open.length,
      'cal': calendar(data, now),
    };
  }

  /// 달력 위젯에서 한 칸에 보여 줄 일정 수. 그 주 칸이 늘어나고 달력이 스크롤된다.
  /// 이보다 많은 날만 '•••'
  static const calendarChips = 8;

  /// 달력 위젯용: 지난달 1일부터 석 달 뒤 말일까지, 일정이 있는 날만.
  /// 'days'의 키는 start에서 며칠 뒤인지, 값은 일정 수(n)와 앞의 몇 개 제목(e: [제목, 종류]).
  /// 종류 0은 시간 있는 일정, 1은 하루 종일, 2는 디데이. 위젯에서 ‹ ›로 이 범위를 넘겨 본다
  @visibleForTesting
  static Map<String, dynamic> calendar(SampleData data, DateTime now) {
    final start = DateTime(now.year, now.month - 1);
    final end = DateTime(now.year, now.month + 4); // 석 달 뒤 달의 다음 달 1일
    final days = <String, dynamic>{};
    for (var i = 0; ; i++) {
      final d = DateTime(start.year, start.month, 1 + i);
      if (!d.isBefore(end)) break;
      final chips = [
        for (final dd in data.ddays)
          if (SampleData.dateOnly(dd.date) == d) [dd.name, 2],
        for (final e in data.eventsOn(d)) [e.title, e.allDay ? 1 : 0],
      ];
      if (chips.isEmpty) continue;
      days['$i'] = {'n': chips.length, 'e': chips.take(calendarChips).toList()};
    }
    return {'start': start.millisecondsSinceEpoch, 'days': days};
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

/// 위젯에서 할 일을 눌렀을 때 뒤에서 도는 곳 (앱이 꺼져 있어도).
/// 위젯 화면과 체크 목록은 Kotlin이 이미 바꿔 뒀고, 여기서는 서버에 바로 보내 본다.
/// 못 보내도 앱을 열 때 [HomeWidgetSync.applyWidgetChecks]가 다시 보낸다.
@pragma('vm:entry-point')
Future<void> widgetTapped(Uri? uri) async {
  final id = uri?.queryParameters['id'];
  if (uri == null || id == null) return;
  try {
    final sent = switch (uri.host) {
      'done' => await Remote.markDoneFromWidget(id),
      'note' => await Remote.addNoteFromWidget(
        id,
        uri.queryParameters['t'] ?? '',
      ),
      _ => false,
    };
    debugPrint('홈 위젯 ${uri.host} $id: ${sent ? '서버에 보냄' : '앱 열 때 보냄'}');
  } catch (e) {
    debugPrint('홈 위젯 보내기 실패: $e');
  }
}
