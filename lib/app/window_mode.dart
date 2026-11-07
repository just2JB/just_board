import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../common/widget_palette.dart';

/// 창 하나를 위젯(S, M, L)과 대시보드로 바꿔 가며 쓴다.
/// 창을 두 개 띄우는 것보다 메모리를 훨씬 덜 쓴다.
enum ViewMode {
  widgetS(Size(220, 76)),
  widgetM(Size(260, 276)),
  widgetL(Size(320, 650)),

  /// 달력 위젯: 왼쪽에 날마다 일정이 보이는 큰 달력, 오른쪽에 고른 날 일정과 메모
  widgetCal(Size(900, 650)),
  dashboard(Size(1100, 720));

  const ViewMode(this.size);
  final Size size;

  bool get isWidget => this != ViewMode.dashboard;

  bool get isCalendar => this == ViewMode.widgetCal;

  /// 끌어서 바꾼 위젯 크기에 맞는 내용 단계. 높이로 정한다
  static ViewMode tierFor(Size size) => size.height < 140
      ? ViewMode.widgetS
      : size.height < 420
      ? ViewMode.widgetM
      : ViewMode.widgetL;
}

/// 위젯 창을 끌어서 바꿀 수 있는 범위
const widgetMinSize = Size(200, 76);
const widgetMaxSize = Size(1400, 1000);

class WindowModeController extends ValueNotifier<ViewMode> with WindowListener {
  WindowModeController._() : super(ViewMode.widgetM);
  static final instance = WindowModeController._();

  ViewMode _lastWidget = ViewMode.widgetM;
  Rect? _lastWidgetBounds;

  /// 위젯 배경 투명도 (0~100%). 0이면 불투명, 100이면 배경 없이 글자만.
  /// 폰 홈 화면 위젯의 배경 투명도와 같은 뜻이다
  final transparency = ValueNotifier<int>(defaultTransparency);
  static const defaultTransparency = 0;
  static const _transparencyKey = 'widget_transparency';

  Future<void> loadTransparency() async {
    try {
      final p = await SharedPreferences.getInstance();
      transparency.value = (p.getInt(_transparencyKey) ?? defaultTransparency)
          .clamp(0, 100);
    } catch (_) {}
  }

  /// 바꾸면 바로 그리고, 저장은 뒤에서
  void setTransparency(int percent) {
    final v = percent.clamp(0, 100);
    if (v == transparency.value) return;
    transparency.value = v;
    SharedPreferences.getInstance()
        .then((p) => p.setInt(_transparencyKey, v))
        .catchError((_) => false);
  }

  /// 위젯 배경색 · 포인트 색 (#RRGGBB). 폰 위젯과 같은 목록에서 고른다
  final background = ValueNotifier<String>(WidgetPalette.backgrounds.first);
  final accent = ValueNotifier<String>(WidgetPalette.accents.first);
  static const _bgKey = 'widget_bg_color';
  static const _accentKey = 'widget_accent';

  Future<void> loadLook() async {
    await loadTransparency();
    try {
      final p = await SharedPreferences.getInstance();
      final bg = p.getString(_bgKey);
      final ac = p.getString(_accentKey);
      if (bg != null && WidgetPalette.backgrounds.contains(bg)) {
        background.value = bg;
      }
      if (ac != null && WidgetPalette.accents.contains(ac)) accent.value = ac;
    } catch (_) {}
  }

  void setColors({String? background, String? accent}) {
    if (background != null) this.background.value = background;
    if (accent != null) this.accent.value = accent;
    SharedPreferences.getInstance()
        .then((p) async {
          if (background != null) await p.setString(_bgKey, background);
          if (accent != null) await p.setString(_accentKey, accent);
          return true;
        })
        .catchError((_) => false);
  }

  /// 위젯 꾸미기 창을 열어 달라는 요청. 앱 화면(_Shell)이 듣고 띄운다.
  /// 위젯 창은 작아서 대시보드로 넓힌 다음 띄운다
  final customizeRequests = ValueNotifier<int>(0);

  Future<void> openCustomize() => _enqueue(() async {
    if (!await windowManager.isVisible()) await windowManager.show();
    if (value.isWidget) await _setMode(ViewMode.dashboard);
    await windowManager.focus();
    customizeRequests.value++;
  });

  /// 지금 위젯 창 크기. 가장자리를 끌면 따라 바뀐다
  final widgetSize = ValueNotifier<Size>(ViewMode.widgetM.size);
  bool _switching = false;

  @override
  void onWindowResize() async {
    if (_switching || !value.isWidget) return;
    final size = await windowManager.getSize();
    // 기다리는 사이 대시보드로 넘어갔으면 버린다
    if (_switching || !value.isWidget) return;
    widgetSize.value = size;
  }

