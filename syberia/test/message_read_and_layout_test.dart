import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/data/librus/librus_client.dart';
import 'package:syberia/src/data/snapshot_cache.dart';
import 'package:syberia/src/domain/librus_error.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

import 'support/now_card.dart';

/// Whether the action under [key] can be taken now.
bool _enabled(WidgetTester tester, String key) =>
    tester
        .widget<InkResponse>(
          find
              .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byWidgetPredicate((w) => w is InkResponse),
                matchRoot: true,
              )
              .first,
        )
        .onTap !=
    null;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));

  Future<AppController> load(_ReadClient client, AppSnapshot data) async {
    SharedPreferences.setMockInitialValues({
      'active_profile_v1': jsonEncode(data.profile.toJson()),
      'last_librus_snapshot_v1': SnapshotCache.encode(data),
      'auto_sync_on_open_v1': false,
    });
    final controller = AppController(
      AppRepository(librusClient: client),
      updatesEnabled: false,
    );
    await controller.bootstrap();
    return controller;
  }

  test('bulk read contacts Librus only for unread messages, retains failures and persists successes', () async {
    final client = _ReadClient()..failures.add('b');
    final controller = await load(client, _data());
    await expectLater(
      controller.markMessagesRead(controller.snapshot.messages),
      throwsA(isA<LibrusException>()),
    );
    expect(client.opened, ['a', 'b', 'c']);
    expect(controller.markingMessagesRead, isFalse);
    expect(controller.error, isNotNull);
    expect(
      controller.snapshot.messages.where((m) => m.unread).map((m) => m.id),
      ['b'],
    );
    final restored = await AppRepository().load();
    expect(restored.messages.where((m) => m.unread).map((m) => m.id), ['b']);
    client.failures.clear();
    await controller.markMessagesRead(controller.snapshot.messages);
    expect(client.opened, ['a', 'b', 'c', 'b']);
    expect(controller.snapshot.unreadMessages, 0);
    expect(controller.error, isNull);
    await controller.markMessagesRead(controller.snapshot.messages);
    expect(client.opened, hasLength(4));
    controller.dispose();
  });

  testWidgets(
    'unread labels and bulk action update after opening and reading messages',
    (tester) async {
      final client = _ReadClient()..failures.add('b');
      final controller = await load(client, _data());
      controller.selectTab(5);
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      expect(_unreadDots(), findsNWidgets(3));
      await tester.tap(find.text('Subject a'));
      await tester.pumpAndSettle();
      expect(client.opened, ['a']);
      expect(controller.snapshot.unreadMessages, 2);
      expect((await AppRepository().load()).unreadMessages, 2);
      await tester.tap(find.byKey(const ValueKey('message-page-back')));
      await tester.pumpAndSettle();
      expect(_unreadDots(), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('messages-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-select-all')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('messages-mark-selected-read')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot.unreadMessages, 1);
      expect(_unreadDots(), findsOneWidget);
      expect(
        find.text(
          'Some messages could not be marked as read. Please try again.',
        ),
        findsOneWidget,
      );
      client.failures.clear();
      await tester.tap(
        find.byKey(const ValueKey('messages-mark-selected-read')),
      );
      await tester.pumpAndSettle();
      expect(_unreadDots(), findsNothing);
      expect(
        find.byKey(const ValueKey('messages-mark-selected-read')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'picking turns the bars to its actions, live once something is picked; delete confirms and retains failures',
    (tester) async {
      final client = _ReadClient()..failures.add('b');
      final controller = await load(client, _data());
      controller.selectTab(5);
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('messages-delete-selected')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('messages-mark-selected-read')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('messages-select')));
      await tester.pumpAndSettle();
      // The bars turn to picking at once; nothing picked, nothing to do.
      expect(find.text('Select messages'), findsWidgets);
      expect(_enabled(tester, 'messages-delete-selected'), isFalse);
      expect(_enabled(tester, 'messages-mark-selected-read'), isFalse);
      await tester.tap(find.byKey(const ValueKey('message-select-a')));
      await tester.tap(find.text('Subject b'));
      await tester.pumpAndSettle();
      expect(
        client.opened,
        isEmpty,
        reason: 'tapping in selection mode does not open mail',
      );
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('messages-delete-selected')));
      await tester.pumpAndSettle();
      expect(client.deleted, isEmpty);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(client.deleted, isEmpty);
      expect(find.text('Subject a'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('messages-delete-selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-confirm-delete')));
      await tester.pumpAndSettle();
      expect(client.deleted, ['a']);
      expect(find.text('Subject a'), findsNothing);
      expect(find.text('Subject b'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(
        find.text(
          'Some deletions could not be confirmed. Refresh the mailbox to check their status.',
        ),
        findsOneWidget,
      );
      expect((await AppRepository().load()).messages.map((m) => m.id), [
        'b',
        'c',
        'd',
      ]);
      client.failures.clear();
      await tester.tap(find.byKey(const ValueKey('messages-delete-selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-confirm-delete')));
      await tester.pumpAndSettle();
      expect(client.deleted, ['a', 'b']);
      expect(
        find.byKey(const ValueKey('messages-delete-selected')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'long press picks without reading, the bars offer read and delete; folder changes clear the picking',
    (tester) async {
      final client = _ReadClient();
      final controller = await load(client, _data());
      controller.selectTab(5);
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Subject c'));
      await tester.pumpAndSettle();
      expect(client.opened, isEmpty);
      expect(find.text('1 selected'), findsOneWidget);
      expect(_enabled(tester, 'messages-delete-selected'), isTrue);
      await tester.tap(
        find.byKey(const ValueKey('messages-mark-selected-read')),
      );
      await tester.pumpAndSettle();
      expect(client.opened, ['c']);
      expect(
        controller.snapshot.messages.firstWhere((m) => m.id == 'a').unread,
        isTrue,
      );
      // Read, it leaves the picking, and the bars are the tabs again.
      expect(
        find.byKey(const ValueKey('messages-mark-selected-read')),
        findsNothing,
      );
      await tester.longPress(find.text('Subject c'));
      await tester.pumpAndSettle();
      expect(_enabled(tester, 'messages-mark-selected-read'), isFalse);
      await tester.tap(find.byKey(const ValueKey('messages-delete-selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-confirm-delete')));
      await tester.pumpAndSettle();
      expect(client.deleted, ['c']);
      await tester.tap(find.byKey(const ValueKey('messages-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('message-select-a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-folder-sent')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('messages-delete-selected')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('messages-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-folder-inbox')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('messages-delete-selected')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'sent messages offer selection and deletion without a read action',
    (tester) async {
      final sent = SchoolMessage(
        id: 'sent-1',
        sender: '',
        subject: 'Sent subject',
        preview: '',
        receivedAt: DateTime.now(),
        unread: false,
        hasAttachments: false,
        sent: true,
        recipients: const ['Teacher'],
      );
      final client = _ReadClient()..outbox = [sent];
      final controller = await load(client, _data());
      controller.selectTab(5);
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-folder-sent')));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Sent subject'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('messages-mark-selected-read')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('messages-delete-selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('messages-confirm-delete')));
      await tester.pumpAndSettle();
      expect(client.deleted, ['sent-1']);
      expect(controller.snapshot.sentMessages, isEmpty);
      expect(controller.snapshot.messages, hasLength(4));
      expect((await AppRepository().load()).sentMessages, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('selection controls wrap on a narrow phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = await load(_ReadClient(), _data());
    controller.selectTab(5);
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('messages-select')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('message-select-a')));
    await tester.tap(find.byKey(const ValueKey('message-select-a')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('an attachment that fails to open says so inside the sheet', (
    tester,
  ) async {
    final controller = await load(_ReadClient(), _data());
    controller.selectTab(5);
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subject a'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('attachment-open-failed')), findsNothing);
    await tester.ensureVisible(find.text('plan.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('plan.pdf'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('attachment-open-failed')),
      findsOneWidget,
    );
    expect(find.text('The attachment could not be opened.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('swiping one message read that fails shows why', (tester) async {
    final client = _ReadClient()..failures.add('b');
    final controller = await load(client, _data());
    controller.selectTab(5);
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('message-b')),
      const Offset(500, 0),
    );
    await tester.pumpAndSettle();
    expect(client.opened, ['b']);
    expect(find.text('The message could not be loaded.'), findsOneWidget);
    expect(
      find.text('Some messages could not be marked as read. Please try again.'),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Today uses wall clock progress with Reduce Motion enabled', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final now = DateTime.now();
    // A lesson under way, which cannot cross midnight.
    if (now.hour < 1 || now.hour == 23) return;
    final start = now.subtract(const Duration(minutes: 9));
    final controller = await load(
      _ReadClient(),
      _data().copyWith(
        lessons: [
          Lesson(
            id: 'current',
            subject: 'Current lesson',
            teacher: '',
            room: '',
            start: start,
            end: start.add(const Duration(minutes: 45)),
          ),
        ],
      ),
    );
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('today-now-card'));
    expect(card, findsOneWidget);
    expect(find.text('Ends in 36 min'), findsOneWidget);
    expect(lessonProgress(tester), closeTo(0.2, 0.01));
    // Animation ticks and rebuilds must not make the real lesson end early.
    await tester.pump(const Duration(seconds: 30));
    await controller.setColorMode(AppColorMode.amoled);
    await tester.pumpAndSettle();
    expect(find.text('Ends in 36 min'), findsOneWidget);
    expect(lessonProgress(tester), closeTo(0.2, 0.01));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'calendar keeps every day inside the grid with glass insets and large text',
    (tester) async {
      GlassPlatform.debugSetBackend(GlassBackend.rendered);
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final controller = await load(_ReadClient(), _data());
      controller.selectTab(3);
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      final picker = find.byKey(const ValueKey('events-calendar'));
      final grid = find
          .descendant(of: picker, matching: find.byType(GridView))
          .first;
      final now = DateTime.now();
      final last = DateTime(now.year, now.month + 1, 0);
      final lastDay = find
          .descendant(of: picker, matching: find.text('${last.day}'))
          .first;
      final viewport = tester.getRect(grid);
      final day = tester.getRect(lastDay);
      expect(day.top, greaterThanOrEqualTo(viewport.top));
      expect(day.bottom, lessThanOrEqualTo(viewport.bottom));
      // The glass insets do not push the days down inside the grid.
      final firstDay = find
          .descendant(of: picker, matching: find.text('1'))
          .first;
      expect(
        tester.getRect(firstDay).top - viewport.top,
        lessThan(viewport.width / 7),
      );
      await tester.ensureVisible(lastDay);
      await tester.tap(lastDay);
      await tester.pumpAndSettle();
      controller.selectTab(0);
      await tester.pumpAndSettle();
      controller.selectTab(3);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(lastDay).bottom,
        lessThanOrEqualTo(tester.getRect(grid).bottom),
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

AppSnapshot _data() => AppSnapshot(
  profile: const StudentProfile(
    id: 'test',
    name: 'Test',
    school: '',
    provider: 'Librus Synergia',
  ),
  lessons: const [],
  grades: const [],
  events: const [],
  messages: [
    for (final id in ['a', 'b', 'c', 'd'])
      SchoolMessage(
        id: id,
        sender: 'Teacher',
        subject: 'Subject $id',
        preview: '',
        receivedAt: DateTime(2026, 10, 16),
        unread: id != 'd',
        hasAttachments: true,
      ),
  ],
  attendance: const [],
  announcements: const [],
  notices: const [],
  lastSync: DateTime.now(),
);

class _ReadClient extends LibrusClient {
  final opened = <String>[];
  final failures = <String>{};
  final deleted = <String>[];
  List<SchoolMessage> outbox = const [];
  @override
  Future<List<SchoolMessage>> fetchSentMessages() async => outbox;
  @override
  Future<void> deleteMessage(SchoolMessage message) async {
    if (failures.contains(message.id)) {
      throw const LibrusException(LibrusErrorCode.apiRejected);
    }
    deleted.add(message.id);
  }

  @override
  Future<Uri> fetchMessageAttachmentUrl({
    required String messageId,
    required String attachmentId,
  }) async =>
      throw const LibrusException(LibrusErrorCode.attachmentFetchFailed);

  @override
  Future<SchoolMessageContent> fetchMessageContent(
    SchoolMessage message,
  ) async {
    opened.add(message.id);
    if (failures.contains(message.id)) {
      throw const LibrusException(LibrusErrorCode.messageContentFailed);
    }
    return SchoolMessageContent(
      id: message.id,
      sender: message.sender,
      subject: message.subject,
      body: 'Content',
      receivedAt: message.receivedAt,
      attachments: [MessageAttachment(id: 'f-${message.id}', name: 'plan.pdf')],
    );
  }
}

/// The dots that mark unread messages in the list.
Finder _unreadDots() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('message-unread-'),
);
