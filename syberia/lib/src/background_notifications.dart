import 'dart:convert';
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'data/app_repository.dart';
import 'domain/diary_part.dart';
import 'domain/models.dart';
import 'domain/profiles.dart';
import 'domain/together.dart';
import 'home_widget.dart';
import 'l10n/app_localizations.dart';
import 'live_activity.dart';
import 'school_notifications.dart';

/// Unique task name kept on Android so existing installations update in place.
const androidBackgroundTaskId = 'siberiagb_librus_notification_check';

/// Reverse-DNS BGAppRefreshTask identifier registered in Info.plist and
/// AppDelegate.swift for iOS background sync.
const iosBackgroundTaskId = 'app.siberiagb.client.background_sync';

/// Target interval for periodic background checks on Android and iOS.
const backgroundSyncInterval = Duration(minutes: 30);

/// The whole background check on iOS, from the moment Dart runs to the
/// last notification and widget update. BGAppRefreshTask gets about 30 s,
/// and starting the Flutter engine takes some of them before Dart runs.
const iosBackgroundTimeBudget = Duration(seconds: 22);

/// The whole background check on Android, so stalled requests cannot hang.
const androidBackgroundTimeBudget = Duration(seconds: 60);

/// Kept out of the download time for what follows it: notifications, test
/// reminders and the home screen widgets.
const backgroundFinishReserve = Duration(seconds: 5);

/// How long downloads may take when [elapsed] of the [total] budget is gone
/// and [backgroundFinishReserve] stays for the work after them.
@visibleForTesting
Duration backgroundFetchBudget(Duration total, Duration elapsed) {
  final left = total - backgroundFinishReserve - elapsed;
  return left.isNegative ? Duration.zero : left;
}

/// SharedPreferences key storing non-sensitive metadata of the latest
/// background check for the debug menu and diagnostics report.
const lastBackgroundCheckKey = 'last_background_check_v1';

/// Non-sensitive summary of a background sync run.
@immutable
class BackgroundCheckRecord {
  const BackgroundCheckRecord({
    required this.at,
    required this.checked,
    required this.notified,
    required this.source,
    this.error,
  });

  final DateTime at;
  final int checked;
  final int notified;
  final String source;
  final String? error;

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'checked': checked,
    'notified': notified,
    'source': source,
    'error': ?error,
  };

  static BackgroundCheckRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final atRaw = raw['at'];
    if (atRaw is! String) return null;
    final at = DateTime.tryParse(atRaw)?.toLocal();
    if (at == null) return null;
    final checked = raw['checked'];
    final notified = raw['notified'];
    final source = raw['source'];
    if (checked is! int || notified is! int || source is! String) return null;
    return BackgroundCheckRecord(
      at: at,
      checked: checked,
      notified: notified,
      source: source,
      error: raw['error'] is String ? raw['error'] as String : null,
    );
  }

  static Future<BackgroundCheckRecord?> load({
    Future<SharedPreferences>? preferences,
    bool reload = true,
  }) async {
    try {
      final prefs = await (preferences ?? SharedPreferences.getInstance());
      if (reload) await prefs.reload();
      final raw = prefs.getString(lastBackgroundCheckKey);
      if (raw == null || raw.isEmpty) return null;
      return fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  static Future<void> save(
    BackgroundCheckRecord record, {
    Future<SharedPreferences>? preferences,
  }) async {
    try {
      final prefs = await (preferences ?? SharedPreferences.getInstance());
      await prefs.setString(
        lastBackgroundCheckKey,
        jsonEncode(record.toJson()),
      );
    } on Object {
      // Telemetry must never break background execution.
    }
  }
}

/// Abstracts WorkManager registration so platform-specific scheduling logic
/// can be verified in unit tests.
@visibleForTesting
abstract interface class BackgroundTaskScheduler {
  Future<void> initialize();
  Future<void> registerAndroid();
  Future<void> registerIos();
  Future<void> cancel(String uniqueName);

  /// Whether a request for [uniqueName] waits in the system's queue.
  Future<bool> isScheduled(String uniqueName);
}

class _WorkmanagerScheduler implements BackgroundTaskScheduler {
  const _WorkmanagerScheduler();

  @override
  Future<void> initialize() =>
      Workmanager().initialize(schoolNotificationCallbackDispatcher);

  @override
  Future<void> registerAndroid() => Workmanager().registerPeriodicTask(
    androidBackgroundTaskId,
    androidBackgroundTaskId,
    frequency: backgroundSyncInterval,
    // Updating the existing task also brings it the battery rule.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    constraints: Constraints(
      networkType: NetworkType.connected,
      requiresBatteryNotLow: true,
    ),
  );

  @override
  Future<void> registerIos() => Workmanager().registerPeriodicTask(
    iosBackgroundTaskId,
    iosBackgroundTaskId,
    frequency: backgroundSyncInterval,
    // workmanager_apple maps initialDelay to BGAppRefreshTaskRequest's
    // earliestBeginDate (ignoring frequency).
    initialDelay: backgroundSyncInterval,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );

  @override
  Future<void> cancel(String uniqueName) =>
      Workmanager().cancelByUniqueName(uniqueName);

  @override
  Future<bool> isScheduled(String uniqueName) async {
    try {
      return await Workmanager().isScheduledByUniqueName(uniqueName);
    } on Object {
      // Unknown: asking again only moves the next check later.
      return false;
    }
  }
}

