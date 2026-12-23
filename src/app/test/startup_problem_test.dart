import 'dart:async';

import 'package:bousla_app/shared/startup_problem_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a failed startup says so in both languages, with the stage',
      (tester) async {
    await tester.pumpWidget(
      StartupProblemApp(stage: 'app-check', error: StateError('x')),
    );
    expect(find.textContaining('تعذّر تشغيل بوصلة'), findsOneWidget);
    expect(find.textContaining('could not start'), findsOneWidget);
    expect(find.byKey(const ValueKey('startup-retry')), findsOneWidget);
    // Only the stage and the error's type: no message text that could
    // carry configuration values.
    expect(find.text('app-check · error'), findsOneWidget);
  });

  testWidgets('a stalled step is named as a timeout', (tester) async {
    await tester.pumpWidget(
      StartupProblemApp(stage: 'firebase-init', error: TimeoutException('t')),
    );
    expect(find.text('firebase-init · timeout'), findsOneWidget);
  });
}
