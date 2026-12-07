import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/librus_error.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';
import 'package:syberia/src/ui/glass/glass_shell.dart';

final _now = DateTime.now();
final _today = DateTime(_now.year, _now.month, _now.day);

/// Whether the lessons, from an hour before now to two and a half after,
/// are all today's; the tests that need them skip near midnight.
final _lessonsToday = _now.hour >= 2 && _now.hour < 21;

Lesson _lesson(String id, String subject, int from) => Lesson(
  id: id,
  subject: subject,
  teacher: 'Ewa Próbna',
  room: '12',
  start: _now.add(Duration(minutes: from)),
  end: _now.add(Duration(minutes: from + 45)),
);

Grade _grade(String id, String subject, int hours) => Grade(
  id: id,
  subject: subject,
  value: '5',
  description: '',
  date: _now.subtract(Duration(hours: hours)),
  weight: 1,
  semester: 1,
  category: 'Sprawdzian',
);

SchoolMessage _message(String id, String sender) => SchoolMessage(
  id: id,
  sender: sender,
  subject: 'Wycieczka',
  preview: 'Prośba o zgody',
  receivedAt: _now.subtract(const Duration(hours: 1)),
  unread: true,
);

SchoolEvent _event(String id, EventKind kind, int days) => SchoolEvent(
  id: id,
  title: 'Rozdział $id',
  subject: 'Fizyka',
  date: _today.add(Duration(days: days)),
  kind: kind,
);

AppSnapshot _snapshot({DateTime? lastSync, List<Grade>? grades}) => AppSnapshot(
  profile: const StudentProfile(
    id: 'p1',
    name: 'Anna Przykładowa',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: [
    _lesson('l1', 'Matematyka', -60),
    _lesson('l2', 'Historia', -10),
    _lesson('l3', 'Fizyka', 45),
    _lesson('l4', 'Biologia', 100),
  ],
  grades: grades ?? [_grade('g1', 'Matematyka', 2)],
  events: [
    _event('h1', EventKind.homework, 1),
    _event('h2', EventKind.homework, 2),
    _event('e1', EventKind.exam, 3),
  ],
  messages: [_message('m1', 'Joanna Krawczyk')],
  attendance: const [],
  announcements: const [],
  notices: const [],
  lastSync: lastSync ?? _now,
);

class _Repository extends AppRepository {
  _Repository(this.data);
  AppSnapshot data;

  /// What a sync brings; a sync throws [error] instead when it is set, and
  /// waits for [hold] when that is set.
  AppSnapshot? next;
  Object? error;
  Completer<void>? hold;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<AppSnapshot> sync(AppSnapshot current) async {
    await hold?.future;
    if (error case final error?) throw error;
    return data = next ?? current;
  }

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}

Future<AppController> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  TargetPlatform platform = TargetPlatform.windows,
  String design = 'glass',
  String locale = 'en',
  double scale = 1,
  Map<String, Object> prefs = const {},
  // Built once the preferences are set, as a repository reads them as it is
  // made.
  _Repository Function()? repository,
}) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': design,
    'app_locale_v1': locale,
    'auto_sync_on_open_v1': false,
    'onboarding_done_v1': true,
    ...prefs,
  });
  GlassPlatform.debugSetBackend(GlassBackend.rendered);
  addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
  debugDefaultTargetPlatformOverride = platform;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final controller = AppController(
    repository?.call() ?? _Repository(_snapshot()),
    updatesEnabled: false,
  );
  await controller.bootstrap();
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  return controller;
}

/// Leaves the app and the platform as other tests expect them.
Future<void> _end(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
  debugDefaultTargetPlatformOverride = null;
}

