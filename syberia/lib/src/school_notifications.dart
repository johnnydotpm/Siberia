import 'dart:convert';
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'domain/models.dart';
import 'domain/profiles.dart';
import 'domain/parent.dart';
import 'homework_done.dart';
import 'l10n/app_localizations.dart';
import 'test_reminders.dart';

/// The time now, from [clock]: the device's, or the one a test set.
DateTime _now() => clock.now();

enum SchoolNotificationCategory {
  grades,
  messages,
  announcements,
  notices,
  attendance,
  events,
  homework,
  timetable;

  int get tabIndex => switch (this) {
    grades => 2,
    messages => 5,
    announcements => 7,
    notices => 8,
    attendance => 6,
    events => 3,
    homework => 4,
    timetable => 1,
  };
}

/// What a tap on a notification opens: a part of the app, in the profile
/// the notification is about when it names one.
@immutable
class NotificationTarget {
  const NotificationTarget(this.category, {this.profileId});

  final SchoolNotificationCategory category;
  final String? profileId;

  /// `grades`, or `grades|` and the profile's id.
  String get payload =>
      profileId == null ? category.name : '${category.name}|$profileId';

  static NotificationTarget? parse(String? payload) {
    if (payload == null) return null;
    final split = payload.indexOf('|');
    final name = split < 0 ? payload : payload.substring(0, split);
    final profile = split < 0 ? null : payload.substring(split + 1);
    for (final category in SchoolNotificationCategory.values) {
      if (category.name == name) {
        return NotificationTarget(
          category,
          profileId: profile == null || profile.isEmpty ? null : profile,
        );
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationTarget &&
      other.category == category &&
      other.profileId == profileId;

  @override
  int get hashCode => Object.hash(category, profileId);
}

/// The number of a notification of [category] about the profile in [slot]:
/// each profile has ten, and the first profile keeps the numbers 1 to 8 it
/// had before profiles. Reminders start at 1000.
int notificationId(SchoolNotificationCategory category, {int slot = 0}) =>
    1 + slot * 10 + category.index;

/// The name in front of [profile]'s notifications: with more than one of
/// [profiles] on the phone, or on a parent's profile, whose child it names.
String? notificationName(SchoolProfile profile, List<SchoolProfile> profiles) =>
    profiles.length > 1 || profile.role == ProfileRole.parent
    ? profile.notificationName
    : null;

/// One profile's data for the test reminders. [name] goes in front of the
/// titles when the phone has more than one profile.
class ReminderSource {
  const ReminderSource(this.snapshot, {this.profile, this.name});

  final AppSnapshot snapshot;
  final SchoolProfile? profile;
  final String? name;
}

/// A change to a lesson the timetable notifications can be limited to.
enum TimetableChange {
  substitution,
  cancelled,
  moved;

  /// What happened to [lesson], or null when it takes place as planned.
  /// A moved lesson is also cancelled where it was, so it counts as moved.
  static TimetableChange? of(Lesson lesson) => lesson.movedTo != null
      ? moved
      : lesson.cancelled
      ? cancelled
      : lesson.substitution
      ? substitution
      : null;

  /// The translation key of its name.
  String get label => switch (this) {
    substitution => 'substitution',
    cancelled => 'lessonCancelled',
    moved => 'lessonMoved',
  };
}

class SchoolNotificationSettings {
  const SchoolNotificationSettings({
    this.enabled = true,
    this.categories = const {},
    this.reminders = const TestReminderSettings(),
    this.attendanceKinds = const {...AttendanceKind.values},
    this.timetableChanges = const {...TimetableChange.values},
  });

  /// What a parent hears of: grades, absences and lateness, notes,
  /// messages, announcements and lessons that do not take place; no events,
  /// no homework and no test reminders. The same as
  /// [SchoolNotifications.settingsForProfile] gives a parent who chose
  /// nothing yet.
  static const parentDefaults = SchoolNotificationSettings(
    categories: {
      SchoolNotificationCategory.events: false,
      SchoolNotificationCategory.homework: false,
    },
    reminders: TestReminderSettings(evening: false),
    attendanceKinds: {AttendanceKind.absent, AttendanceKind.late},
    timetableChanges: {TimetableChange.cancelled},
  );

  final bool enabled;
  final Map<SchoolNotificationCategory, bool> categories;
  final TestReminderSettings reminders;

  /// The attendance entries that notify, for example only absences.
  final Set<AttendanceKind> attendanceKinds;

  /// The lesson changes that notify.
  final Set<TimetableChange> timetableChanges;

  /// A category with nothing chosen inside it is as good as off, so the
  /// background check does not fetch it.
  bool allows(SchoolNotificationCategory category) =>
      enabled &&
      (categories[category] ?? true) &&
      switch (category) {
        SchoolNotificationCategory.attendance => attendanceKinds.isNotEmpty,
        SchoolNotificationCategory.timetable => timetableChanges.isNotEmpty,
        _ => true,
      };

  bool get hasEnabledCategory =>
      enabled && SchoolNotificationCategory.values.any(allows);

  /// Whether every kind of notification is on and the reminders are as they
  /// come: "all" in the setup.
  bool get everything =>
      enabled &&
      SchoolNotificationCategory.values.every(
        (category) => categories[category] ?? true,
      ) &&
      attendanceKinds.length == AttendanceKind.values.length &&
      timetableChanges.length == TimetableChange.values.length &&
      reminders == const TestReminderSettings();

  /// "All" in the setup: [everything] for a student, and the
  /// [parentDefaults] for a [parent].
  bool isAllFor({required bool parent}) {
    if (!parent) return everything;
    const all = parentDefaults;
    return enabled &&
        SchoolNotificationCategory.values.every(
          (category) =>
              (categories[category] ?? true) ==
              (all.categories[category] ?? true),
        ) &&
        setEquals(attendanceKinds, all.attendanceKinds) &&
        setEquals(timetableChanges, all.timetableChanges) &&
        reminders == all.reminders;
  }

  bool get remindersOn => enabled && reminders.any;

  /// Whether anything needs the background check: new data to report, or
  /// tests to keep the reminders up to date for.
  bool get needsBackgroundCheck => hasEnabledCategory || remindersOn;

  SchoolNotificationSettings copyWith({
    bool? enabled,
    SchoolNotificationCategory? category,
    bool? categoryEnabled,
    TestReminderSettings? reminders,
    Set<AttendanceKind>? attendanceKinds,
    Set<TimetableChange>? timetableChanges,
  }) => SchoolNotificationSettings(
    enabled: enabled ?? this.enabled,
    categories: category == null
        ? categories
        : {...categories, category: categoryEnabled ?? true},
    reminders: reminders ?? this.reminders,
    attendanceKinds: attendanceKinds ?? this.attendanceKinds,
    timetableChanges: timetableChanges ?? this.timetableChanges,
  );
}

abstract class SchoolNotificationPresenter {
  Future<void> initialize();
  Future<bool> requestPermission();

  /// Shows a notification of [category]. [id] replaces an earlier one with
  /// the same number; [target] is what a tap opens; [channelId] and
  /// [channelName] select and name the Android channel in system settings.
  /// Each falls back to the category.
  Future<void> show({
    required SchoolNotificationCategory category,
    required String title,
    required String body,
    int? id,
    NotificationTarget? target,
    String? channelId,
    String? channelName,
  });

  /// What the notification that opened the app points to, if one did.
  Future<NotificationTarget?> launchTarget();
  void onTap(void Function(NotificationTarget target) callback);

  /// Replaces every scheduled reminder with [reminders]; an empty list
  /// cancels them all.
  Future<void> scheduleReminders(
    List<TestReminder> reminders, {
    required String channelName,
  });

  /// The reminders the phone holds, as "title: body", for the debug menu.
  Future<List<String>> scheduledReminders();
}

/// Optional scheduling capability; simple desktop/test presenters remain valid.
abstract interface class DeferredSchoolNotificationPresenter {
  Future<void> defer({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required NotificationTarget target,
    required String channelName,
  });
  Future<void> cancelDeferred(int id);
}

/// Optional capability to inspect OS notification permission without prompting.
abstract interface class NotificationPermissionInspector {
  /// True when the OS currently allows notifications, false when denied,
  /// or null when the platform cannot report it.
  Future<bool?> areNotificationsAllowed();
}

class FlutterSchoolNotificationPresenter
    implements
        SchoolNotificationPresenter,
        DeferredSchoolNotificationPresenter,
        NotificationPermissionInspector {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  void Function(NotificationTarget)? _tapCallback;
  bool _ready = false;
  String? _lastRemindersSignature;
  final Map<int, String> _lastReminderSlots = {};

  @override
  Future<void> initialize() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          linux: LinuxInitializationSettings(defaultActionName: 'Open'),
          windows: WindowsInitializationSettings(
            appName: 'SiberiaGB',
            appUserModelId: 'SiberiaGB.Client',
            guid: 'db2c9659-91a2-462b-963b-ad063137c698',
          ),
          web: WebInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (response) {
          final target = NotificationTarget.parse(response.payload);
          if (target != null) _tapCallback?.call(target);
        },
      );
      _ready = true;
    } on Object {
      // Notifications must not prevent the rest of the app from opening.
    }
  }

