import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 창 하나를 위젯(S, M, L)과 대시보드로 바꿔 가며 쓴다.
/// 창을 두 개 띄우는 것보다 메모리를 훨씬 덜 쓴다.
enum ViewMode {
  widgetS(Size(220, 76)),
  widgetM(Size(260, 212)),
  widgetL(Size(300, 368)),
  dashboard(Size(1100, 720));

  const ViewMode(this.size);
  final Size size;

  bool get isWidget => this != ViewMode.dashboard;
}

class WindowModeController extends ValueNotifier<ViewMode> {
  WindowModeController._() : super(ViewMode.widgetM);
  static final instance = WindowModeController._();

  ViewMode _lastWidget = ViewMode.widgetM;
  Rect? _lastWidgetBounds;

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
      await windowManager.setResizable(false);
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
    if (mode == value) return;
    final from = value;

    if (mode.isWidget) {
      await _toWidget(from, mode);
    } else {
      _lastWidgetBounds = await windowManager.getBounds();
      await _toDashboard();
    }
    value = mode;
  }

  Future<void> _toWidget(ViewMode from, ViewMode to) async {
    _lastWidget = to;
    // 최대화된 대시보드에서 바로 크기를 바꾸면 윈도우가 크기를 무시한다
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    await windowManager.setMinimumSize(const Size(100, 50));
    await windowManager.setResizable(false);
    await windowManager.setAlwaysOnBottom(true);
    await windowManager.setSkipTaskbar(true);

    // 오른쪽 위 모서리를 기준으로 크기를 바꿔서 위젯이 제자리에 있는 느낌을 준다
    final anchor = from.isWidget
        ? await windowManager.getBounds()
        : (_lastWidgetBounds ?? await windowManager.getBounds());
    await windowManager.setBounds(
      Rect.fromLTWH(
        anchor.right - to.size.width,
        anchor.top,
        to.size.width,
        to.size.height,
      ),
    );
  }

  Future<void> _toDashboard() async {
    // 맨 아래 고정을 먼저 풀어야 대시보드가 앞으로 올라온다
    await windowManager.setAlwaysOnBottom(false);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setResizable(true);
    await windowManager.setSize(ViewMode.dashboard.size);
    await windowManager.setMinimumSize(const Size(480, 420));
    await windowManager.center();
    await windowManager.focus();
  }

  Future<void> toggleDashboard() => _enqueue(() async {
    if (!await windowManager.isVisible()) await windowManager.show();
    await _setMode(value.isWidget ? ViewMode.dashboard : _lastWidget);
  });

  Future<void> toggleVisible() async {
    if (await windowManager.isVisible()) {
      await windowManager.hide();
    } else {
      await windowManager.show();
    }
  }
}
