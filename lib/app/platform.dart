import 'dart:io';

import 'package:flutter/foundation.dart';

/// 창 · 트레이 · Codex처럼 노트북에서만 되는 기능을 켤지.
/// 폰(안드로이드)에서는 false라서 그 코드를 아예 부르지 않는다.
bool get isDesktop =>
    debugDesktopOverride ??
    (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// 테스트에서 폰 화면을 그려 볼 때만 쓴다.
@visibleForTesting
bool? debugDesktopOverride;