  @override
  Future<bool?> areNotificationsAllowed() async {
    if (!_ready || kIsWeb) return null;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final status = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return status?.isEnabled;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final status = await _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return status?.isEnabled;
      }
      return null;
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      if (kIsWeb) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  WebFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      }
      if (defaultTargetPlatform == TargetPlatform.macOS) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      }
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> show({
    required SchoolNotificationCategory category,
    required String title,
    required String body,
    int? id,
    NotificationTarget? target,
    String? channelId,
    String? channelName,
  }) async {
    if (!_ready) return;
    final resolvedChannelId = channelId ?? 'siberiagb_${category.name}';
    final channel = channelName ?? title;
    final resolvedTarget = target ?? NotificationTarget(category);
    final threadId = resolvedTarget.profileId == null
        ? resolvedChannelId
        : '${resolvedChannelId}_${resolvedTarget.profileId}';
    final darwin = DarwinNotificationDetails(threadIdentifier: threadId);
    await _plugin.show(
      id: id ?? notificationId(category),
      title: title,
      body: body,
      payload: resolvedTarget.payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          resolvedChannelId,
          channel,
          channelDescription: 'SiberiaGB: $channel',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: darwin,
        macOS: darwin,
      ),
    );
  }

  @override
  Future<void> cancelDeferred(int id) async {
    if (_ready) await _plugin.cancel(id: id);
  }

  @override
  Future<void> defer({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required NotificationTarget target,
    required String channelName,
  }) async {
    if (!_ready || !_canSchedule) return;
    final threadId = target.profileId == null
        ? 'siberiagb_parent'
        : 'siberiagb_parent_${target.profileId}';
    await _zonedSchedule(
      id: id,
      at: at,
      title: title,
      body: body,
      payload: target.payload,
      channelId: 'siberiagb_parent',
      channelName: channelName,
      threadId: threadId,
    );
  }

  /// Reminders take the notification ids from here on.
  static const _firstReminderId = 1000;

  /// Exact alarms until the system refuses them; then inexact ones, which
  /// may come late.
  bool _exactAlarms = true;

  /// Scheduled notifications work on phones; elsewhere there are none.
  bool get _canSchedule =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _zonedSchedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
    required String channelId,
    required String channelName,
    required String threadId,
  }) async {
    Future<void> schedule() => _plugin.zonedSchedule(
      id: id,
      // A point in time, so no time zone database is needed: the local
      // time was turned into it when the notification was built.
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      title: title,
      body: body,
      payload: payload,
      androidScheduleMode: _exactAlarms
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'SiberiaGB: $channelName',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: DarwinNotificationDetails(threadIdentifier: threadId),
      ),
    );
    try {
      await schedule();
    } on PlatformException catch (error) {
      if (!_exactAlarms || error.code != 'exact_alarms_not_permitted') {
        rethrow;
      }
      _exactAlarms = false;
      await schedule();
    }
  }

  @override
  Future<void> scheduleReminders(
    List<TestReminder> reminders, {
    required String channelName,
  }) async {
    if (!_ready || !_canSchedule) return;
    final planned = reminders.take(maxTestReminders).toList(growable: false);
    final slotKeys = <int, String>{
      for (final (index, reminder) in planned.indexed)
        index:
            '${reminder.at.millisecondsSinceEpoch}|${reminder.title}|'
            '${reminder.body}|${reminder.profileId ?? ''}|$channelName',
    };
    final signature = slotKeys.values.join('\n');

    final existingById = <int, PendingNotificationRequest>{};
    try {
      for (final pending in await _plugin.pendingNotificationRequests()) {
        if (pending.id >= _firstReminderId &&
            pending.id < _firstReminderId + maxTestReminders) {
          existingById[pending.id] = pending;
        }
      }
    } on Object {
      // Fall back to rescheduling every slot below.
    }

    // Skip platform calls completely when the OS already holds this exact set.
    if (_lastRemindersSignature == signature &&
        existingById.length == planned.length) {
      return;
    }

    // Cancel only trailing slots that are no longer needed; active slots are
    // replaced in place by id.
    for (final id in existingById.keys) {
      if (id >= _firstReminderId + planned.length) {
        try {
          await _plugin.cancel(id: id);
        } on Object {
          // Best effort cleanup of stale reminders.
        }
      }
    }

    var allSucceeded = true;
    final nextSlots = <int, String>{};
    for (final (index, reminder) in planned.indexed) {
      final id = _firstReminderId + index;
      final key = slotKeys[index]!;
      final payload = NotificationTarget(
        SchoolNotificationCategory.events,
        profileId: reminder.profileId,
      ).payload;
      final existing = existingById[id];
      if (_lastReminderSlots[index] == key &&
          existing != null &&
          existing.title == reminder.title &&
          existing.body == reminder.body &&
          existing.payload == payload) {
        nextSlots[index] = key;
        continue;
      }
      try {
        await _zonedSchedule(
          id: id,
          at: reminder.at,
          title: reminder.title,
          body: reminder.body,
          payload: payload,
          channelId: 'siberiagb_test_reminders',
          channelName: channelName,
          threadId: reminder.profileId == null
              ? 'siberiagb_test_reminders'
              : 'siberiagb_test_reminders_${reminder.profileId}',
        );
        nextSlots[index] = key;
      } on Object {
        allSucceeded = false;
        // One reminder that cannot be scheduled leaves the others.
      }
    }
    _lastReminderSlots
      ..clear()
      ..addAll(nextSlots);
    _lastRemindersSignature = allSucceeded ? signature : null;
  }

  @override
  Future<List<String>> scheduledReminders() async {
    if (!_ready || !_canSchedule) return const [];
    return [
      for (final pending in await _plugin.pendingNotificationRequests())
        if (pending.id >= _firstReminderId &&
            pending.id < _firstReminderId + maxTestReminders)
          '${pending.title ?? ''}: ${pending.body ?? ''}',
    ];
  }

  @override
  Future<NotificationTarget?> launchTarget() async {
    if (!_ready) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      return NotificationTarget.parse(details?.notificationResponse?.payload);
    } on Object {
      return null;
    }
  }

  @override
  void onTap(void Function(NotificationTarget) callback) {
    _tapCallback = callback;
  }
}

