import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/background_notifications.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/data/librus/librus_client.dart';
import 'package:syberia/src/data/snapshot_cache.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/home_widget.dart';
import 'package:syberia/src/live_activity.dart';
import 'package:syberia/src/school_notifications.dart';

const _profile = StudentProfile(
  id: 's1',
  name: 'Test',
  school: 'School',
  provider: 'Librus Synergia',
);

AppSnapshot _snapshot(String tag, DateTime lastSync) => AppSnapshot(
  profile: _profile,
  lessons: [
    Lesson(
      id: 'l-$tag',
      subject: tag,
      teacher: '',
      room: '',
      start: DateTime(2026, 10, 19, 8),
      end: DateTime(2026, 10, 19, 8, 45),
    ),
  ],
  grades: [
    Grade(
      id: 'g-$tag',
      subject: tag,
      value: '5',
      description: '',
      date: DateTime(2026, 10, 1),
      weight: 1,
      semester: 1,
    ),
  ],
  events: const [],
  messages: [
    SchoolMessage(
      id: 'm-$tag',
      sender: 'x',
      subject: tag,
      preview: '',
      receivedAt: DateTime(2026, 10, 1),
    ),
  ],
  attendance: const [],
  announcements: const [],
  notices: const [],
  lastSync: lastSync,
);

class _Client extends LibrusClient {
  _Client(this.response);
  final AppSnapshot response;
  final calls = <Set<LibrusPart>?>[];
  @override
  Future<AppSnapshot?> restoreAndFetch({Set<LibrusPart>? parts}) async {
    calls.add(parts);
    return response;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void seed(AppSnapshot saved) => SharedPreferences.setMockInitialValues({
    'active_profile_v1': jsonEncode(_profile.toJson()),
    'last_librus_snapshot_v1': SnapshotCache.encode(saved),
  });

  test('right after a sync the background check downloads nothing', () async {
    seed(_snapshot('old', clock.now().subtract(const Duration(minutes: 5))));
    final client = _Client(_snapshot('new', clock.now()));
    final repository = AppRepository(librusClient: client);
    expect(await repository.fetchBackgroundSnapshot(), isNull);
    expect(client.calls, isEmpty);
  });

  test('only enabled parts are downloaded, the rest is kept', () async {
    seed(_snapshot('old', clock.now().subtract(const Duration(hours: 1))));
    final client = _Client(_snapshot('new', clock.now()));
    final repository = AppRepository(librusClient: client);
    final live = (await repository.fetchBackgroundSnapshot(
      parts: {LibrusPart.grades},
    ))!;
    expect(client.calls.single, {LibrusPart.grades});
    expect(live.grades.single.id, 'g-new');
    expect(live.messages.single.id, 'm-old');
    expect(live.lessons.map((l) => l.id), ['l-old'], reason: 'no duplicates');
    final saved = await AppRepository().load();
    expect(saved.grades.single.id, 'g-new');
    expect(saved.messages.single.id, 'm-old');
  });

  test('without a saved snapshot everything is downloaded', () async {
    SharedPreferences.setMockInitialValues({
      'active_profile_v1': jsonEncode(_profile.toJson()),
    });
    final client = _Client(_snapshot('new', clock.now()));
    final repository = AppRepository(librusClient: client);
    await repository.fetchBackgroundSnapshot(parts: {LibrusPart.grades});
    expect(client.calls.single, isNull);
  });

  test('parts follow the notification settings', () {
    expect(
      backgroundParts(const SchoolNotificationSettings()),
      // Lucky numbers have no notification category; this check follows the
      // enabled categories rather than every optional diary module.
      {
        LibrusPart.grades,
        LibrusPart.timetable,
        LibrusPart.events,
        LibrusPart.homework,
        LibrusPart.attendance,
        LibrusPart.announcements,
        LibrusPart.notices,
        LibrusPart.messages,
      },
    );
    expect(
      backgroundParts(
        const SchoolNotificationSettings(
          categories: {
            SchoolNotificationCategory.grades: false,
            SchoolNotificationCategory.events: false,
            SchoolNotificationCategory.attendance: false,
          },
        ),
      ),
      {
        LibrusPart.messages,
        LibrusPart.announcements,
        LibrusPart.notices,
        LibrusPart.events,
        LibrusPart.homework,
        LibrusPart.timetable,
      },
    );
    expect(
      backgroundParts(const SchoolNotificationSettings(enabled: false)),
      isEmpty,
    );
  });

  test('configureBackgroundNotifications schedules and cancels on Android and '
      'iOS, and skips web and desktop', () async {
    final scheduler = _FakeScheduler();

    await initializeBackgroundNotifications(
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      false,
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.android,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      false,
      scheduler: scheduler,
      platform: TargetPlatform.android,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.linux,
      isWeb: false,
    );
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: true,
    );

    expect(scheduler.events, [
      'init',
      'registerIos',
      'cancel:$iosBackgroundTaskId',
      'registerAndroid',
      'cancel:$androidBackgroundTaskId',
    ]);
    expect(isBackgroundSyncTask(androidBackgroundTaskId), isTrue);
    expect(isBackgroundSyncTask(iosBackgroundTaskId), isTrue);
    expect(isBackgroundSyncTask('unrelated'), isFalse);
  });

