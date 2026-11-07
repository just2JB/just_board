import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'window_mode.dart';

/// 작업 표시줄 오른쪽 트레이 아이콘.
/// 왼쪽 클릭: 대시보드 열기/닫기, 오른쪽 클릭: 메뉴.
class AppTray with TrayListener {
  final _window = WindowModeController.instance;

  /// 트레이 메뉴에서 고르는 위젯 배경 투명도. 사이 값은 위젯 위에서 Ctrl+휠로
  static const _transparencySteps = [0, 20, 40, 60, 80, 100];

  Future<void> init() async {
    trayManager.addListener(this);
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('just_board');
    await _setMenu();
    // 투명도가 바뀌면 체크 표시를 옮긴다
    _window.transparency.addListener(_setMenu);
  }

  Future<void> _setMenu() {
    final now = _window.transparency.value;
    return trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'dashboard', label: '대시보드 열기/닫기'),
          MenuItem.separator(),
          MenuItem(key: 'widgetS', label: '위젯 S (다음 일정)'),
          MenuItem(key: 'widgetM', label: '위젯 M (일정 + 할 일)'),
          MenuItem(key: 'widgetL', label: '위젯 L (전부)'),
          MenuItem(key: 'widgetCal', label: '달력 위젯 (크게)'),
          MenuItem.submenu(
            label: '위젯 배경 투명도 ($now%)',
            submenu: Menu(
              items: [
                for (final p in _transparencySteps)
                  MenuItem.checkbox(
                    key: 'transparency:$p',
                    label: p == 0
                        ? '0% (불투명)'
                        : p == 100
                        ? '100% (글자만)'
                        : '$p%',
                    checked: p == now,
                  ),
                MenuItem.separator(),
                MenuItem(
                  key: 'transparency:hint',
                  label: '위젯 위에서 Ctrl+휠로 세밀하게',
                  disabled: true,
                ),
              ],
            ),
          ),
          MenuItem(key: 'customize', label: '위젯 꾸미기 (색 · 투명도)…'),
          MenuItem(key: 'visible', label: '숨기기/보이기'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: '종료'),
        ],
      ),
    );
  }

  @override
  void onTrayIconMouseDown() => _window.toggleDashboard();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final key = menuItem.key ?? '';
    if (key.startsWith('transparency:')) {
      final p = int.tryParse(key.substring('transparency:'.length));
      if (p != null) _window.setTransparency(p);
      return;
    }
    switch (key) {
      case 'dashboard':
        _window.toggleDashboard();
      case 'widgetS':
        _window.setMode(ViewMode.widgetS);
      case 'widgetM':
        _window.setMode(ViewMode.widgetM);
      case 'widgetL':
        _window.setMode(ViewMode.widgetL);
      case 'widgetCal':
        _window.setMode(ViewMode.widgetCal);
      case 'customize':
        _window.openCustomize();
      case 'visible':
        _window.toggleVisible();
      case 'quit':
        trayManager.destroy();
        windowManager.destroy();
    }
  }
}