class SchoolNotificationService {
  SchoolNotificationService(
    this._presenter, {
    Future<SharedPreferences>? preferences,
    DateTime Function()? clock,
  }) : _clock = clock ?? _now,
       _preferences = preferences ?? SharedPreferences.getInstance();

  static const _settingsPrefix = 'school_notifications_v1_';
  static const _seenPrefix = 'school_notifications_seen_v1_';
  static const _parentChannelId = 'siberiagb_parent';

  /// Notification ids from here on are the debug menu's samples.
  static const _firstSampleId = 900;

  /// Deferred parent quiet-hours alerts: ten slots per profile.
  static const _firstQuietId = 3000;

  /// Deferred or immediate parent evening digest: one id per profile.
  static const _firstDigestId = 5000;

  static int _quietId(int slot, SchoolNotificationCategory category) =>
      _firstQuietId + slot * 10 + category.index;

  static int _digestId(int slot) => _firstDigestId + slot;

  static String _digestKey(String profileId) => 'parent_digest_v1_$profileId';
  static String _digestScheduledKey(String profileId) =>
      'parent_digest_v1_${profileId}_scheduled';
  static String _quietKey(
    String profileId,
    SchoolNotificationCategory category,
  ) => 'parent_quiet_v1_${profileId}_${category.name}';

