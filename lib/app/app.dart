import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../dashboard/dashboard_page.dart';
import '../search/search_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widget_view/mini_widget.dart';
import 'window_mode.dart';

class JustBoardApp extends StatelessWidget {
  const JustBoardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'just_board',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.dark, // 다크 기본. 설정 화면은 나중에
      home: const _Shell(),
    );
  }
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
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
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
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            _window.toggleDashboard,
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
            builder: (context, mode, _) => AnimatedSwitcher(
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
                child: mode.isWidget
                    ? MiniWidget(mode: mode)
                    : const DashboardPage(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 전환 중에는 창 크기가 먼저 바뀌어서, 사라지는 화면이 남은 250ms 동안
/// 맞지 않는 크기에 놓인다. 각 화면을 원래 크기로 그리고 창 밖은 잘라 낸다.
class _Frame extends StatelessWidget {
  const _Frame({super.key, required this.mode, required this.child});

  final ViewMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (mode.isWidget) {
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topRight,
          minWidth: mode.size.width,
          maxWidth: mode.size.width,
          minHeight: mode.size.height,
          maxHeight: mode.size.height,
          // 위젯은 높이가 고정이라 윈도우 글자 크기 확대는 적용하지 않는다
          child: MediaQuery.withNoTextScaling(child: child),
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