Rect _rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the desktop shell', () {
    testWidgets('a wide glass window on a computer has the sidebar, its '
        'pages in two groups', (tester) async {
      final controller = await _pump(tester);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);
      expect(_rect(tester, 'desktop-sidebar').width, 240);
      // No glass on a computer's window.
      expect(find.byType(GlassPanel), findsNothing);
      expect(find.text('STUDY'), findsOneWidget);
      expect(find.text('CONTACT'), findsOneWidget);
      // Homework before the calendar, the messages in the second group,
      // settings at the bottom.
      final order = [0, 1, 2, 4, 3, 6, 5, 7, 8, 9];
      final tops = [
        for (final page in order) _rect(tester, 'drawer-entry-$page').top,
      ];
      expect(tops, [...tops]..sort());
      expect(_rect(tester, 'drawer-entry-0').height, 36);
      await tester.tap(find.byKey(const ValueKey('drawer-entry-2')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.tabIndex, 2);
      await _end(tester, controller);
    });

    testWidgets('the unread messages are counted by their page', (
      tester,
    ) async {
      final controller = await _pump(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('drawer-entry-5')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      await _end(tester, controller);
    });

    testWidgets('the sidebar folds to its icons and stays folded', (
      tester,
    ) async {
      var controller = await _pump(tester);
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.sidebarFolded, isTrue);
      expect(_rect(tester, 'desktop-sidebar').width, 64);
      expect(find.text('STUDY'), findsNothing);
      // The pages are still there, named by their tooltips.
      expect(find.byKey(const ValueKey('drawer-entry-5')), findsOneWidget);
      expect(find.byTooltip('Messages'), findsOneWidget);
      final saved = (await SharedPreferences.getInstance()).getBool(
        'desktop_sidebar_folded_v1',
      );
      expect(saved, isTrue);
      await _end(tester, controller);

      controller = await _pump(
        tester,
        prefs: {'desktop_sidebar_folded_v1': true},
      );
      expect(_rect(tester, 'desktop-sidebar').width, 64);
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_rect(tester, 'desktop-sidebar').width, 240);
      await _end(tester, controller);
    });

    testWidgets('a narrow window keeps it folded, with no toggle', (
      tester,
    ) async {
      final controller = await _pump(tester, size: const Size(1000, 800));
      expect(_rect(tester, 'desktop-sidebar').width, 64);
      expect(find.byKey(const ValueKey('sidebar-toggle')), findsNothing);
      expect(tester.takeException(), isNull);
      await _end(tester, controller);
    });

    testWidgets('the profile at its foot opens the profiles', (tester) async {
      final controller = await _pump(tester);
      expect(find.text('Anna Przykładowa'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drawer-profile')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Anna Przykładowa'), findsAtLeastNWidgets(2));
      await _end(tester, controller);
    });

    testWidgets('phones, tablets and the Material designs keep their layout', (
      tester,
    ) async {
      var controller = await _pump(tester, platform: TargetPlatform.android);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);
      expect(find.byType(GlassPanel), findsOneWidget);
      await _end(tester, controller);

      controller = await _pump(tester, platform: TargetPlatform.iOS);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);
      await _end(tester, controller);

      controller = await _pump(tester, design: 'classic');
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);
      expect(find.byKey(const ValueKey('desktop-today')), findsNothing);
      await _end(tester, controller);

      // A computer's window narrower than a tablet's has the phone's.
      controller = await _pump(tester, size: const Size(700, 900));
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);
      await _end(tester, controller);
    });
  });

  group('Today on a computer', () {
    testWidgets('the lesson card, the figures and the day end on one line, '
        'and so do the cards of a row', (tester) async {
      if (!_lessonsToday) return;
      final controller = await _pump(
        tester,
        prefs: {
          'today_layout_v1': [
            'currentLesson',
            'summary',
            'news',
            'grades',
            'homework',
            'events',
            'messages',
          ],
        },
      );
      expect(find.byKey(const ValueKey('desktop-today')), findsOneWidget);
      final hero = _rect(tester, 'today-now-card');
      final tiles = _rect(tester, 'today-widgets');
      final day = _rect(tester, 'today-day');
      expect(hero.top, day.top);
      expect(tiles.bottom, moreOrLessEquals(day.bottom));
      expect(hero.width, greaterThan(day.width));
      expect(day.width, 320);
      // The day's four lessons, the one on marked.
      expect(find.byKey(const ValueKey('today-day-l2')), findsOneWidget);
      expect(find.byKey(const ValueKey('today-day-l4')), findsOneWidget);
      // Two cards a row beside nothing new: three to a row, one height.
      final grades = _rect(tester, 'today-recent-grades');
      final homework = _rect(tester, 'today-homework');
      final events = _rect(tester, 'today-events');
      expect(grades.top, homework.top);
      expect(grades.bottom, homework.bottom);
      expect(homework.bottom, events.bottom);
      expect(tester.takeException(), isNull);
      await _end(tester, controller);
    });

    testWidgets('what is new goes down the right, as tall as the cards', (
      tester,
    ) async {
      // A grade known before, as nothing is news on the first fill.
      final known = _grade('g0', 'Biologia', 20);
      _Repository make() => _Repository(_snapshot(grades: [known]))
        ..next = _snapshot(
          grades: [
            known,
            _grade('g1', 'Matematyka', 1),
            _grade('g2', 'Fizyka', 2),
            _grade('g3', 'Historia', 3),
          ],
        );
      final controller = await _pump(
        tester,
        repository: make,
        prefs: {
          'today_layout_v1': [
            'currentLesson',
            'summary',
            'news',
            '-grades',
            'homework',
            'events',
            'messages',
          ],
        },
      );
      unawaited(controller.sync());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final news = _rect(tester, 'today-news');
      expect(news.width, 320);
      final homework = _rect(tester, 'today-homework');
      final messages = _rect(tester, 'today-messages');
      expect(news.top, homework.top);
      // The last pair grows down to where the news end.
      expect(messages.bottom, moreOrLessEquals(news.bottom));
      expect(find.byKey(const ValueKey('today-news-grade-g1')), findsOneWidget);
      await _end(tester, controller);
    });

    testWidgets('hidden blocks stay hidden, the others keep their order', (
      tester,
    ) async {
      final controller = await _pump(
        tester,
        prefs: {
          'today_layout_v1': [
            'currentLesson',
            'summary',
            '-news',
            'events',
            '-homework',
            'grades',
          ],
        },
      );
      expect(find.byKey(const ValueKey('today-homework')), findsNothing);
      final events = _rect(tester, 'today-events');
      final grades = _rect(tester, 'today-recent-grades');
      expect(events.left, lessThan(grades.left));
      await _end(tester, controller);
    });

    testWidgets('without the lesson card the figures lead', (tester) async {
      final controller = await _pump(
        tester,
        prefs: {
          'today_layout_v1': ['-currentLesson', 'summary', 'homework'],
        },
      );
      expect(find.byKey(const ValueKey('today-now-card')), findsNothing);
      expect(find.byKey(const ValueKey('today-day')), findsNothing);
      expect(find.byKey(const ValueKey('today-widgets')), findsOneWidget);
      await _end(tester, controller);
    });

    testWidgets('"All" opens the page of the block', (tester) async {
      final controller = await _pump(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('today-homework')),
          matching: find.text('All'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.tabIndex, 4);
      await _end(tester, controller);
    });

    testWidgets('no connection: a line to say so, the data kept, and a way '
        'to try again', (tester) async {
      if (!_lessonsToday) return;
      late _Repository repository;
      final controller = await _pump(
        tester,
        repository: () => repository = _Repository(_snapshot())
          ..error = const LibrusException(LibrusErrorCode.networkUnavailable),
      );
      await controller.sync();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('today-offline')), findsOneWidget);
      expect(find.textContaining('No internet connection.'), findsOneWidget);
      expect(find.byKey(const ValueKey('today-error')), findsNothing);
      expect(find.byKey(const ValueKey('today-now-card')), findsOneWidget);
      repository.error = null;
      await tester.tap(find.byKey(const ValueKey('today-offline-retry')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('today-offline')), findsNothing);
      await _end(tester, controller);
    });

    testWidgets('the first sync shows placeholders', (tester) async {
      if (!_lessonsToday) return;
      late _Repository repository;
      final controller = await _pump(
        tester,
        repository: () => repository = _Repository(
          _snapshot(lastSync: DateTime.fromMillisecondsSinceEpoch(0)),
        )..hold = Completer<void>(),
      );
      unawaited(controller.sync());
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('today-loading')), findsOneWidget);
      expect(find.byKey(const ValueKey('today-day')), findsNothing);
      repository.hold!.complete();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('today-loading')), findsNothing);
      expect(find.byKey(const ValueKey('today-day')), findsOneWidget);
      await _end(tester, controller);
    });

    for (final (locale, scale, size) in [
      ('de', 1.0, const Size(1000, 900)),
      ('pl', 1.0, const Size(1280, 860)),
      ('ru', 2.0, const Size(1440, 2400)),
      ('uk', 1.6, const Size(1100, 2000)),
    ]) {
      testWidgets('$locale at ×$scale in ${size.width.round()} points fits', (
        tester,
      ) async {
        final controller = await _pump(
          tester,
          locale: locale,
          scale: scale,
          size: size,
        );
        expect(find.byKey(const ValueKey('desktop-today')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _end(tester, controller);
      });
    }
  });
}