  /// Removes all persisted notification state (seen markers, pending digest
  /// and quiet-hours counters) belonging to [profileId].
  static Future<void> clearProfileStorage(
    SharedPreferences prefs,
    String profileId,
  ) async {
    await prefs.remove('$_seenPrefix$profileId');
    await _clearParentStorage(prefs, profileId);
  }

  static Future<void> _clearParentStorage(
    SharedPreferences prefs,
    String profileId, {
    bool digest = true,
    bool quiet = true,
  }) async {
    if (digest) {
      await prefs.remove(_digestKey(profileId));
      await prefs.remove(_digestScheduledKey(profileId));
    }
    if (quiet) {
      for (final category in SchoolNotificationCategory.values) {
        await _clearQuietStorage(prefs, profileId, category);
      }
    }
  }

  final DateTime Function() _clock;
  final SchoolNotificationPresenter _presenter;
  final Future<SharedPreferences> _preferences;
  Future<void> _reminderUpdates = Future.value();

  Future<void> initialize() => _presenter.initialize();
  Future<bool> requestPermission() => _presenter.requestPermission();
  Future<NotificationTarget?> launchTarget() => _presenter.launchTarget();
  void onTap(void Function(NotificationTarget) callback) =>
      _presenter.onTap(callback);

  /// Inspects current OS notification permission without showing a prompt.
  /// Returns null when the presenter cannot inspect it.
  Future<bool?> checkPermission() async {
    if (_presenter case final NotificationPermissionInspector inspector) {
      return inspector.areNotificationsAllowed();
    }
    return null;
  }

  /// A sample of [category]'s notification, in that category's channel, for
  /// the debug menu; it replaces the category's previous sample.
  Future<void> showSample(SchoolNotificationCategory category) async {
    final title = (await _translations()).text('notification_${category.name}');
    await _presenter.show(
      category: category,
      title: title,
      body: 'A test notification from the debug menu.',
      id: _firstSampleId + category.index,
      target: NotificationTarget(category),
      channelName: title,
    );
  }

  /// The test reminders the phone holds now.
  Future<List<String>> scheduledReminders() => _presenter.scheduledReminders();

  Future<SchoolNotificationSettings> loadSettings({bool reload = true}) async {
    final preferences = await _preferences;
    if (reload) await preferences.reload();
    return _readSettings(preferences);
  }

  SchoolNotificationSettings _readSettings(SharedPreferences preferences) {
    const defaults = TestReminderSettings();
    int? minutes(String key) {
      final value = preferences.getInt('$_settingsPrefix$key');
      return value != null && value >= 0 && value < 24 * 60 ? value : null;
    }

    return SchoolNotificationSettings(
      enabled: preferences.getBool('${_settingsPrefix}enabled') ?? true,
      categories: {
        for (final category in SchoolNotificationCategory.values)
          category:
              preferences.getBool('$_settingsPrefix${category.name}') ?? true,
      },
      reminders: TestReminderSettings(
        evening:
            preferences.getBool('${_settingsPrefix}reminder_evening') ??
            defaults.evening,
        morning:
            preferences.getBool('${_settingsPrefix}reminder_morning') ??
            defaults.morning,
        eveningMinutes:
            minutes('reminder_evening_minutes') ?? defaults.eveningMinutes,
        morningMinutes:
            minutes('reminder_morning_minutes') ?? defaults.morningMinutes,
        homework:
            preferences.getBool('${_settingsPrefix}reminder_homework') ??
            defaults.homework,
      ),
      attendanceKinds: _chosen(
        preferences.getStringList('${_settingsPrefix}attendance_kinds'),
        AttendanceKind.values,
      ),
      timetableChanges: _chosen(
        preferences.getStringList('${_settingsPrefix}timetable_changes'),
        TimetableChange.values,
      ),
    );
  }

  /// Parent defaults apply only to choices the user has not saved explicitly.
  Future<SchoolNotificationSettings> settingsForProfile(
    SchoolProfile? profile, {
    bool reload = true,
  }) async {
    final prefs = await _preferences;
    if (reload) await prefs.reload();
    return _settingsForProfileFrom(prefs, profile);
  }

  SchoolNotificationSettings _settingsForProfileFrom(
    SharedPreferences prefs,
    SchoolProfile? profile,
  ) {
    final settings = _readSettings(prefs);
    if (profile?.role != ProfileRole.parent) return settings;
    return SchoolNotificationSettings(
      enabled: settings.enabled,
      categories: {
        for (final category in SchoolNotificationCategory.values)
          category:
              prefs.getBool('$_settingsPrefix${category.name}') ??
              (category != SchoolNotificationCategory.events &&
                  category != SchoolNotificationCategory.homework),
      },
      attendanceKinds: prefs.containsKey('${_settingsPrefix}attendance_kinds')
          ? settings.attendanceKinds
          : {AttendanceKind.absent, AttendanceKind.late},
      timetableChanges: prefs.containsKey('${_settingsPrefix}timetable_changes')
          ? settings.timetableChanges
          : {TimetableChange.cancelled},
      reminders: settings.reminders.copyWith(
        evening: prefs.getBool('${_settingsPrefix}reminder_evening') ?? false,
        morning: prefs.getBool('${_settingsPrefix}reminder_morning') ?? false,
        homework: prefs.getBool('${_settingsPrefix}reminder_homework') ?? false,
      ),
    );
  }

  Future<void> cancelParentSchedules(
    SchoolProfile? profile, {
    bool clearState = true,
  }) async {
    if (profile == null) return;
    if (_presenter case final DeferredSchoolNotificationPresenter deferred) {
      await deferred.cancelDeferred(_digestId(profile.slot));
      for (final category in SchoolNotificationCategory.values) {
        await deferred.cancelDeferred(_quietId(profile.slot, category));
      }
    }
    if (clearState) {
      await _clearParentStorage(await _preferences, profile.id);
    }
  }

