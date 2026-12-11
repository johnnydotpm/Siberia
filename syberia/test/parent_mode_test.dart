import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/domain/parent.dart';
import 'package:syberia/src/domain/profiles.dart';
import 'package:syberia/src/school_notifications.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/test_reminders.dart';

import 'support/profile_fakes.dart';

AppSnapshot _attendance(AppSnapshot data, {bool excused = false}) =>
    AppSnapshot(
      profile: data.profile,
      lessons: data.lessons,
      grades: data.grades,
      events: data.events,
      messages: data.messages,
      announcements: data.announcements,
      notices: data.notices,
      lastSync: clock.now(),
      attendance: [
        for (var i = 0; i < 2; i++)
          AttendanceRecord(
            id: 'nb-$i',
            date: clock.now().subtract(const Duration(days: 1)),
            lessonNumber: i + 1,
            subject: 'Matematyka',
            type: excused ? 'U' : 'NB',
            symbol: excused ? 'u' : 'nb',
            kind: excused
                ? AttendanceKind.absentExcused
                : AttendanceKind.absent,
          ),
      ],
    );

Future<(AppController, AppRepository, FakeLibrusWorld)> _parent() async {
  final world = FakeLibrusWorld()..syncedAt = () => clock.now();
  world.changes['child-parent'] = _attendance;
  final repo = world.repository();
  final found = await repo.signIn(username: parentEmail, password: 'x');
  final profiles = await repo.addProfiles([
    found.students.firstWhere((student) => student.parent),
  ]);
  await repo.syncProfile(profiles.first.id);
  final controller = AppController(repo, updatesEnabled: false);
  await controller.bootstrap();
  return (controller, repo, world);
}

class _Deferred {
  _Deferred(this.title, this.body, this.at, this.target);
  final String title, body;
  final DateTime at;
  final NotificationTarget target;
}

class _Presenter
    implements
        SchoolNotificationPresenter,
        DeferredSchoolNotificationPresenter {
  final shown = <String>[];
  final shownChannels = <(String?, String?)>[];
  final pending = <int, _Deferred>{};
  final shownBodies = <String>[];
  final cancelled = <int>{};
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<NotificationTarget?> launchTarget() async => null;
  @override
  void onTap(void Function(NotificationTarget) callback) {}
  @override
  Future<List<String>> scheduledReminders() async => [];
  @override
  Future<void> scheduleReminders(
    List<TestReminder> reminders, {
    required String channelName,
  }) async {}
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
    shown.add(title);
    shownBodies.add(body);
    shownChannels.add((channelId, channelName));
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
    pending[id] = _Deferred(title, body, at, target);
  }

  @override
  Future<void> cancelDeferred(int id) async {
    cancelled.add(id);
    pending.remove(id);
  }
}

