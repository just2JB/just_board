import 'package:flutter/material.dart';

import '../app/platform.dart';

/// 손가락으로 누르는 칸의 최소 크기. 폰은 44(애플 · 구글 권장 근처),
/// 노트북은 마우스라 28이면 충분하다
double get minTap => isDesktop ? 28 : 44;

/// 작은 아이콘이나 글자를 누르기 좋게 감싼다. 보이는 크기는 그대로,
/// 누르는 칸만 [minTap]까지 넓힌다
class TapTarget extends StatelessWidget {
  const TapTarget({
    super.key,
    required this.onTap,
    required this.child,
    this.square = true,
  });

  final VoidCallback onTap;
  final Widget child;

  /// true면 정사각 칸(아이콘), false면 높이만 맞춘다(글자 줄)
  final bool square;

  @override
  Widget build(BuildContext context) {
    final size = minTap;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: square ? size : 0,
            minHeight: size,
          ),
          child: square
              ? Center(widthFactor: 1, heightFactor: 1, child: child)
              : Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: child,
                ),
        ),
      ),
    );
  }
}