/// Whether [task] is one of SiberiaGB's registered background sync tasks.
/// The old iOS background fetch never comes: iOS turns it off for an app
/// that lists BGTaskSchedulerPermittedIdentifiers in Info.plist.
@visibleForTesting
bool isBackgroundSyncTask(String task) =>
    task == androidBackgroundTaskId || task == iosBackgroundTaskId;

Future<void> initializeBackgroundNotifications({
  @visibleForTesting BackgroundTaskScheduler? scheduler,
  @visibleForTesting TargetPlatform? platform,
  @visibleForTesting bool? isWeb,
}) async {
  final web = isWeb ?? kIsWeb;
  final target = platform ?? defaultTargetPlatform;
  if (web ||
      (target != TargetPlatform.android && target != TargetPlatform.iOS)) {
    return;
  }
  await (scheduler ?? const _WorkmanagerScheduler()).initialize();
}

Future<void> configureBackgroundNotifications(
  bool enabled, {
  @visibleForTesting BackgroundTaskScheduler? scheduler,
  @visibleForTesting TargetPlatform? platform,
  @visibleForTesting bool? isWeb,
}) async {
  final web = isWeb ?? kIsWeb;
  final target = platform ?? defaultTargetPlatform;
  if (web ||
      (target != TargetPlatform.android && target != TargetPlatform.iOS)) {
    return;
  }
  final backend = scheduler ?? const _WorkmanagerScheduler();
  final taskId = target == TargetPlatform.iOS
      ? iosBackgroundTaskId
      : androidBackgroundTaskId;
  if (!enabled) {
    await backend.cancel(taskId);
    return;
  }
  if (target == TargetPlatform.iOS) {
    // Every request restarts the 30 minute wait, and the app asks after
    // each sync and setting change. Once queued, the plugin itself queues
    // the next run whenever one starts.
    if (!await backend.isScheduled(iosBackgroundTaskId)) {
      await backend.registerIos();
    }
  } else {
    await backend.registerAndroid();
  }
}

@pragma('vm:entry-point')
void schoolNotificationCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    final started = Stopwatch()..start();
    if (!isBackgroundSyncTask(task)) return true;
    final ios = task == iosBackgroundTaskId;
    final source = ios ? 'ios' : 'android';
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      final repository = AppRepository();
      if (!await repository.reloadAutoSyncOnOpen()) return true;
      final notifications = SchoolNotificationService(
        FlutterSchoolNotificationPresenter(),
      );
      final profiles = await repository.loadProfiles(reload: true);
      final needsCheck = await anyProfileNeedsBackgroundCheck(
        profiles,
        notifications,
      );
      if (!needsCheck) {
        // Nothing to fetch, but the lesson on the lock screen moves on.
        await refreshLiveActivityInBackground(
          repository,
          const LiveActivityBridge(),
        );
        return true;
      }
      await notifications.initialize();
      await checkProfilesInBackground(
        repository,
        notifications,
        null,
        homeWidget: const HomeWidgetBridge(),
        liveActivity: const LiveActivityBridge(),
        timeBudget: backgroundFetchBudget(
          ios ? iosBackgroundTimeBudget : androidBackgroundTimeBudget,
          started.elapsed,
        ),
        source: source,
      );
      return true;
    } on Object catch (error) {
      await BackgroundCheckRecord.save(
        BackgroundCheckRecord(
          at: clock.now(),
          checked: 0,
          notified: 0,
          source: source,
          error: error.runtimeType.toString(),
        ),
      );
      // Network and authentication failures must not generate false alerts
      // or cause iOS to penalize future BGAppRefreshTask scheduling.
      return true;
    }
  });
}

/// True when at least one profile with notifications enabled needs either
/// live alerts or test reminders refreshed in the background.
Future<bool> anyProfileNeedsBackgroundCheck(
  List<SchoolProfile> profiles,
  SchoolNotificationService notifications,
) async {
  final base = await notifications.loadSettings(reload: true);
  if (!base.enabled) return false;
  if (profiles.isEmpty) return base.needsBackgroundCheck;
  for (final profile in profiles) {
    if (!profile.notify) continue;
    final profileSettings = await notifications.settingsForProfile(
      profile,
      reload: false,
    );
    if (profileSettings.needsBackgroundCheck) return true;
  }
  return false;
}