  /// Cancels both delivered category alerts and deferred parent notifications
  /// for [profile] (e.g. when the profile is removed or signed out).
  Future<void> cancelProfileNotifications(SchoolProfile? profile) async {
    if (profile == null) return;
    await cancelParentSchedules(profile, clearState: true);
    if (_presenter case final DeferredSchoolNotificationPresenter deferred) {
      for (final category in SchoolNotificationCategory.values) {
        await deferred.cancelDeferred(
          notificationId(category, slot: profile.slot),
        );
      }
    }
  }

  /// Applies [profile]'s changed quiet hours and evening summary to what is
  /// still waiting to go out: a queued summary or quiet-hours alert moves to
  /// the new time, or comes now when nothing holds it back any more. What
  /// already went out stays as it is: it is neither sent again nor taken off
  /// the notification shade.
  Future<void> rescheduleParentSchedules(SchoolProfile? profile) async {
    if (profile == null) return;
    final prefs = await _preferences;
    final settings = _settingsForProfileFrom(prefs, profile);
    if (profile.role != ProfileRole.parent ||
        !profile.notify ||
        !settings.enabled) {
      await cancelParentSchedules(profile, clearState: true);
      return;
    }
    final config = profile.parentPreferences;
    final deferred = _presenter is DeferredSchoolNotificationPresenter
        ? _presenter as DeferredSchoolNotificationPresenter
        : null;
    final translations = _translationsFrom(prefs);
    final now = _clock();

    // 1. The evening summary still waiting for its time.
    final saved = _readDigestCache(prefs, profile.id);
    final waitingAt = saved?.at;
    final savedDay = saved == null ? null : _parseDay(saved.day);
    if (saved != null &&
        saved.counts.isNotEmpty &&
        waitingAt != null &&
        waitingAt.isAfter(now) &&
        savedDay != null) {
      await deferred?.cancelDeferred(_digestId(profile.slot));
      await _scheduleDigestCounts(
        profile: profile,
        counts: saved.counts,
        translations: translations,
        prefs: prefs,
        now: now,
        // Turned off, it comes now, or when the quiet hours end; otherwise
        // at the new time on the day it was meant for.
        due: config.digest
            ? DateTime(
                savedDay.year,
                savedDay.month,
                savedDay.day,
                config.digestAt ~/ 60,
                config.digestAt % 60,
              )
            : now,
      );
    }
    if (!config.digest) {
      await _clearParentStorage(prefs, profile.id, digest: true, quiet: false);
    }

    // 2. Alerts held back by the quiet hours that have not gone out yet.
    for (final category in SchoolNotificationCategory.values) {
      final pendingKey = _quietKey(profile.id, category);
      final total = prefs.getInt(pendingKey) ?? 0;
      if (total <= 0) continue;
      final release = _parseReleaseKey(
        prefs.getString('${pendingKey}_release'),
      );
      if (deferred == null || release == null || !release.isAfter(now)) {
        // Already out, or never queued: only the counter is left.
        await _clearQuietStorage(prefs, profile.id, category);
        continue;
      }
      final title = translations.text('notification_${category.name}');
      final notificationTitle = '${profile.notificationName} · $title';
      final savedBody = prefs.getString('${pendingKey}_body');
      final body = total == 1 && savedBody != null && savedBody.isNotEmpty
          ? savedBody
          : translations.plural(total, 'newEntries');
      final target = NotificationTarget(category, profileId: profile.id);
      final next = config.nextAllowed(now);
      if (next.isAfter(now)) {
        await prefs.setString('${pendingKey}_release', _releaseKeyOf(next));
        await deferred.defer(
          id: _quietId(profile.slot, category),
          title: notificationTitle,
          body: body,
          at: next,
          target: target,
          channelName: title,
        );
      } else {
        // The quiet hours are off or over now: what they held comes now.
        await deferred.cancelDeferred(_quietId(profile.slot, category));
        await _clearQuietStorage(prefs, profile.id, category);
        await _presenter.show(
          category: category,
          title: notificationTitle,
          body: body,
          id: notificationId(category, slot: profile.slot),
          target: target,
          channelName: title,
        );
      }
    }
  }

  static String _dayOf(DateTime value) =>
      '${value.year}-${value.month}-${value.day}';

  /// The date of a [_dayOf] key.
  static DateTime? _parseDay(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final numbers = parts.map(int.tryParse).toList();
    if (numbers.contains(null)) return null;
    return DateTime(numbers[0]!, numbers[1]!, numbers[2]!);
  }

  static String _releaseKeyOf(DateTime release) =>
      '${release.year}-${release.month}-${release.day}-'
      '${release.hour}:${release.minute}';

  /// The time of a [_releaseKeyOf] key; null for the date-only keys saved
  /// before the release time was kept.
  static DateTime? _parseReleaseKey(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^(\d+)-(\d+)-(\d+)-(\d+):(\d+)$').firstMatch(value);
    if (match == null) return null;
    int part(int index) => int.parse(match.group(index)!);
    return DateTime(part(1), part(2), part(3), part(4), part(5));
  }

  /// Whether [previous] names the same release as [release]: the same key, or
  /// a date-only key of that day saved before the time was kept.
  static bool _sameRelease(String? previous, DateTime release) =>
      previous == _releaseKeyOf(release) || previous == _dayOf(release);

  static Future<void> _clearQuietStorage(
    SharedPreferences prefs,
    String profileId,
    SchoolNotificationCategory category,
  ) async {
    final key = _quietKey(profileId, category);
    await prefs.remove(key);
    await prefs.remove('${key}_release');
    await prefs.remove('${key}_body');
  }