  Future<void> applyInitial() async {
    final options = WindowOptions(
      size: value.size,
      backgroundColor: Colors.transparent,
      titleBarStyle: TitleBarStyle.hidden,
      skipTaskbar: true,
      title: 'just_board',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAsFrameless();
      await _widgetFrame();
      await windowManager.setMinimumSize(widgetMinSize);
      await windowManager.setMaximumSize(widgetMaxSize);
      windowManager.addListener(this);
      // 대시보드에서 X를 누르면 꺼지지 않고 위젯으로 돌아간다
      await windowManager.setPreventClose(true);
      await windowManager.setAlignment(Alignment.topRight);
      await windowManager.show();
      // 위젯은 바탕화면에만: 다른 창을 가리지 않게 맨 아래에 붙인다
      await windowManager.setAlwaysOnBottom(true);
    });
  }

  // 트레이나 단축키를 연타해도 전환이 겹치지 않게 한 줄로 세운다
  Future<void> _queue = Future.value();

  Future<void> _enqueue(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((_) {});

  Future<void> setMode(ViewMode mode) => _enqueue(() => _setMode(mode));

  Future<void> _setMode(ViewMode mode) async {
    // 끌어서 크기를 바꾼 뒤 같은 단축키를 누르면 기본 크기로 돌아간다
    if (mode == value && (!mode.isWidget || widgetSize.value == mode.size)) {
      return;
    }
    final from = value;

    _switching = true;
    try {
      if (mode.isWidget) {
        await _toWidget(from, mode);
      } else {
        _lastWidgetBounds = await windowManager.getBounds();
        await _toDashboard();
      }
    } finally {
      _switching = false;
    }
    value = mode;
  }

  Future<void> _toWidget(ViewMode from, ViewMode to) async {
    // 대시보드에서 같은 위젯으로 돌아오면 끌어서 맞춰 둔 크기를 그대로 쓴다
    final saved = _lastWidgetBounds;
    final size = !from.isWidget && to == _lastWidget && saved != null
        ? saved.size
        : to.size;
    _lastWidget = to;
    // 최대화된 대시보드에서 바로 크기를 바꾸면 윈도우가 크기를 무시한다
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    await windowManager.setMinimumSize(widgetMinSize);
    await windowManager.setMaximumSize(widgetMaxSize);
    await _widgetFrame();
    await windowManager.setAlwaysOnBottom(true);
    await windowManager.setSkipTaskbar(true);

    widgetSize.value = size;
    // 오른쪽 위 모서리를 기준으로 크기를 바꿔서 위젯이 제자리에 있는 느낌을 준다
    final anchor = from.isWidget
        ? await windowManager.getBounds()
        : (saved ?? await windowManager.getBounds());
    await windowManager.setBounds(
      Rect.fromLTWH(
        anchor.right - size.width,
        anchor.top,
        size.width,
        size.height,
      ),
    );
  }

  /// 가장자리 끌기는 윈도우의 크기 조절 테두리가 있어야 먹는다.
  /// 대신 최대화는 막아서 위젯을 화면 위로 끌어도 꽉 차지 않게 한다
  Future<void> _widgetFrame() async {
    await windowManager.setResizable(true);
    await windowManager.setMaximizable(false);
  }

  Future<void> _toDashboard() async {
    // 맨 아래 고정을 먼저 풀어야 대시보드가 앞으로 올라온다
    await windowManager.setAlwaysOnBottom(false);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setResizable(true);
    await windowManager.setMaximizable(true);
    // 위젯 최대 크기를 풀어야 최대화가 화면을 꽉 채운다.
    // 플러그인이 음수는 무시해서 아주 큰 값으로 푼다
    await windowManager.setMaximumSize(const Size(100000, 100000));
    await windowManager.setSize(ViewMode.dashboard.size);
    await windowManager.setMinimumSize(const Size(480, 420));
    await windowManager.center();
    await windowManager.focus();
  }

  Future<void> toggleDashboard() => _enqueue(() async {
    if (!await windowManager.isVisible()) await windowManager.show();
    await _setMode(value.isWidget ? ViewMode.dashboard : _lastWidget);
  });

  /// 앱을 한 번 더 켜려고 했을 때: 숨겨져 있든 위젯이든 대시보드를 앞으로 띄운다.
  /// 이미 대시보드면 다른 창 뒤에 있어도 앞으로 올린다
  Future<void> bringToFront() => _enqueue(() async {
    if (!await windowManager.isVisible()) await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    if (value.isWidget) await _setMode(ViewMode.dashboard);
    await windowManager.focus();
  });

  /// 대시보드의 닫기: 위젯까지 숨겨서 트레이에만 남긴다.
  /// 트레이 아이콘을 누르면 다시 대시보드로 열린다.
  Future<void> closeToTray() => _enqueue(() async {
    if (!value.isWidget) await _setMode(_lastWidget);
    await windowManager.hide();
  });

  Future<void> toggleVisible() async {
    if (await windowManager.isVisible()) {
      await windowManager.hide();
    } else {
      await windowManager.show();
    }
  }
}
