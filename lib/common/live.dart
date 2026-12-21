import 'package:flutter/widgets.dart';

import '../data/app_data.dart';

/// 데이터가 바뀔 때마다 [builder]를 다시 그린다.
/// 부모가 const라서 다시 안 그려지는 문제를 막으려고 카드마다 직접 듣게 한다.
/// [on]을 주면 그 부분이 바뀔 때만 다시 그린다 (예: 메모 목록은 메모만).
Widget live(WidgetBuilder builder, {Set<DataPart>? on}) {
  final data = AppData.instance;
  return ListenableBuilder(
    listenable: on == null
        ? data
        : Listenable.merge([for (final p in on) data.part(p)]),
    builder: (context, _) => builder(context),
  );
}
