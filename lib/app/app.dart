import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../dashboard/dashboard_page.dart';
import '../data/app_data.dart';
import '../mobile/mobile_home.dart';
import '../search/search_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/theme_mode.dart';
import '../theme/tokens.dart';
import '../widget_view/calendar_widget.dart';
import '../widget_view/mini_widget.dart';
import '../widget_view/widget_customize.dart';
import 'platform.dart';
import 'window_mode.dart';

class JustBoardApp extends StatelessWidget {
  const JustBoardApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 제목 줄(노트북)이나 위쪽 버튼(폰)에서 바꾸면 바로 다시 그린다
    return ValueListenableBuilder(
      valueListenable: ThemeModeController.instance,
      builder: (context, mode, _) => MaterialApp(
        title: 'just_board',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        builder: isDesktop ? null : phoneText,
        home: isDesktop ? const _Shell() : const _MobileShell(),
      ),
    );
  }
}

/// 폰: 창 모드 없이 폰 화면. 폭이 600 넘으면(태블릿, 폴드 펼침) 대시보드
class _MobileShell extends StatelessWidget {
  const _MobileShell();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= 600
        ? ColoredBox(
            color: context.colors.background,
            child: const SafeArea(
              child: Material(
                type: MaterialType.transparency,
                child: DashboardPage(),
              ),
            ),
          )
        : const MobileHome(),
  );
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with WindowListener {
  final _window = WindowModeController.instance;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _window.customizeRequests.addListener(_openCustomize);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _window.customizeRequests.removeListener(_openCustomize);
    super.dispose();
  }

  bool _customizing = false;

  /// 트레이나 위젯 오른쪽 클릭에서 "위젯 꾸미기"를 고르면 (대시보드로 넓힌 뒤) 띄운다
  Future<void> _openCustomize() async {
    if (_customizing) return;
    // 대시보드 화면이 다 바뀐 다음에 띄운다
    await Future<void>.delayed(JbMotion.open);
    if (!mounted) return;
    _customizing = true;
    await showWidgetCustomizeDialog(context);
    _customizing = false;
  }

  // X 버튼이나 Alt+F4: 끄지 않고 위젯으로 돌아간다 (종료는 트레이 메뉴에서)
  @override
  void onWindowClose() {
    if (_window.value == ViewMode.dashboard) _window.toggleDashboard();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _window.setMode(ViewMode.widgetS),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _window.setMode(ViewMode.widgetM),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _window.setMode(ViewMode.widgetL),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _window.setMode(ViewMode.widgetCal),
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            _window.toggleDashboard,
        const SingleActivator(LogicalKeyboardKey.f5): AppData.instance.refresh,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true):
            AppData.instance.refresh,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          if (_window.value == ViewMode.dashboard) showSearchDialog(context);
        },
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: ValueListenableBuilder<ViewMode>(
            valueListenable: _window,
            builder: (context, mode, _) => ValueListenableBuilder<Size>(
              valueListenable: _window.widgetSize,
              builder: (context, size, _) => AnimatedSwitcher(
                duration: JbMotion.of(context, JbMotion.open),
                switchInCurve: JbMotion.curve,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.97, end: 1.0).animate(anim),
                    alignment: Alignment.topRight,
                    child: child,
                  ),
                ),
                child: _Frame(
                  key: ValueKey(mode),
                  mode: mode,
                  size: size,
                  child: mode.isCalendar
                      ? const _WidgetTheme(child: CalendarWidget())
                      : mode.isWidget
                      ? _WidgetTheme(
                          child: MiniWidget(mode: ViewMode.tierFor(size)),
                        )
                      : const DashboardPage(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 위젯 배경은 늘 어두운 색(위젯 색 목록)이라, 앱이 라이트 모드여도
/// 위젯 글자색은 바뀌지 않게 다크 테마로 고정한다
class _WidgetTheme extends StatelessWidget {
  const _WidgetTheme({required this.child});

  final Widget child;

  static final _dark = buildTheme(Brightness.dark);

  @override
  Widget build(BuildContext context) => Theme(data: _dark, child: child);
}

/// 전환 중에는 창 크기가 먼저 바뀌어서, 사라지는 화면이 남은 250ms 동안
/// 맞지 않는 크기에 놓인다. 각 화면을 원래 크기로 그리고 창 밖은 잘라 낸다.
class _Frame extends StatelessWidget {
  const _Frame({
    super.key,
    required this.mode,
    required this.size,
    required this.child,
  });

  final ViewMode mode;

  /// 위젯 창 크기. 사라지는 위젯은 마지막 크기를 그대로 들고 있다
  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (mode.isWidget) {
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topRight,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: _ResizeEdges(
            // 위젯은 높이가 고정이라 윈도우 글자 크기 확대는 적용하지 않는다
            child: MediaQuery.withNoTextScaling(child: child),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: box.maxWidth < 480 ? 480 : box.maxWidth,
          maxWidth: box.maxWidth < 480 ? 480 : box.maxWidth,
          minHeight: box.maxHeight < 420 ? 420 : box.maxHeight,
          maxHeight: box.maxHeight < 420 ? 420 : box.maxHeight,
          child: child,
        ),
      ),
    );
  }
}

/// 위젯 가장자리를 끌어서 창 크기를 바꾼다.
/// 테두리 없는 창이라 윈도우가 잡을 가장자리가 없어서 직접 깐다.
class _ResizeEdges extends StatelessWidget {
  const _ResizeEdges({required this.child});

  final Widget child;

  static const _edge = 6.0;
  static const _corner = 12.0;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        _grip(
          ResizeEdge.top,
          SystemMouseCursors.resizeUpDown,
          top: 0,
          left: _corner,
          right: _corner,
          height: _edge,
        ),
        _grip(
          ResizeEdge.bottom,
          SystemMouseCursors.resizeUpDown,
          bottom: 0,
          left: _corner,
          right: _corner,
          height: _edge,
        ),
        _grip(
          ResizeEdge.left,
          SystemMouseCursors.resizeLeftRight,
          left: 0,
          top: _corner,
          bottom: _corner,
          width: _edge,
        ),
        _grip(
          ResizeEdge.right,
          SystemMouseCursors.resizeLeftRight,
          right: 0,
          top: _corner,
          bottom: _corner,
          width: _edge,
        ),
        _grip(
          ResizeEdge.topLeft,
          SystemMouseCursors.resizeUpLeftDownRight,
          top: 0,
          left: 0,
          width: _corner,
          height: _corner,
        ),
        _grip(
          ResizeEdge.topRight,
          SystemMouseCursors.resizeUpRightDownLeft,
          top: 0,
          right: 0,
          width: _corner,
          height: _corner,
        ),
        _grip(
          ResizeEdge.bottomLeft,
          SystemMouseCursors.resizeUpRightDownLeft,
          bottom: 0,
          left: 0,
          width: _corner,
          height: _corner,
        ),
        _grip(
          ResizeEdge.bottomRight,
          SystemMouseCursors.resizeUpLeftDownRight,
          bottom: 0,
          right: 0,
          width: _corner,
          height: _corner,
        ),
      ],
    );
  }

  Widget _grip(
    ResizeEdge edge,
    MouseCursor cursor, {
    double? top,
    double? bottom,
    double? left,
    double? right,
    double? width,
    double? height,
  }) => Positioned(
    top: top,
    bottom: bottom,
    left: left,
    right: right,
    width: width,
    height: height,
    child: MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => windowManager.startResizing(edge),
      ),
    ),
  );
}