  ({String day, Map<String, int> counts, DateTime? at})? _readDigestCache(
    SharedPreferences prefs,
    String profileId,
  ) {
    try {
      final saved = jsonDecode(
        prefs.getString(_digestKey(profileId)) ?? '{}',
      ) as Map<String, dynamic>;
      final day = saved['day'];
      final rawCounts = saved['counts'];
      if (day is! String || rawCounts is! Map) return null;
      final counts = <String, int>{};
      for (final entry in rawCounts.entries) {
        if (entry.key is String && entry.value is int && entry.value > 0) {
          counts[entry.key as String] = entry.value as int;
        }
      }
      final at = saved['at'];
      return (
        day: day,
        counts: counts,
        at: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _parentDigest(
    SchoolProfile profile,
    Map<SchoolNotificationCategory, int> changes,
    AppLocalizations translations,
    bool enabled,
    SharedPreferences prefs,
  ) async {
    if (profile.role != ProfileRole.parent ||
        !profile.parentPreferences.digest ||
        !enabled) {
      return;
    }
    final now = _clock();
    final config = profile.parentPreferences;
    final key = _digestKey(profile.id);
    final sentKey = _digestScheduledKey(profile.id);
    // The summary replaces the notifications, so what comes in after today's
    // went out waits for tomorrow's instead of getting lost.
    var due = DateTime(
      now.year,
      now.month,
      now.day,
      config.digestAt ~/ 60,
      config.digestAt % 60,
    );
    if (!now.isBefore(due) && prefs.getString(sentKey) == _dayOf(due)) {
      due = DateTime(due.year, due.month, due.day + 1, due.hour, due.minute);
    }
    final day = _dayOf(due);
    final saved = _readDigestCache(prefs, profile.id);
    // A summary that already went out, say before its time was moved later,
    // is not counted again in the next one.
    final savedAt = saved?.at;
    final sent = savedAt != null && !savedAt.isAfter(now);
    final counts = <String, int>{
      if (saved != null && saved.day == day && !sent) ...saved.counts,
    };
    for (final entry in changes.entries) {
      counts[entry.key.name] = (counts[entry.key.name] ?? 0) + entry.value;
    }
    await prefs.setString(key, jsonEncode({'day': day, 'counts': counts}));
    if (counts.isEmpty) return;
    await _scheduleDigestCounts(
      profile: profile,
      counts: counts,
      translations: translations,
      prefs: prefs,
      now: now,
      due: due,
    );
  }

  Future<void> _scheduleDigestCounts({
    required SchoolProfile profile,
    required Map<String, int> counts,
    required AppLocalizations translations,
    required SharedPreferences prefs,
    required DateTime now,
    DateTime? due,
  }) async {
    final config = profile.parentPreferences;
    final targetDue =
        due ??
        DateTime(
          now.year,
          now.month,
          now.day,
          config.digestAt ~/ 60,
          config.digestAt % 60,
        );
    final day = _dayOf(targetDue);
    // Late for its time, it comes now, or when the quiet hours end.
    final delivery = config.nextAllowed(
      now.isBefore(targetDue) ? targetDue : now,
    );
    final body = counts.entries
        .where((entry) => entry.value > 0)
        .map(
          (entry) =>
              '${translations.text('notification_${entry.key}')}: ${entry.value}',
        )
        .join(' · ');
    final digestLabel = translations.text('parentDigest');
    final title = '${profile.notificationName} · $digestLabel';
    final target = NotificationTarget(
      SchoolNotificationCategory.grades,
      profileId: profile.id,
    );
    if (now.isBefore(delivery)) {
      if (_presenter case final DeferredSchoolNotificationPresenter deferred) {
        await deferred.defer(
          id: _digestId(profile.slot),
          title: title,
          body: body,
          at: delivery,
          target: target,
          channelName: digestLabel,
        );
      } else {
        return;
      }
    } else {
      await _presenter.show(
        category: SchoolNotificationCategory.grades,
        id: _digestId(profile.slot),
        title: title,
        body: body,
        target: target,
        channelId: _parentChannelId,
        channelName: digestLabel,
      );
    }
    // When it goes out tells a waiting summary from one already delivered.
    await prefs.setString(
      _digestKey(profile.id),
      jsonEncode({
        'day': day,
        'counts': counts,
        'at': (now.isBefore(delivery) ? delivery : now).millisecondsSinceEpoch,
      }),
    );
    await prefs.setString(_digestScheduledKey(profile.id), day);
  }

  /// The saved choice, or all of [values] when nothing was saved yet.
  static Set<T> _chosen<T extends Enum>(List<String>? names, List<T> values) =>
      names == null
      ? values.toSet()
      : {
          for (final value in values)
            if (names.contains(value.name)) value,
        };

  Future<void> saveSettings(SchoolNotificationSettings settings) async {
    final preferences = await _preferences;
    await preferences.setBool('${_settingsPrefix}enabled', settings.enabled);
    for (final category in SchoolNotificationCategory.values) {
      await preferences.setBool(
        '$_settingsPrefix${category.name}',
        settings.categories[category] ?? true,
      );
    }
    final reminders = settings.reminders;
    await preferences.setBool(
      '${_settingsPrefix}reminder_evening',
      reminders.evening,
    );
    await preferences.setBool(
      '${_settingsPrefix}reminder_morning',
      reminders.morning,
    );
    await preferences.setInt(
      '${_settingsPrefix}reminder_evening_minutes',
      reminders.eveningMinutes,
    );
    await preferences.setInt(
      '${_settingsPrefix}reminder_morning_minutes',
      reminders.morningMinutes,
    );
    await preferences.setBool(
      '${_settingsPrefix}reminder_homework',
      reminders.homework,
    );
    await preferences.setStringList('${_settingsPrefix}attendance_kinds', [
      for (final kind in settings.attendanceKinds) kind.name,
    ]);
    await preferences.setStringList('${_settingsPrefix}timetable_changes', [
      for (final change in settings.timetableChanges) change.name,
    ]);
  }

  /// Schedules the reminders for the tests in [snapshot] with the saved
  /// settings, replacing the ones scheduled before. Signed out, or with
  /// reminders off, none are left. The app goes through
  /// [updateAllReminders], for every profile at once.
  @visibleForTesting
  Future<void> updateReminders(AppSnapshot snapshot, {DateTime? now}) =>
      updateAllReminders([ReminderSource(snapshot)], now: now);

  /// Schedules the reminders for the tests of every profile in [sources]
  /// as one list, the soonest first, replacing the ones scheduled before.
  /// Updates run one after another, so an older list can never land last.
  Future<void> updateAllReminders(
    List<ReminderSource> sources, {
    DateTime? now,
  }) {
    final next = _reminderUpdates.then((_) => _updateReminders(sources, now));
    _reminderUpdates = next.catchError((Object _) {});
    return next;
  }

  Future<void> _updateReminders(
    List<ReminderSource> sources,
    DateTime? now,
  ) async {
    final preferences = await _preferences;
    final translations = _translationsFrom(preferences);
    final reminders = <TestReminder>[];
    final effectiveNow = now ?? _clock();
    for (final source in sources) {
      final settings = _settingsForProfileFrom(preferences, source.profile);
      final snapshot = source.snapshot;
      final signedIn =
          snapshot.profile.connected &&
          snapshot.lastSync.millisecondsSinceEpoch != 0;
      if (!signedIn || !settings.remindersOn) continue;
      final profile = source.profile;
      // Homework the student marked as done is not reminded of.
      final done = HomeworkDoneStore.read(
        preferences,
        key: profile == null
            ? HomeworkDoneStore.key
            : HomeworkDoneStore.keyFor(profile.id),
      );
      final name = profile?.role == ProfileRole.parent
          ? profile!.notificationName
          : source.name;
      for (final reminder in buildTestReminders(
        snapshot.events.where(
          (event) =>
              event.kind != EventKind.homework || !done.containsKey(event.id),
        ),
        settings.reminders,
        effectiveNow,
        translations,
      )) {
        reminders.add(
          TestReminder(
            at: reminder.at,
            title: name == null ? reminder.title : '$name · ${reminder.title}',
            body: reminder.body,
            profileId: profile?.id,
          ),
        );
      }
    }
    reminders.sort((a, b) => a.at.compareTo(b.at));
    try {
      await _presenter.scheduleReminders(
        reminders.take(maxTestReminders).toList(growable: false),
        channelName: translations.text('reminders'),
      );
    } on Object {
      // Reminders are best effort, like every notification.
    }
  }

  Future<AppLocalizations> _translations() async =>
      _translationsFrom(await _preferences);

  AppLocalizations _translationsFrom(SharedPreferences preferences) {
    final language =
        preferences.getString('app_locale_v1') ??
        PlatformDispatcher.instance.locale.languageCode;
    return AppLocalizations(Locale(language));
  }

  /// Notifies of what is new in [snapshot] since the last one of its
  /// profile. [profile] keeps the profile's notifications and what it has
  /// seen apart from the others'; [name] goes in front of the titles when
  /// the phone has more than one profile. True when something new came that
  /// the settings want to hear of.
  ///
  /// A [quiet] profile, with notifications off, only marks what it saw.
  Future<bool> processSnapshot(
    AppSnapshot snapshot, {
    SchoolProfile? profile,
    String? name,
    bool quiet = false,
  }) async {
    if (!snapshot.profile.connected ||
        snapshot.lastSync.millisecondsSinceEpoch == 0) {
      return false;
    }
    final preferences = await _preferences;
    await preferences.reload();
    final settings = _settingsForProfileFrom(preferences, profile);
    // Before profiles, what was seen was kept by the student's id; it moves
    // to the profile's own key.
    final studentKey = '$_seenPrefix${snapshot.profile.id}';
    final seenKey = profile == null ? studentKey : '$_seenPrefix${profile.id}';
    final translations = _translationsFrom(preferences);
    final current = _candidates(snapshot, translations);
    final previous = _readSeen(
      preferences.getString(seenKey) ?? preferences.getString(studentKey),
    );
    final firstSnapshot = previous == null;
    final updated = <String, List<String>>{};
    final newItems = <SchoolNotificationCategory, List<_Candidate>>{};
    var seenChanged = firstSnapshot;

    for (final category in SchoolNotificationCategory.values) {
      final existing = previous?[category.name] ?? const <String>[];
      final oldKeys = existing.toSet();
      final items = current[category] ?? const <_Candidate>[];
      newItems[category] = firstSnapshot
          ? const <_Candidate>[]
          : items.where((item) => !oldKeys.contains(item.key)).toList();
      final merged = {
        ...items.map((item) => item.key),
        ...existing,
      }.take(1000).toList();
      updated[category.name] = merged;
      if (!seenChanged && !listEquals(merged, existing)) {
        seenChanged = true;
      }
    }

    // Muted items are still marked as seen, so enabling a category, or a
    // kind inside it, never replays its entire history. Skip disk writes when
    // nothing changed and no legacy key needs migration.
    final migrateLegacy =
        seenKey != studentKey && preferences.containsKey(studentKey);
    if (seenChanged || migrateLegacy || !preferences.containsKey(seenKey)) {
      await preferences.setString(seenKey, jsonEncode(updated));
    }
    if (migrateLegacy) await preferences.remove(studentKey);
    if (quiet || !settings.enabled) {
      await cancelParentSchedules(profile, clearState: true);
      return false;
    }
    final dailyChanges = <SchoolNotificationCategory, int>{};
    var found = false;
    final now = _clock();
    for (final category in SchoolNotificationCategory.values) {
      final items = [
        for (final item in newItems[category]!)
          if (item.wanted?.call(settings) ?? true) item,
      ];
      if (!settings.allows(category) || items.isEmpty) continue;
      found = true;
      dailyChanges[category] = items.length;
      // With the evening summary on, a parent hears of it only there.
      if (profile?.role == ProfileRole.parent &&
          profile!.parentPreferences.digest) {
        continue;
      }
      final title = translations.text('notification_${category.name}');
      final body = items.length == 1
          ? items.single.body
          : translations.plural(items.length, 'newEntries');
      try {
        final ownerName = profile?.role == ProfileRole.parent
            ? profile!.notificationName
            : name;
        final notificationTitle = ownerName == null
            ? title
            : '$ownerName · $title';
        if (profile?.role == ProfileRole.parent &&
            profile!.parentPreferences.isQuiet(now)) {
          if (_presenter
              case final DeferredSchoolNotificationPresenter deferred) {
            final release = profile.parentPreferences.nextAllowed(now);
            final pendingKey = _quietKey(profile.id, category);
            final releaseKey = _releaseKeyOf(release);
            final previousRelease = preferences.getString(
              '${pendingKey}_release',
            );
            final total =
                (_sameRelease(previousRelease, release)
                    ? preferences.getInt(pendingKey) ?? 0
                    : 0) +
                items.length;
            await preferences.setInt(pendingKey, total);
            await preferences.setString('${pendingKey}_release', releaseKey);
            if (total == 1) {
              await preferences.setString('${pendingKey}_body', body);
            } else {
              await preferences.remove('${pendingKey}_body');
            }
            await deferred.defer(
              id: _quietId(profile.slot, category),
              title: notificationTitle,
              body: total == 1
                  ? body
                  : translations.plural(total, 'newEntries'),
              at: release,
              target: NotificationTarget(category, profileId: profile.id),
              channelName: title,
            );
          }
          continue;
        }
        await _presenter.show(
          category: category,
          title: notificationTitle,
          body: body,
          id: notificationId(category, slot: profile?.slot ?? 0),
          target: NotificationTarget(category, profileId: profile?.id),
          channelName: title,
        );
      } on Object {
        // Notification delivery is best effort; synchronization still succeeds.
      }
    }
    if (profile != null) {
      try {
        await _parentDigest(
          profile,
          dailyChanges,
          translations,
          settings.enabled,
          preferences,
        );
      } on Object {
        /* Scheduling does not fail a successful sync. */
      }
    }
    return found;
  }

  Map<String, List<String>>? _readSeen(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in data.entries)
          entry.key: (entry.value as List).whereType<String>().toList(),
      };
    } on Object {
      return null;
    }
  }

