import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syberia/src/network_vpn.dart';
import 'package:syberia/src/ui/brand/brand_events.dart';

import 'support/test_clock.dart';

/// Runs before every test file in this directory.
///
/// Tests have no app directory. Answering path_provider at once makes the
/// snapshot store keep the snapshot in SharedPreferences, as on the web;
/// without an answer a widget test would wait for the platform forever.
/// For the same reason every test gets an empty secure storage in memory.
/// The logo follows the calendar, so tests run on an ordinary day unless
/// they pick one; and the phone has no VPN on unless a test says so.
/// Widget tests start at [testNow], whenever they run.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  _FixedClockBinding();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => null,
      );
  setUp(() {
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(
      {},
    );
    BrandEvents.clock = () => testNow;
    BrandEvents.override = null;
    Vpn.simulated = false;
    Vpn.check = () async => false;
  });
  await testMain();
}

/// Starts each widget test's fake time at [testNow] instead of the real
/// time: Flutter's fake clock begins at whatever [clock] says.
class _FixedClockBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  Future<void> runTest(
    Future<void> Function() testBody,
    VoidCallback invariantTester, {
    String description = '',
  }) => withClock(
    Clock.fixed(testNow),
    () => super.runTest(testBody, invariantTester, description: description),
  );
}
