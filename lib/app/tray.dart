import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'window_mode.dart';

/// 작업 표시줄 오른쪽 트레이 아이콘.
/// 왼쪽 클릭: 대시보드 열기/닫기, 오른쪽 클릭: 메뉴.
class AppTray with TrayListener {
  final _window = WindowModeController.instance;

  Future<void> init() async {
    trayManager.addListener(this);
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('just_board');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'dashboard', label: '대시보드 열기/닫기'),
          MenuItem.separator(),
          MenuItem(key: 'widgetS', label: '위젯 S (다음 일정)'),
          MenuItem(key: 'widgetM', label: '위젯 M (일정 + 할 일)'),
          MenuItem(key: 'widgetL', label: '위젯 L (전부)'),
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
    switch (menuItem.key) {
      case 'dashboard':
        _window.toggleDashboard();
      case 'widgetS':
        _window.setMode(ViewMode.widgetS);
      case 'widgetM':
        _window.setMode(ViewMode.widgetM);
      case 'widgetL':
        _window.setMode(ViewMode.widgetL);
      case 'visible':
        _window.toggleVisible();
      case 'quit':
        trayManager.destroy();
        windowManager.destroy();
    }
  }
}