AppSnapshot _grades(int count) => AppSnapshot(
  profile: testStudent('child'),
  lessons: const [],
  grades: [
    for (var i = 0; i < count; i++)
      Grade(
        id: 'g$i',
        subject: 'Math',
        value: '5',
        description: '',
        date: DateTime(2026, 10, 30),
        weight: 1,
        semester: 1,
      ),
  ],
  events: const [],
  messages: const [],
  attendance: const [],
  announcements: const [],
  notices: const [],
  lastSync: DateTime(2026, 10, 30),
);
const _profile = SchoolProfile(
  id: 'parent-profile',
  account: 'family',
  synergiaLogin: 'parent-login',
  name: 'Anna',
  label: 'Music school',
  parent: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(
      {},
    );
    SharedPreferences.setMockInitialValues({
      'app_design_v1': 'classic',
      'app_locale_v1': 'en',
      'auto_sync_on_open_v1': false,
      'onboarding_done_v1': true,
    });
  });
  test('role overrides round-trip without changing mailbox identity', () {
    expect(_profile.role, ProfileRole.parent);
    final changed = _profile.copyWith(
      roleOverride: () => ProfileRole.student,
      tabs: [0, 6, 2, 5],
    );
    final restored = SchoolProfile.fromJson(changed.toJson())!;
    expect(restored, changed);
    expect(restored.parent, isTrue);
    expect(restored.synergiaLogin, 'parent-login');
    expect(restored.role, ProfileRole.student);
    expect(
      restored.copyWith(roleOverride: () => null).role,
      ProfileRole.parent,
    );
    final invalid = SchoolProfile.fromJson({
      ..._profile.toJson(),
      'roleOverride': 'unknown',
      'tabs': [0, 0, 20, 5],
    })!;
    expect(invalid.bottomTabs, [0, 6, 2, 5]);
    expect(
      defaultStudentChoice([
        linkedStudent('own'),
        linkedStudent('parent', parent: true),
      ], role: ProfileRole.parent),
      {'parent'},
    );
  });
  test(
    'overnight quiet hours respect calendar rollover and inclusive boundaries',
    () {
      const settings = ParentPreferences();
      expect(settings.isQuiet(DateTime(2026, 10, 31, 21)), isTrue);
      expect(settings.isQuiet(DateTime(2026, 11, 1, 7)), isFalse);
      expect(
        settings.nextAllowed(DateTime(2026, 10, 31, 23)),
        DateTime(2026, 11, 1, 7),
      );
      expect(
        settings.nextAllowed(DateTime(2026, 11, 1, 2)),
        DateTime(2026, 11, 1, 7),
      );
      expect(
        ParentPreferences.fromJson({'quietStart': -1, 'quietEnd': 3000})
            .quietStart,
        1260,
      );
    },
  );
  test(
    'parent defaults preserve explicitly chosen notification settings',
    () async {
      final service = SchoolNotificationService(_Presenter());
      final settings = await service.settingsForProfile(_profile);
      expect(settings.attendanceKinds, {
        AttendanceKind.absent,
        AttendanceKind.late,
      });
      expect(settings.timetableChanges, {TimetableChange.cancelled});
      expect(settings.reminders.any, isFalse);
      expect(settings.allows(SchoolNotificationCategory.homework), isFalse);
      await service.saveSettings(
        settings.copyWith(
          reminders: const TestReminderSettings(evening: true),
          category: SchoolNotificationCategory.homework,
          categoryEnabled: true,
        ),
      );
      final saved = await service.settingsForProfile(_profile);
      expect(saved.reminders.evening, isTrue);
      expect(saved.allows(SchoolNotificationCategory.homework), isTrue);
    },
  );
  test(
    'quiet alerts are scheduled and profile mute cancels pending notifications',
    () async {
      final presenter = _Presenter();
      final service = SchoolNotificationService(
        presenter,
        clock: () => DateTime(2026, 10, 30, 22),
      );
      await service.processSnapshot(_grades(0), profile: _profile);
      await service.processSnapshot(_grades(1), profile: _profile);
      expect(presenter.shown, isEmpty);
      final next =
          presenter.pending[3000 + SchoolNotificationCategory.grades.index]!;
      expect(next.at, DateTime(2026, 10, 31, 7));
      expect(next.title, contains('Anna'));
      expect(next.target.profileId, _profile.id);
      await service.processSnapshot(_grades(2), profile: _profile);
      expect(
        presenter.pending[3000 + SchoolNotificationCategory.grades.index]!.body,
        contains('2'),
      );
      await service.processSnapshot(_grades(2), profile: _profile, quiet: true);
      expect(presenter.pending, isEmpty);
    },
  );
  test('with the evening digest on, a parent hears of the day only there, and '
      'what comes after it waits for the next one', () async {
    final presenter = _Presenter();
    var now = DateTime(2026, 10, 30, 17);
    final service = SchoolNotificationService(presenter, clock: () => now);
    final profile = _profile.copyWith(
      parentPreferences: const ParentPreferences(digest: true),
    );
    await service.processSnapshot(_grades(0), profile: profile);
    await service.processSnapshot(_grades(1), profile: profile);
    await service.processSnapshot(_grades(3), profile: profile);
    expect(presenter.shown, isEmpty);
    expect(presenter.pending[5000]!.body, contains('3'));
    expect(presenter.pending[5000]!.at, DateTime(2026, 10, 30, 19));
    expect(presenter.pending[5000]!.title, contains('Anna'));
    now = DateTime(2026, 10, 30, 20);
    await service.processSnapshot(_grades(3), profile: profile);
    expect(presenter.shown, isEmpty);
    // Today's went at 19:00; a grade after it goes in tomorrow's.
    await service.processSnapshot(_grades(4), profile: profile);
    expect(presenter.shown, isEmpty);
    expect(presenter.pending[5000]!.at, DateTime(2026, 10, 31, 19));
    expect(presenter.pending[5000]!.body, contains('1'));
    expect(presenter.pending[5000]!.body, isNot(contains('4')));
  });
  test('immediate parent digest uses the parent channel and does not overwrite '
      'the grades channel', () async {
    final presenter = _Presenter();
    final service = SchoolNotificationService(
      presenter,
      clock: () => DateTime(2026, 10, 30, 19, 30),
    );
    final profile = _profile.copyWith(
      parentPreferences: const ParentPreferences(digest: true, quiet: false),
    );
    await service.processSnapshot(_grades(0), profile: profile);
    await service.processSnapshot(_grades(1), profile: profile);
    expect(presenter.shown, hasLength(1));
    expect(presenter.shownChannels.single.$1, 'siberiagb_parent');
    expect(presenter.shownChannels.single.$2, isNotNull);
    expect(presenter.shownChannels.single.$2, isNot(contains('Anna')));
  });
  test('changing digest time or quiet hours reschedules queued parent alerts '
      'instead of losing them', () async {
    final presenter = _Presenter();
    final now = DateTime(2026, 10, 30, 17);
    final service = SchoolNotificationService(presenter, clock: () => now);
    final profile = _profile.copyWith(
      parentPreferences: const ParentPreferences(
        digest: true,
        digestAt: 19 * 60,
      ),
    );
    await service.processSnapshot(_grades(0), profile: profile);
    await service.processSnapshot(_grades(2), profile: profile);
    expect(presenter.pending[5000]!.at, DateTime(2026, 10, 30, 19));

    // Moving the digest to 20:30 reschedules the already-accumulated grades.
    await service.rescheduleParentSchedules(
      profile.copyWith(
        parentPreferences: const ParentPreferences(
          digest: true,
          digestAt: 20 * 60 + 30,
        ),
      ),
    );
    expect(presenter.pending[5000]!.at, DateTime(2026, 10, 30, 20, 30));
    expect(presenter.pending[5000]!.body, contains('2'));

    // Turning digest off cancels and clears it.
    await service.rescheduleParentSchedules(
      profile.copyWith(
        parentPreferences: const ParentPreferences(digest: false),
      ),
    );
    expect(presenter.pending[5000], isNull);
  });
  group('changed parent settings and what already went out', () {
    const digestAt19 = ParentPreferences(digest: true, digestAt: 19 * 60);
    bool quietId(int id) => id >= 3000 && id < 4000;

    test('a summary that went out is not sent again or taken off the '
        'shade', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 30, 17);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(parentPreferences: digestAt19);
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      expect(presenter.pending[5000]!.at, DateTime(2026, 10, 30, 19));

      // The phone shows it at 19:00; at 21:00 the parent changes quiet hours.
      presenter.cancelled.clear();
      now = DateTime(2026, 10, 30, 21);
      await service.rescheduleParentSchedules(
        profile.copyWith(
          parentPreferences: digestAt19.copyWith(
            quietStart: 22 * 60,
            quietEnd: 6 * 60,
          ),
        ),
      );
      expect(presenter.shown, isEmpty);
      expect(presenter.cancelled, isNot(contains(5000)));
    });

    test('yesterday\'s summary is not queued again', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 30, 17);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(parentPreferences: digestAt19);
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      presenter.pending.remove(5000); // Delivered at 19:00.

      now = DateTime(2026, 10, 31, 10);
      await service.rescheduleParentSchedules(
        profile.copyWith(
          parentPreferences: digestAt19.copyWith(digestAt: 20 * 60),
        ),
      );
      expect(presenter.pending[5000], isNull);
      expect(presenter.shown, isEmpty);
    });

    test('a summary moved later after it went out counts only what came '
        'since', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 30, 17);
      final service = SchoolNotificationService(presenter, clock: () => now);
      var profile = _profile.copyWith(parentPreferences: digestAt19);
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      presenter.pending.remove(5000); // Delivered at 19:00.

      now = DateTime(2026, 10, 30, 20);
      profile = profile.copyWith(
        parentPreferences: digestAt19.copyWith(digestAt: 22 * 60),
      );
      await service.rescheduleParentSchedules(profile);
      now = DateTime(2026, 10, 30, 20, 30);
      await service.processSnapshot(_grades(3), profile: profile);
      expect(presenter.pending[5000]!.at, DateTime(2026, 10, 31, 7));
      expect(presenter.pending[5000]!.body, 'New grades: 1');
    });

    test('turning the summary off sends the waiting one instead of losing '
        'it', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 30, 17);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(parentPreferences: digestAt19);
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);

      now = DateTime(2026, 10, 30, 18);
      await service.rescheduleParentSchedules(
        profile.copyWith(parentPreferences: const ParentPreferences()),
      );
      expect(presenter.pending[5000], isNull);
      expect(presenter.shown.single, contains('Evening summary'));
      expect(presenter.shownBodies.single, 'New grades: 2');
    });

    test('last night\'s quiet-hours alerts are not queued again', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 29, 23);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(
        parentPreferences: const ParentPreferences(
          quietStart: 22 * 60,
          quietEnd: 7 * 60,
        ),
      );
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      expect(presenter.pending.keys.where(quietId), isNotEmpty);
      presenter.pending.clear(); // Delivered at 07:00.
      presenter.cancelled.clear();

      now = DateTime(2026, 10, 30, 23);
      await service.rescheduleParentSchedules(
        profile.copyWith(
          parentPreferences: const ParentPreferences(
            quietStart: 22 * 60,
            quietEnd: 6 * 60 + 30,
          ),
        ),
      );
      expect(presenter.pending, isEmpty);
      expect(presenter.shown, isEmpty);
      expect(presenter.cancelled.where(quietId), isEmpty);
    });

    test('quiet-hours alerts waiting come now once the quiet hours are '
        'off', () async {
      final presenter = _Presenter();
      var now = DateTime(2026, 10, 29, 23);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(
        parentPreferences: const ParentPreferences(
          quietStart: 22 * 60,
          quietEnd: 7 * 60,
        ),
      );
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      expect(presenter.pending.keys.where(quietId), isNotEmpty);

      now = DateTime(2026, 10, 29, 23, 30);
      await service.rescheduleParentSchedules(
        profile.copyWith(
          parentPreferences: const ParentPreferences(quiet: false),
        ),
      );
      expect(presenter.pending.keys.where(quietId), isEmpty);
      expect(presenter.shown.single, contains('New grades'));
      expect(presenter.shownBodies.single, contains('2'));

      // Sent, they are not sent again on the next change.
      await service.rescheduleParentSchedules(
        profile.copyWith(parentPreferences: const ParentPreferences()),
      );
      expect(presenter.shown, hasLength(1));
    });

    test('quiet-hours alerts waiting move to the new end of the quiet '
        'hours', () async {
      final presenter = _Presenter();
      final now = DateTime(2026, 10, 29, 23);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(
        parentPreferences: const ParentPreferences(
          quietStart: 22 * 60,
          quietEnd: 7 * 60,
        ),
      );
      await service.processSnapshot(_grades(0), profile: profile);
      await service.processSnapshot(_grades(2), profile: profile);
      await service.rescheduleParentSchedules(
        profile.copyWith(
          parentPreferences: const ParentPreferences(
            quietStart: 22 * 60,
            quietEnd: 6 * 60 + 30,
          ),
        ),
      );
      final queued = presenter.pending.entries.where((e) => quietId(e.key));
      expect(queued.single.value.at, DateTime(2026, 10, 30, 6, 30));
      expect(presenter.shown, isEmpty);
    });

    test('alerts queued before an update keep counting with the new release '
        'key', () async {
      final presenter = _Presenter();
      final now = DateTime(2026, 10, 29, 23);
      final service = SchoolNotificationService(presenter, clock: () => now);
      final profile = _profile.copyWith(
        parentPreferences: const ParentPreferences(
          quietStart: 22 * 60,
          quietEnd: 7 * 60,
        ),
      );
      await service.processSnapshot(_grades(0), profile: profile);
      // What an earlier version saved: the release day without its time.
      final prefs = await SharedPreferences.getInstance();
      final key = 'parent_quiet_v1_${profile.id}_grades';
      await prefs.setInt(key, 2);
      await prefs.setString('${key}_release', '2026-10-30');
      await service.processSnapshot(_grades(1), profile: profile);
      final queued = presenter.pending.entries.where((e) => quietId(e.key));
      expect(queued.single.value.body, contains('3'));
    });
  });
  test(
    'role change persists and does not change the mailbox used for sending',
    () async {
      final (controller, repo, _) = await _parent();
      final id = controller.activeProfile!.id;
      expect(controller.isParent, isTrue);
      expect(controller.bottomTabs, [0, 6, 2, 5]);
      await controller.setProfileRole(id, ProfileRole.student);
      expect(controller.isParent, isFalse);
      expect(controller.activeProfile!.parent, isTrue);
      expect(controller.activeProfile!.synergiaLogin, 'child-parent');
      expect(
        (await controller.fetchMessageRecipients()).first.name,
        contains('child-parent'),
      );
      expect(
        (await repo.loadProfiles(reload: true)).first.role,
        ProfileRole.student,
      );
      await controller.setProfileRole(id, ProfileRole.parent);
      expect(controller.canUseStudentTools, isFalse);
      await controller.setParentPreferences(
        id,
        const ParentPreferences(studentTools: true),
      );
      expect(controller.canUseStudentTools, isTrue);
      controller.dispose();
    },
  );
  test(
    'confirmed absence mail is journaled without changing attendance locally',
    () async {
      final (controller, _, world) = await _parent();
      final id = controller.activeProfile!.id;
      final recipient = (await controller.fetchMessageRecipients()).first;
      await controller.sendAbsenceRequest(
        profileId: id,
        recordIds: {'nb-0'},
        recipient: recipient,
        subject: 'Absence request',
        body: 'Please excuse this lesson.',
      );
      final sent = await controller.absenceRequests(id);
      expect(sent, hasLength(1));
      expect(sent.single.state, AbsenceRequestState.sent);
      expect(sent.single.messageId, contains('child-parent'));
      expect(controller.snapshot.attendance.first.kind, AttendanceKind.absent);
      world.changes['child-parent'] = (data) =>
          _attendance(data, excused: true);
      await controller.sync();
      expect(
        controller.snapshot.attendance.first.kind,
        AttendanceKind.absentExcused,
      );
      controller.dispose();
    },
  );
  test(
    'uncertain sends remain in history and cannot be double-submitted',
    () async {
      final (controller, _, world) = await _parent();
      final id = controller.activeProfile!.id;
      final recipient = (await controller.fetchMessageRecipients()).first;
      final hold = Completer<void>();
      world.sending = hold.future;
      final sending = controller.sendAbsenceRequest(
        profileId: id,
        recordIds: {'nb-0'},
        recipient: recipient,
        subject: 'Request',
        body: 'Reason',
      );
      while ((await controller.absenceRequests(id)).isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      await expectLater(
        controller.sendAbsenceRequest(
          profileId: id,
          recordIds: {'nb-0'},
          recipient: recipient,
          subject: 'Request',
          body: 'Reason',
        ),
        throwsStateError,
      );
      hold.completeError(StateError('connection interrupted'));
      await expectLater(sending, throwsStateError);
      expect(
        (await controller.absenceRequests(id)).single.state,
        AbsenceRequestState.uncertain,
      );
      expect(controller.snapshot.attendance.first.kind, AttendanceKind.absent);
      controller.dispose();
    },
  );
  test(
    'stale absence IDs and foreign recipients are rejected before sending',
    () async {
      final (controller, _, _) = await _parent();
      final id = controller.activeProfile!.id;
      final recipient = (await controller.fetchMessageRecipients()).first;
      await expectLater(
        controller.sendAbsenceRequest(
          profileId: id,
          recordIds: {'stale'},
          recipient: recipient,
          subject: 'Request',
          body: 'Reason',
        ),
        throwsStateError,
      );
      await expectLater(
        controller.sendAbsenceRequest(
          profileId: id,
          recordIds: {'nb-0'},
          recipient: const MessageRecipient(
            id: 999,
            name: 'Other school',
            group: '',
          ),
          subject: 'Request',
          body: 'Reason',
        ),
        throwsStateError,
      );
      expect(await controller.absenceRequests(id), isEmpty);
      controller.dispose();
    },
  );
  test(
    'switching profiles during a send keeps mail in its originating profile',
    () async {
      final (controller, repo, world) = await _parent();
      final parentId = controller.activeProfile!.id;
      final found = await repo.availableStudents();
      final child = found.firstWhere((student) => student.login == 'child-u');
      await repo.addProfiles([child]);
      await controller.refreshProfiles();
      final recipient = (await controller.fetchMessageRecipients()).first;
      final hold = Completer<void>();
      world.sending = hold.future;
      final sending = controller.sendAbsenceRequest(
        profileId: parentId,
        recordIds: {'nb-0'},
        recipient: recipient,
        subject: 'Request',
        body: 'Reason',
      );
      while ((await controller.absenceRequests(parentId)).isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      final own = controller.profiles.firstWhere(
        (profile) => profile.synergiaLogin == 'child-u',
      );
      await controller.switchProfile(own.id);
      hold.complete();
      await sending;
      expect(controller.activeProfile!.id, own.id);
      expect(controller.snapshot.sentMessages, isEmpty);
      expect(
        (await controller.absenceRequests(parentId)).single.messageId,
        contains('child-parent'),
      );
      controller.dispose();
    },
  );
}
