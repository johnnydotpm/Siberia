import 'package:clock/clock.dart';

/// When every widget test starts: an ordinary Tuesday at noon, far from
/// midnight. The app reads the time from [clock], which starts here and
/// moves on only as the test pumps, so a test sees the same day and hour
/// wherever and whenever it runs. A test that needs another time wraps its
/// steps in [withClock].
final testNow = DateTime(2026, 10, 20, 12);

/// Runs [body] at [testNow], as a widget test runs, the clock moving on in
/// real time. A plain test otherwise runs on the device's clock: one that
/// has the app read the date wraps its steps in this.
Future<T> atTestNow<T>(Future<T> Function() body) {
  final started = Stopwatch()..start();
  return withClock(Clock(() => testNow.add(started.elapsed)), body);
}
