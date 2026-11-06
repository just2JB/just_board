import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// 옆으로 밀어서 이전 · 다음으로 넘긴다 (달력의 달, 일정의 날).
/// 손가락, 마우스로 끌기, 트랙패드 두 손가락 밀기, 가로 휠 모두 받는다.
/// 끄는 동안 내용이 손을 살짝 따라오고, 넘기면 반대쪽에서 미끄러져 들어온다.
class SwipeNav extends StatefulWidget {
  const SwipeNav({
    super.key,
    required this.onPrev,
    required this.onNext,
    required this.child,
    this.dragDevices,
  });

  final VoidCallback onPrev;
  final VoidCallback onNext;
  final Widget child;

  /// 끌기를 받을 입력 장치. null이면 전부.
  /// 끌면 창이 움직이는 위젯 창에서는 마우스를 빼서 창 이동과 겹치지 않게 한다
  final Set<PointerDeviceKind>? dragDevices;

  /// 이만큼 끌거나 이 속도로 튕기면 넘어간다
  static const distance = 56.0;
  static const flingVelocity = 450.0;

  /// 가로 휠 · 트랙패드 스크롤은 이만큼 모이면 한 번 넘긴다
  static const wheelDistance = 60.0;

  @override
  State<SwipeNav> createState() => _SwipeNavState();
}

class _SwipeNavState extends State<SwipeNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this)
      ..addListener(
        () => setState(
          () => _offset =
              _settleFrom * (1 - JbMotion.curve.transform(_settle.value)),
        ),
      );
  }

  double _drag = 0; // 실제로 끈 거리
  double _offset = 0; // 화면에 보이는 밀림
  double _settleFrom = 0;

  double _wheel = 0;
  DateTime _wheelAt = DateTime(0); // 마지막으로 넘긴 때
  DateTime _wheelLast = DateTime(0); // 마지막 휠 입력

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  /// 끈 거리를 그대로 따라가면 너무 출렁여서 줄여 보여 준다 (최대 48px)
  static double _damped(double dx) => dx.sign * math.min(dx.abs(), 160) * 0.3;

  void _onStart(DragStartDetails _) {
    _settle.stop();
    _drag = 0;
  }

  void _onUpdate(DragUpdateDetails d) {
    _drag += d.delta.dx;
    setState(() => _offset = _damped(_drag));
  }

  void _onEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final dir = v.abs() >= SwipeNav.flingVelocity
        ? -v.sign.toInt()
        : _drag.abs() >= SwipeNav.distance
        ? -_drag.sign.toInt()
        : 0;
    _drag = 0;
    _go(dir);
  }

  /// [dir] 1이면 다음, -1이면 이전, 0이면 제자리로
  void _go(int dir) {
    if (dir > 0) widget.onNext();
    if (dir < 0) widget.onPrev();
    // 다음으로 넘기면 새 내용이 오른쪽에서 들어온다
    _settleFrom = dir == 0 ? _offset : dir * 28.0;
    final motion = JbMotion.of(context, JbMotion.resize);
    if (motion == Duration.zero) {
      setState(() => _offset = 0);
      return;
    }
    _settle
      ..duration = motion
      ..forward(from: 0);
  }

  /// 가로 휠(틸트 휠, 정밀 터치패드가 휠로 보내는 경우)
  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final d = e.scrollDelta;
    if (d.dx == 0 || d.dx.abs() <= d.dy.abs()) return;
    final now = DateTime.now();
    // 한 번 넘긴 뒤 이어지는 관성 스크롤로 또 넘어가지 않게,
    // 휠이 잠깐(0.35초) 멈출 때까지는 무시한다. 한 번 밀면 한 장
    if (now.difference(_wheelAt) < const Duration(milliseconds: 350)) {
      _wheelAt = now;
      return;
    }
    // 방향이 바뀌거나 한동안 멈췄다 다시 밀면 새로 센다
    if (_wheel.sign != d.dx.sign ||
        now.difference(_wheelLast) > const Duration(milliseconds: 500)) {
      _wheel = 0;
    }
    _wheelLast = now;
    _wheel += d.dx;
    if (_wheel.abs() < SwipeNav.wheelDistance) return;
    _wheelAt = now;
    final dir = _wheel.sign.toInt();
    _wheel = 0;
    _go(dir);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _onSignal,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: widget.dragDevices,
      // 손가락, 마우스, 트랙패드 두 손가락 밀기가 모두 여기로 온다
      onHorizontalDragStart: _onStart,
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: _onEnd,
      onHorizontalDragCancel: () => _go(0),
      child: Transform.translate(
        offset: Offset(_offset, 0),
        child: Opacity(
          opacity: 1 - math.min(_offset.abs() / 48, 1) * 0.35,
          child: widget.child,
        ),
      ),
    ),
  );
}
