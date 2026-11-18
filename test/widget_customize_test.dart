import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/app/window_mode.dart';
import 'package:just_board/common/links.dart';
import 'package:just_board/common/widget_palette.dart';
import 'package:just_board/theme/app_theme.dart';
import 'package:just_board/theme/tokens.dart';
import 'package:just_board/widget_view/mini_widget.dart';
import 'package:just_board/widget_view/widget_customize.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => LinkPreviews.enabled = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final w = WindowModeController.instance;
    w.background.value = WidgetPalette.backgrounds.first;
    w.accent.value = WidgetPalette.accents.first;
    w.transparency.value = 0;
  });

  testWidgets('색을 고르면 위젯 포인트 색 · 배경이 바뀌고 저장된다', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final w = WindowModeController.instance;
    const pick = '#34D399';
    const bg = '#10202A';

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Material(
          child: Row(
            children: [
              SizedBox(width: 420, child: WidgetCustomizer()),
              SizedBox(
                width: 320,
                height: 400,
                child: MiniWidget(mode: ViewMode.widgetL),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('swatch-포인트 색-$pick')));
    await tester.tap(find.byKey(const ValueKey('swatch-배경색-$bg')));
    await tester.pumpAndSettle();

    expect(w.accent.value, pick);
    expect(w.background.value, bg);
    // 위젯 안에서 꺼내 쓰는 포인트 색이 바뀌었다
    final inside = tester.element(find.byType(SingleChildScrollView).last);
    expect(inside.colors.accent, WidgetPalette.parse(pick));
    expect(inside.colors.card, WidgetPalette.parse(bg));

    final p = await SharedPreferences.getInstance();
    expect(p.getString('widget_accent'), pick);
    expect(p.getString('widget_bg_color'), bg);

    // 다시 켰을 때 불러온다
    w.accent.value = WidgetPalette.accents.first;
    await w.loadLook();
    expect(w.accent.value, pick);
    expect(tester.takeException(), isNull);
  });

  test('밝은 포인트 색 위 글자는 어둡게', () {
    expect(
      WidgetPalette.onColor(WidgetPalette.parse('#F2F2F2')),
      isNot(Colors.white),
    );
    expect(WidgetPalette.onColor(WidgetPalette.parse('#1E4FA8')), Colors.white);
    expect(WidgetPalette.hexOf(WidgetPalette.parse('#cfe8f7')), '#CFE8F7');
  });
}