/// Fetches every profile with notifications on and notifies of what is new
/// in each. News of a profile other than the open one puts a dot on it.
/// Test reminders and home screen widgets are updated after a fetch.
/// Gives how many profiles were fetched: none synced in the last
/// [AppRepository.backgroundPause] is.
Future<int> checkProfilesInBackground(
  AppRepository repository,
  SchoolNotificationService notifications,
  SchoolNotificationSettings? settings, {
  HomeWidgetBridge? homeWidget,
  LiveActivityBridge? liveActivity,
  Duration? timeBudget,
  String? source,
}) async {
  final profiles = await repository.loadProfiles(reload: true);
  final partsByProfile = <String, Set<DiaryPart>>{};
  if (settings != null) {
    final shared = backgroundParts(settings);
    for (final profile in profiles) {
      if (profile.notify) partsByProfile[profile.id] = shared;
    }
  } else {
    // Load preferences once, then resolve per-profile defaults without
    // repeated IPC reloads.
    await notifications.loadSettings(reload: true);
    for (final profile in profiles) {
      if (!profile.notify) continue;
      final profileSettings = await notifications.settingsForProfile(
        profile,
        reload: false,
      );
      partsByProfile[profile.id] = backgroundParts(profileSettings);
    }
  }

  final checked = await repository.fetchBackgroundSnapshots(
    partsFor: (profile) => partsByProfile[profile.id] ?? const {},
    timeout: timeBudget,
  );
  if (checked.isEmpty) {
    if (source != null) {
      await BackgroundCheckRecord.save(
        BackgroundCheckRecord(
          at: clock.now(),
          checked: 0,
          notified: 0,
          source: source,
        ),
      );
    }
    return 0;
  }

  final latestProfiles = await repository.loadProfiles();
  final open = repository.activeProfile;
  String? name(SchoolProfile profile) =>
      notificationName(profile, latestProfiles);
  var notified = 0;
  var timetableUpdated = false;
  for (final (profile, snapshot) in checked) {
    final news = await notifications.processSnapshot(
      snapshot,
      profile: profile,
      name: name(profile),
    );
    if (news) {
      notified++;
      if (profile.id != open?.id) {
        await repository.setProfileNews(profile.id, true);
      }
    }
    final requested = partsByProfile[profile.id];
    if (requested == null || requested.contains(DiaryPart.timetable)) {
      timetableUpdated = true;
    }
  }

  await notifications.updateAllReminders([
    for (final (profile, snapshot) in await repository.notifyingSnapshots())
      ReminderSource(snapshot, profile: profile, name: name(profile)),
  ]);

  if (homeWidget != null && timetableUpdated) {
    await refreshHomeWidgetsInBackground(
      repository,
      homeWidget,
      checked: {
        for (final (profile, snapshot) in checked) profile.id: snapshot,
      },
    );
  }

  if (liveActivity != null) {
    await refreshLiveActivityInBackground(
      repository,
      liveActivity,
      checked: {
        for (final (profile, snapshot) in checked) profile.id: snapshot,
      },
    );
  }

  if (source != null) {
    await BackgroundCheckRecord.save(
      BackgroundCheckRecord(
        at: clock.now(),
        checked: checked.length,
        notified: notified,
        source: source,
      ),
    );
  }
  return checked.length;
}

/// Moves the lesson Live Activity on to the lesson of now, from the open
/// profile's saved data or [checked]. iOS lets only the app on screen start
/// one, so this only updates or ends a running one. On Android it hands the
/// notification the coming days' schedule through SharedPreferences, as a
/// headless worker has no channel.
Future<void> refreshLiveActivityInBackground(
  AppRepository repository,
  LiveActivityBridge bridge, {
  Map<String, AppSnapshot> checked = const {},
}) async {
  if (!bridge.supported) return;
  try {
    final profiles = await repository.loadProfiles();
    final open = profiles.isEmpty ? null : repository.activeProfile;
    if (open == null || !await repository.reloadLiveActivity()) {
      if (bridge.android) {
        await repository.saveBackgroundLiveSchedule('[]');
      } else {
        await bridge.end();
      }
      return;
    }
    final languageCode = await repository.loadLocale();
    final l10n = AppLocalizations(
      languageCode == null
          ? PlatformDispatcher.instance.locale
          : Locale(languageCode),
    );
    final data =
        checked[open.id] ?? await repository.loadProfileSnapshot(open.id);
    final shortNames = await repository.loadSubjectShortNamesOf(open.id);
    if (bridge.android) {
      await repository.saveBackgroundLiveSchedule(
        LiveActivityBridge.encodeSchedule(
          buildLiveLessonSchedule(
            data,
            clock.now(),
            l10n,
            shortNames: shortNames,
          ),
        ),
      );
      return;
    }
    await bridge.show(
      buildLiveLessonState(data, clock.now(), l10n, shortNames: shortNames),
      profile: open.id,
    );
  } on Object {
    // The Live Activity is best effort and must not fail the background sync.
  }
}