  Map<SchoolNotificationCategory, List<_Candidate>> _candidates(
    AppSnapshot snapshot,
    AppLocalizations translations,
  ) => {
    SchoolNotificationCategory.grades: [
      for (final grade in snapshot.grades)
        _Candidate(
          '${grade.id}|${grade.value}',
          '${grade.subject}: ${grade.value}',
        ),
    ],
    SchoolNotificationCategory.messages: [
      for (final message in snapshot.messages)
        _Candidate(message.id, '${message.sender}: ${message.subject}'),
    ],
    SchoolNotificationCategory.announcements: [
      for (final announcement in snapshot.announcements)
        _Candidate(announcement.id, announcement.title),
    ],
    SchoolNotificationCategory.notices: [
      for (final notice in snapshot.notices)
        _Candidate(notice.id, '${notice.teacher}: ${notice.category}'),
    ],
    SchoolNotificationCategory.attendance: [
      for (final record in snapshot.attendance)
        _Candidate(
          '${record.id}|${record.kind.name}',
          record.subject.isEmpty
              ? record.type
              : '${record.subject}: ${record.type}',
          wanted: (settings) => settings.attendanceKinds.contains(record.kind),
        ),
    ],
    SchoolNotificationCategory.events: [
      for (final event in snapshot.events)
        if (event.kind != EventKind.homework) _Candidate(event.id, event.title),
    ],
    SchoolNotificationCategory.homework: [
      for (final event in snapshot.events)
        if (event.kind == EventKind.homework) _Candidate(event.id, event.title),
    ],
    SchoolNotificationCategory.timetable: [
      for (final lesson in snapshot.lessons)
        if (TimetableChange.of(lesson) case final change?)
          _Candidate(
            '${lesson.id}|${lesson.subject}|${lesson.teacher}|${lesson.room}|${lesson.cancelled}|${lesson.movedTo}',
            // "Matematyka, 21.10: Odwołana lekcja"
            '${lesson.subject}, ${_dayMonth(lesson.start)}: '
                '${translations.text(change.label)}',
            wanted: (settings) => settings.timetableChanges.contains(change),
          ),
    ],
  };

  static String _dayMonth(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.'
      '${value.month.toString().padLeft(2, '0')}';
}

class _Candidate {
  const _Candidate(this.key, this.body, {this.wanted});
  final String key;
  final String body;

  /// Whether the settings want a notification for it; null means always.
  final bool Function(SchoolNotificationSettings settings)? wanted;
}
