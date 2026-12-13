import 'dart:async';

import '../form_ui/figure_ready.dart';

/// Figures draw in their first frame ([figuresHere]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  figuresHere();
  await testMain();
}