/// Refreshes home screen widgets using the latest saved snapshots (preferring
/// [checked] in memory to avoid re-reading disk). Falls back to writing
/// [HomeWidgetBridge.backgroundPayloadKey] on Android when running inside a
/// headless WorkManager engine without [MainActivity]'s MethodChannel.
Future<void> refreshHomeWidgetsInBackground(
  AppRepository repository,
  HomeWidgetBridge widget, {
  Map<String, AppSnapshot> checked = const {},
}) async {
  try {
    final profiles = await repository.loadProfiles();
    final open = repository.activeProfile;
    if (profiles.isEmpty || open == null) return;
    final languageCode = await repository.loadLocale();
    final l10n = AppLocalizations(
      languageCode == null
          ? PlatformDispatcher.instance.locale
          : Locale(languageCode),
    );
    final now = clock.now();

    Future<AppSnapshot> snapshotOf(String profileId) async =>
        checked[profileId] ?? await repository.loadProfileSnapshot(profileId);

    Future<String> payloadOf(SchoolProfile profile) async {
      final data = await snapshotOf(profile.id);
      final shortNames = await repository.loadSubjectShortNamesOf(profile.id);
      return buildHomeWidgetPayload(
        data,
        now,
        l10n,
        shortNames: shortNames,
        average: await repository.loadGradeAverageSettings(
          profileId: profile.id,
        ),
        doneHomework: (await repository.loadDoneHomework(profileId: profile.id))
            .keys
            .toSet(),
      );
    }

    String primaryPayload;
    final perProfile = <String, String>{};
    if (profiles.length < 2) {
      primaryPayload = await payloadOf(open);
    } else {
      final widgetProfileId = await repository.loadWidgetProfile() ?? open.id;
      final included = [
        for (final profile in profiles)
          if (profile.together) profile,
      ];
      final canBeTogether = included.length >= 2;
      Future<String>? togetherCache;
      Future<String> togetherPayload() => togetherCache ??= () async {
        final merged = mergeSnapshots([
          for (final profile in included)
            (profile, await snapshotOf(profile.id)),
        ]);
        final shortNames = <String, String>{
          for (final profile in included.reversed)
            ...await repository.loadSubjectShortNamesOf(profile.id),
        };
        return buildHomeWidgetPayload(
          merged,
          now,
          l10n,
          shortNames: shortNames,
        );
      }();

      final shown = profiles.firstWhere(
        (profile) => profile.id == widgetProfileId,
        orElse: () => open,
      );
      primaryPayload = widgetProfileId == togetherId && canBeTogether
          ? await togetherPayload()
          : await payloadOf(shown);
      if (widget.configurableInApp) {
        for (final profile in profiles) {
          perProfile[profile.id] = await payloadOf(profile);
        }
        if (canBeTogether) {
          perProfile[togetherId] = await togetherPayload();
        }
      }
    }

    final delivered = await widget.tryUpdate(
      primaryPayload,
      profiles: perProfile,
    );
    if (!delivered &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      await repository.saveBackgroundWidgetPayload(
        primaryPayload,
        profiles: perProfile,
      );
    }
  } on Object {
    // Widget refresh is best effort and must not fail the background sync.
  }
}

/// What the background check downloads: only what a notification or the
/// test reminders are on for.
@visibleForTesting
Set<DiaryPart> backgroundParts(SchoolNotificationSettings settings) => {
  if (settings.allows(SchoolNotificationCategory.grades)) DiaryPart.grades,
  if (settings.allows(SchoolNotificationCategory.messages)) DiaryPart.messages,
  if (settings.allows(SchoolNotificationCategory.announcements))
    DiaryPart.announcements,
  if (settings.allows(SchoolNotificationCategory.notices)) DiaryPart.notices,
  if (settings.allows(SchoolNotificationCategory.attendance))
    DiaryPart.attendance,
  // Events and homework arrive in one list, so they come together. The
  // reminders need them to know about new tests.
  if (settings.allows(SchoolNotificationCategory.events) ||
      settings.allows(SchoolNotificationCategory.homework) ||
      settings.remindersOn) ...[
    DiaryPart.events,
    DiaryPart.homework,
  ],
  if (settings.allows(SchoolNotificationCategory.timetable))
    DiaryPart.timetable,
};
