import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syberia/src/ui/expressive/wavy_progress.dart';

/// How far along the lesson on Today's Now card is shown, from 0 to 1:
/// the wavy bar of the Expressive design, or the filled part of the
/// Classic design's segment against the rest of it.
double lessonProgress(WidgetTester tester) {
  final bar = find.byKey(const ValueKey('today-now-progress'));
  final wavy = find.descendant(
    of: bar,
    matching: find.byType(WavyProgressIndicator),
  );
  if (wavy.evaluate().isNotEmpty) {
    return tester.widget<WavyProgressIndicator>(wavy).value;
  }
  final parts = find.descendant(of: bar, matching: find.byType(Expanded));
  final filled = tester.getSize(parts.at(0)).width;
  final rest = tester.getSize(parts.at(1)).width;
  return filled / (filled + rest);
}
