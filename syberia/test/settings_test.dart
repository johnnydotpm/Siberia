import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/app_build_info.dart';
import 'package:syberia/src/app_update.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/domain/profiles.dart';
import 'package:syberia/src/school_notifications.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/test_reminders.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

int _semester() {
  final month = clock.now().month;
  return month >= 2 && month <= 8 ? 2 : 1;
}

Grade _grade(String id, String value, double weight) => Grade(
  id: id,
  subject: 'Math',
  value: value,
  description: '',
  date: clock.now().subtract(const Duration(days: 30)),
  weight: weight,
  semester: _semester(),
);

/// The releases the app was asked to download, for the in-app update.
final _updateDownloads = <String>[];

Future<AppController> _pump(
  WidgetTester tester, {
  String? latestVersion,
  List<Grade> grades = const [],
  SchoolNotificationService? notifications,
}) async {
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(
    _Repository(
      AppSnapshot(
        profile: const StudentProfile(
          id: 'test',
          name: 'Demo Student',
          school: 'Liceum nr 1',
          provider: 'Librus Synergia',
        ),
        lessons: const [],
        grades: grades,
        events: const [],
        messages: const [],
        attendance: const [],
        announcements: const [],
        notices: const [],
        lastSync: clock.now().subtract(const Duration(minutes: 5)),
      ),
      latestVersion: latestVersion,
    ),
    updatesEnabled: false,
    notifications: notifications,
  );
  await controller.bootstrap();
  controller.selectTab(9);
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () => SharedPreferences.setMockInitialValues({'app_design_v1': 'classic'}),
  );

  testWidgets('settings are grouped, with the account on top', (tester) async {
    await _pump(tester);

    final profile = find.byKey(const ValueKey('settings-profile'));
    for (final text in ['Demo Student', 'Liceum nr 1', 'Synced 5 min ago']) {
      expect(
        find.descendant(of: profile, matching: find.text(text)),
        findsOneWidget,
      );
    }
    for (final section in [
      'Appearance',
      'Sync and notifications',
      'Screens',
      'About',
    ]) {
      expect(find.text(section), findsOneWidget, reason: section);
    }
    expect(find.text('On · 8 of 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('notification categories live in their own sheet', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notification-grades')));
    await tester.pumpAndSettle();
    expect(
      controller.notificationSettings.allows(SchoolNotificationCategory.grades),
      isFalse,
    );

    await tester.tap(find.byKey(const ValueKey('notifications-master')));
    await tester.pumpAndSettle();
    expect(controller.notificationSettings.enabled, isFalse);
    // With notifications off the categories cannot be changed.
    final messages = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('notification-messages')),
    );
    expect(messages.onChanged, isNull);

    Navigator.of(
      tester.element(find.byKey(const ValueKey('notification-settings-sheet'))),
    ).pop();
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('test reminders are set in the notifications sheet', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();

    final morning = find.byKey(const ValueKey('reminder-morning'));
    await tester.ensureVisible(morning);
    await tester.pumpAndSettle();
    expect(find.text('7:00 AM · change time'), findsOneWidget);
    expect(find.text('7:00 PM · change time'), findsOneWidget);
    await tester.tap(
      find.descendant(of: morning, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(controller.notificationSettings.reminders.morning, isTrue);
    expect(controller.notificationSettings.reminders.evening, isTrue);

    final homework = find.byKey(const ValueKey('reminder-homework'));
    await tester.ensureVisible(homework);
    await tester.tap(homework);
    await tester.pumpAndSettle();
    expect(controller.notificationSettings.reminders.homework, isTrue);

    // A tap on the row asks for the time.
    await tester.tap(find.text('The evening before'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(controller.notificationSettings.reminders.eveningMinutes, 19 * 60);

    // With notifications off the reminders cannot be changed.
    await tester.ensureVisible(
      find.byKey(const ValueKey('notifications-master')),
    );
    await tester.tap(find.byKey(const ValueKey('notifications-master')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(morning);
    final disabled = tester.widget<Switch>(
      find.descendant(of: morning, matching: find.byType(Switch)),
    );
    expect(disabled.onChanged, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a denied permission is explained inside the sheet', (
    tester,
  ) async {
    final controller = await _pump(
      tester,
      notifications: SchoolNotificationService(_DenyingPresenter()),
    );
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();
    final notice = find.byKey(const ValueKey('notification-permission-denied'));
    expect(notice, findsNothing);

    // Turning a category back on asks for the permission, which is denied.
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('notification-grades')));
      await tester.pumpAndSettle();
    }
    expect(
      controller.notificationSettings.allows(SchoolNotificationCategory.grades),
      isTrue,
    );
    expect(notice, findsOneWidget);
    expect(
      find.text('Allow notifications in system settings.'),
      findsOneWidget,
    );

    // Turning something else off asks nothing; the others still need the
    // permission, so the notice stays.
    await tester.tap(find.byKey(const ValueKey('notification-messages')));
    await tester.pumpAndSettle();
    expect(notice, findsOneWidget);

    // Notifications off: nothing to ask for, so the notice goes.
    await tester.tap(find.byKey(const ValueKey('notifications-master')));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('language, theme and chart are picked with a tap', (
    tester,
  ) async {
    final controller = await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('settings-theme-dark')));
    await tester.pumpAndSettle();
    expect(controller.colorMode, AppColorMode.dark);

    await tester.tap(find.byKey(const ValueKey('settings-chart-bar')));
    await tester.pumpAndSettle();
    expect(controller.attendanceChartStyle, AttendanceChartStyle.bar);

    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-pl')));
    await tester.pumpAndSettle();
    expect(controller.locale, const Locale('pl'));
    expect(find.text('Wygląd'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the average preview follows the grade settings', (tester) async {
    await _pump(tester, grades: [_grade('a', '4+', 3), _grade('b', '3', 1)]);
    final preview = find.byKey(const ValueKey('settings-average-preview'));
    // 4+ counts as 4.5 by default: (4.5 + 3) / 2.
    expect(
      find.descendant(of: preview, matching: find.text('3.75')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('grade-weighted')));
    await tester.pumpAndSettle();
    // Weighted: (4.5 × 3 + 3) / 4.
    expect(
      find.descendant(of: preview, matching: find.text('4.13')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a check for updates says whether there is a newer version', (
    tester,
  ) async {
    final opened = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await _pump(tester, latestVersion: '99.0.0');
    await tester.tap(find.byKey(const ValueKey('settings-check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('Version 99.0.0 is available'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Version 99.0.0 is available'));
    await tester.pumpAndSettle();
    expect(opened, ['https://github.com/johnnydotpm/Siberia/releases/latest']);
    await tester.pumpWidget(const SizedBox.shrink());

    await _pump(tester, latestVersion: AppBuildInfo.version);
    await tester.tap(find.byKey(const ValueKey('settings-check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('You have the latest version'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('in the Android app the newer version is downloaded from the '
      'check for updates, not opened as a page', (tester) async {
    AppUpdater.supportedCheck = () async => true;
    addTearDown(() => AppUpdater.supportedCheck = () async => false);
    _updateDownloads.clear();
    final controller = await _pump(tester, latestVersion: '99.0.0');
    await tester.tap(find.byKey(const ValueKey('settings-check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('Version 99.0.0 is available'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(_updateDownloads, ['99.0.0']);
    expect(controller.updateStage, UpdateStage.failed);
    expect(
      find.text('Couldn\'t download the update. Tap to try again.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settings-check-updates')));
    await tester.pumpAndSettle();
    expect(_updateDownloads, ['99.0.0', '99.0.0']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('in the glass design the glass is made clearer or frostier, '
      'or solid, and stays so', (tester) async {
    SharedPreferences.setMockInitialValues({'app_design_v1': 'glass'});
    GlassPlatform.debugSetBackend(GlassBackend.rendered);
    addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
    final controller = await _pump(tester);
    expect(controller.glassDensity.value, GlassStyle.defaultDensity);

    final slider = find.byKey(const ValueKey('settings-glass-density-slider'));
    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    await tester.drag(slider, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(controller.glassDensity.value, 1);
    expect(tester.widget<GlassStyle>(find.byType(GlassStyle)).density, 1);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getDouble('glass_density_v1'), 1);

    await tester.tap(find.byKey(const ValueKey('settings-glass-solid')));
    await tester.pumpAndSettle();
    expect(controller.glassSolid, isTrue);
    expect(preferences.getBool('glass_solid_v1'), isTrue);
    expect(tester.widget<GlassStyle>(find.byType(GlassStyle)).solid, isTrue);
    // Nothing on the screen reads the page any more.
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('reset puts settings back but keeps short names', (tester) async {
    final controller = await _pump(tester);
    await controller.setColorMode(AppColorMode.amoled);
    await controller.setAttendanceChartStyle(AttendanceChartStyle.bar);
    await controller.setTodayLayout(TodayLayout.decode(['-grades']));
    await controller.setSubjectShortName('Matematyka', 'Mat');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-reset-confirm')));
    await tester.pumpAndSettle();

    expect(controller.colorMode, AppColorMode.system);
    expect(controller.attendanceChartStyle, AttendanceChartStyle.ring);
    expect(controller.todayLayout, TodayLayout.defaults);
    expect(controller.subjectShortNames, {'Matematyka': 'Mat'});
    expect(await AppRepository().loadColorMode(), AppColorMode.system);
    expect(find.text('Settings were reset'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('revoked OS notification permission is shown immediately when '
      'opening notification settings', (tester) async {
    await _pump(
      tester,
      notifications: SchoolNotificationService(_RevokedPresenter()),
    );
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('notification-permission-denied')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('notifications description stays neutral for one diary and names '
      'each diary when multiple are connected', (tester) async {
    // Single diary (default demo / Librus): neutral wording.
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();
    expect(find.text('New diary updates'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());

    // Two different diaries connected: names both.
    SharedPreferences.setMockInitialValues({
      'auto_sync_on_open_v1': false,
      'app_design_v1': 'classic',
      'app_locale_v1': 'en',
      'onboarding_done_v1': true,
      'profiles_v1': jsonEncode([
        const SchoolProfile(
          id: 'p1',
          account: 'a1',
          synergiaLogin: 'u1',
          name: 'Student A',
          providerId: 'librus',
        ).toJson(),
        const SchoolProfile(
          id: 'p2',
          account: 'a2',
          synergiaLogin: 'u2',
          name: 'Student B',
          slot: 1,
          providerId: 'vulcan',
          providerName: 'Vulcan',
        ).toJson(),
      ]),
      'active_profile_id_v1': 'p1',
    });
    final controller = AppController(
      AppRepository(),
      updatesEnabled: false,
      notifications: SchoolNotificationService(_DenyingPresenter()),
    );
    await controller.bootstrap();
    controller.selectTab(9);
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();
    expect(find.text('New updates: Librus, Vulcan'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _Repository extends AppRepository {
  _Repository(this.data, {this.latestVersion});
  final AppSnapshot data;
  final String? latestVersion;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<String?> fetchLatestReleaseVersion() async => latestVersion;

  @override
  Future<File?> downloadUpdate(
    String tag, {
    required bool arm64,
    void Function(int received, int total)? onProgress,
  }) async {
    _updateDownloads.add(tag);
    return null;
  }

  // The real one would reach Librus; the Today look-ahead asks for weeks.
  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}

class _DenyingPresenter implements SchoolNotificationPresenter {
  @override
  Future<List<String>> scheduledReminders() async => const [];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> show({
    required SchoolNotificationCategory category,
    required String title,
    required String body,
    int? id,
    NotificationTarget? target,
    String? channelId,
    String? channelName,
  }) async {}

  @override
  Future<NotificationTarget?> launchTarget() async => null;

  @override
  void onTap(void Function(NotificationTarget) callback) {}

  @override
  Future<void> scheduleReminders(
    List<TestReminder> reminders, {
    required String channelName,
  }) async {}
}

class _RevokedPresenter extends _DenyingPresenter
    implements NotificationPermissionInspector {
  @override
  Future<bool?> areNotificationsAllowed() async => false;
}
