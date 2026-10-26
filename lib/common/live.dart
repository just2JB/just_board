import 'package:flutter/widgets.dart';

import '../data/sample_data.dart';

/// 데이터가 바뀔 때마다 [builder]를 다시 그린다.
/// 부모가 const라서 다시 안 그려지는 문제를 막으려고 카드마다 직접 듣게 한다.
Widget live(WidgetBuilder builder) => ListenableBuilder(
  listenable: SampleData.instance,
  builder: (context, _) => builder(context),
);