  test('on iOS a queued check is not asked for again, which would move it '
      'later', () async {
    final scheduler = _FakeScheduler()..scheduled.add(iosBackgroundTaskId);
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: false,
    );
    expect(scheduler.events, isEmpty);

    scheduler.scheduled.clear();
    await configureBackgroundNotifications(
      true,
      scheduler: scheduler,
      platform: TargetPlatform.iOS,
      isWeb: false,
    );
    expect(scheduler.events, ['registerIos']);
  });

  test('downloads get the budget left after the time kept for the rest', () {
    expect(
      backgroundFetchBudget(iosBackgroundTimeBudget, Duration.zero),
      iosBackgroundTimeBudget - backgroundFinishReserve,
    );
    expect(
      backgroundFetchBudget(
        iosBackgroundTimeBudget,
        const Duration(seconds: 4),
      ),
      iosBackgroundTimeBudget -
          backgroundFinishReserve -
          const Duration(seconds: 4),
    );
    expect(
      backgroundFetchBudget(
        iosBackgroundTimeBudget,
        const Duration(seconds: 30),
      ),
      Duration.zero,
    );
  });

  test('BackgroundCheckRecord persists and reloads cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await BackgroundCheckRecord.load(), isNull);
    final at = DateTime(2026, 12, 8, 12, 30);
    await BackgroundCheckRecord.save(
      BackgroundCheckRecord(at: at, checked: 2, notified: 1, source: 'ios'),
    );
    final loaded = await BackgroundCheckRecord.load();
    expect(loaded, isNotNull);
    expect(loaded!.at, at);
    expect(loaded.checked, 2);
    expect(loaded.notified, 1);
    expect(loaded.source, 'ios');
    expect(loaded.error, isNull);
  });

  test(
    'fetchBackgroundSnapshots respects time budget and per-profile parts',
    () async {
      seed(_snapshot('old', clock.now().subtract(const Duration(hours: 1))));
      final slowClient = _SlowClient(_snapshot('new', clock.now()));
      final repository = AppRepository(librusClient: slowClient);
      final timedOut = await repository.fetchBackgroundSnapshots(
        partsFor: (_) => {LibrusPart.grades},
        timeout: const Duration(milliseconds: 20),
      );
      expect(timedOut, isEmpty);
      // The download given up keeps nothing when it ends after all, so the
      // next check fetches it again and notifies of it.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final kept = await AppRepository().load();
      expect(kept.grades.single.id, 'g-old');

      // Empty per-profile parts skips the network fetch altogether.
      final fastClient = _Client(_snapshot('new', clock.now()));
      final repo2 = AppRepository(librusClient: fastClient);
      final skipped = await repo2.fetchBackgroundSnapshots(
        partsFor: (_) => const {},
      );
      expect(skipped, isEmpty);
      expect(fastClient.calls, isEmpty);
    },
  );

  test('refreshHomeWidgetsInBackground updates the widget bridge with '
      'refreshed lessons', () async {
    seed(_snapshot('old', clock.now().subtract(const Duration(hours: 1))));
    final repository = AppRepository();
    await repository.load();
    final bridge = _RecordingWidgetBridge();
    final refreshed = _snapshot('fresh', clock.now());
    await refreshHomeWidgetsInBackground(
      repository,
      bridge,
      checked: {repository.activeProfile!.id: refreshed},
    );
    expect(bridge.payloads, hasLength(1));
    expect(bridge.payloads.single, contains('"locale"'));
  });

  test('on Android the background hands the lesson notification the coming '
      'days, and an empty list once it is turned off', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final now = clock.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 8);
    final saved = _snapshot('old', now);
    seed(
      AppSnapshot(
        profile: saved.profile,
        lessons: [
          Lesson(
            id: 'l1',
            subject: 'Fizyka',
            teacher: '',
            room: '12',
            start: tomorrow,
            end: tomorrow.add(const Duration(minutes: 45)),
          ),
        ],
        grades: const [],
        events: const [],
        messages: const [],
        attendance: const [],
        announcements: const [],
        notices: const [],
        lastSync: now,
      ),
    );
    final repository = AppRepository();
    await repository.load();
    const key = 'flutter.${LiveActivityBridge.backgroundScheduleKey}';

    await refreshLiveActivityInBackground(
      repository,
      const LiveActivityBridge(),
    );
    final schedule = jsonDecode(
      (await SharedPreferences.getInstance()).getString(
        LiveActivityBridge.backgroundScheduleKey,
      )!,
    ) as List;
    expect([for (final state in schedule) state['phase']], ['break', 'lesson']);
    expect(schedule.first['subject'], 'Fizyka');
    expect(key, 'flutter.background_live_lessons_v1');

    await repository.saveLiveActivity(false);
    await refreshLiveActivityInBackground(
      repository,
      const LiveActivityBridge(),
    );
    expect(
      (await SharedPreferences.getInstance()).getString(
        LiveActivityBridge.backgroundScheduleKey,
      ),
      '[]',
    );
  });
}

class _FakeScheduler implements BackgroundTaskScheduler {
  final events = <String>[];
  final scheduled = <String>{};

  @override
  Future<bool> isScheduled(String uniqueName) async =>
      scheduled.contains(uniqueName);

  @override
  Future<void> initialize() async => events.add('init');

  @override
  Future<void> registerAndroid() async => events.add('registerAndroid');

  @override
  Future<void> registerIos() async => events.add('registerIos');

  @override
  Future<void> cancel(String uniqueName) async =>
      events.add('cancel:$uniqueName');
}

class _SlowClient extends LibrusClient {
  _SlowClient(this.response);
  final AppSnapshot response;

  @override
  Future<AppSnapshot?> restoreAndFetch({Set<LibrusPart>? parts}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return response;
  }
}

class _RecordingWidgetBridge extends HomeWidgetBridge {
  final payloads = <String>[];

  @override
  Future<bool> tryUpdate(
    String payload, {
    Map<String, String> profiles = const {},
  }) async {
    payloads.add(payload);
    return true;
  }
}
