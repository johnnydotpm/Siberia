import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';

const _profile = StudentProfile(
  id: 'test',
  name: 'Demo Student',
  school: 'School',
  provider: 'Librus Synergia',
);

AppSnapshot _snapshot({List<AttendanceRecord>? attendance}) {
  final now = clock.now();
  final today = DateTime(now.year, now.month, now.day);
  final month = now.month;
  final semester = month >= 2 && month <= 8 ? 2 : 1;
  SchoolEvent event(String id, String type, int days) => SchoolEvent(
    id: id,
    title: 'Wpis $id',
    subject: 'fizyka',
    date: DateTime(today.year, today.month, today.day + days),
    kind: EventKind.exam,
    typeLabel: type,
  );
  AttendanceRecord record(String id, AttendanceKind kind, int daysAgo) =>
      AttendanceRecord(
        id: id,
        date: DateTime(today.year, today.month, today.day - daysAgo),
        lessonNumber: 1,
        subject: 'Fizyka',
        type: kind.name,
        symbol: kind.name.substring(0, 2),
        kind: kind,
        semester: semester,
      );
  return AppSnapshot(
    profile: _profile,
    lessons: const [],
    grades: [
      for (final (index, subject) in ['matematyka', 'fizyka'].indexed)
        Grade(
          id: 'g$index',
          subject: subject,
          value: '${index + 4}',
          description: '',
          date: now,
          weight: 1,
          semester: semester,
        ),
    ],
    events: [
      SchoolEvent(
        id: 'hw1',
        title: 'Zadanie',
        subject: 'fizyka',
        date: DateTime(today.year, today.month, today.day + 1),
        kind: EventKind.homework,
      ),
      event('e1', 'sprawdzian', 2),
      event('e2', 'kartkówka', 3),
      event('e3', 'inne', 4),
    ],
    messages: [
      SchoolMessage(
        id: 'm1',
        sender: 'Nauczyciel Testowy',
        subject: 'Temat',
        preview: 'Treść',
        receivedAt: now,
      ),
    ],
    attendance:
        attendance ??
        [
          record('a1', AttendanceKind.present, 1),
          record('a2', AttendanceKind.absent, 2),
          record('a3', AttendanceKind.late, 3),
        ],
    announcements: [
      for (final id in ['an1', 'an2'])
        SchoolAnnouncement(
          id: id,
          title: 'Ogłoszenie $id',
          content: 'Treść',
          author: 'Dyrekcja',
          createdAt: now,
          validUntil: null,
          read: id == 'an2',
        ),
    ],
    notices: [
      for (final tone in NoticeTone.values)
        StudentNotice(
          id: tone.name,
          text: 'Uwaga',
          category: 'Kategoria',
          teacher: 'Nauczyciel Testowy',
          date: now,
          tone: tone,
        ),
    ],
    lastSync: now,
  );
}

Future<(AppController, _Repository)> _pump(
  WidgetTester tester, {
  int tab = 0,
  AppSnapshot? data,
  double height = 2400,
}) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': 'classic',
    // Past the first setup, which has tests of its own.
    'onboarding_done_v1': true,
  });
  tester.view.physicalSize = Size(400, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Made once the stored settings are in place, as it reads them.
  final repository = _Repository(data ?? _snapshot());
  final controller = AppController(repository, updatesEnabled: false);
  await controller.bootstrap();
  controller.selectTab(tab);
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return (controller, repository);
}

/// The cards on screen, top to bottom.
List<Rect> _cards(WidgetTester tester) => [
  for (final card in find.byType(Card).evaluate())
    tester.getRect(find.byWidget(card.widget)),
]..sort((a, b) => a.top.compareTo(b.top));

/// Whatever scrolls up and down in [area] fits, and so takes no swipe: no
/// stretch, no bounce, and a sheet still moves as a whole.
void _expectStill(WidgetTester tester, Finder area, String what) {
  final positions = [
    for (final state in tester.stateList<ScrollableState>(
      find.descendant(of: area, matching: find.byType(Scrollable)),
    ))
      if (state.position.axis == Axis.vertical) state.position,
  ];
  expect(positions, isNotEmpty, reason: what);
  for (final position in positions) {
    expect(position.maxScrollExtent, 0, reason: '$what fits');
    expect(
      position.physics.shouldAcceptUserOffset(position),
      isFalse,
      reason: what,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the side menu scrolls only when it does not fit',
    (tester) async {
      Future<void> openMenu() async {
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
      }

      await _pump(tester);
      await openMenu();
      _expectStill(tester, find.byType(Drawer), 'menu');
      await tester.pumpWidget(const SizedBox.shrink());

      // On a short screen it still scrolls.
      await _pump(tester, height: 500);
      await openMenu();
      final menu = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(Scrollable),
        ),
      );
      expect(menu.position.maxScrollExtent, greaterThan(0));
      expect(
        menu.position.physics.shouldAcceptUserOffset(menu.position),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('on an iPhone the side menu fits whole and stays still', (
    tester,
  ) async {
    // The screens and edges of an iPhone 14 and a 15 Pro, in points.
    for (final (width, height, top, bottom) in [
      (390.0, 844.0, 47.0, 34.0),
      (393.0, 852.0, 59.0, 34.0),
    ]) {
      for (final design in ['classic', 'glass']) {
        SharedPreferences.setMockInitialValues({
          'app_design_v1': design,
          'onboarding_done_v1': true,
        });
        tester.view.physicalSize = Size(width * 3, height * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        addTearDown(tester.view.reset);
        final controller = AppController(
          _Repository(_snapshot()),
          updatesEnabled: false,
        );
        await controller.bootstrap();
        await tester.pumpWidget(SyberiaApp(controller: controller));
        await tester.pumpAndSettle();
        final scaffold = tester.state<ScaffoldState>(
          find.byType(Scaffold).first,
        );
        scaffold.openDrawer();
        await tester.pumpAndSettle();
        final what = '$design, ${width}x$height';
        _expectStill(tester, find.byType(Drawer), what);
        // Every entry shows in full.
        final menu = tester.getRect(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.byType(Scrollable),
          ),
        );
        for (var index = 0; index < 10; index++) {
          final entry = tester.getRect(
            find.byKey(ValueKey('drawer-entry-$index')),
          );
          expect(entry.bottom, lessThanOrEqualTo(menu.bottom), reason: what);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the side menu\'s entries take its whole height', (tester) async {
    // The screens and edges of an iPhone SE, 14, 15 Pro and 16 Pro Max, in
    // points.
    for (final (width, height, top, bottom) in [
      (375.0, 667.0, 20.0, 0.0),
      (390.0, 844.0, 47.0, 34.0),
      (393.0, 852.0, 59.0, 34.0),
      (440.0, 956.0, 62.0, 34.0),
    ]) {
      for (final design in ['classic', 'glass']) {
        SharedPreferences.setMockInitialValues({
          'app_design_v1': design,
          'onboarding_done_v1': true,
        });
        tester.view.physicalSize = Size(width * 3, height * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        addTearDown(tester.view.reset);
        final controller = AppController(
          _Repository(_snapshot()),
          updatesEnabled: false,
        );
        await controller.bootstrap();
        await tester.pumpWidget(SyberiaApp(controller: controller));
        await tester.pumpAndSettle();
        tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
        await tester.pumpAndSettle();
        final what = '$design, ${width}x$height';
        final list = find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(Scrollable),
        );
        final menu = tester.getRect(list);
        // A menu too short for all scrolls, and builds only what shows.
        final scrolls =
            tester.state<ScrollableState>(list).position.maxScrollExtent > 0;
        final entries = [
          for (var index = 0; index < (scrolls ? 5 : 10); index++)
            tester.getRect(find.byKey(ValueKey('drawer-entry-$index'))),
        ];
        // Never below the compact rows. A title the test font's wide
        // letters wrap makes its row taller.
        for (final entry in entries) {
          expect(entry.height, greaterThanOrEqualTo(48), reason: what);
        }
        // Where all fit, the last ends where the menu does: no gap is left
        // above the profile.
        if (!scrolls) {
          expect(
            menu.bottom - entries.last.bottom,
            lessThanOrEqualTo(4),
            reason: what,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a fitting menu rejects inherited always-scrollable physics', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    final menu = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      ),
    );
    expect(menu.position.maxScrollExtent, 0);
    final physics = menu.position.physics.applyTo(
      const AlwaysScrollableScrollPhysics(),
    );
    expect(physics.shouldAcceptUserOffset(menu.position), isFalse);
    // A short menu must not start bouncing just because it has a stale offset.
    expect(
      physics.shouldAcceptUserOffset(
        FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 0,
          pixels: 20,
          viewportDimension: menu.position.viewportDimension,
          axisDirection: AxisDirection.down,
          devicePixelRatio: 1,
        ),
      ),
      isFalse,
    );
    final origin = tester.getTopLeft(find.text('Today').last);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Drawer)),
    );
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();
    expect(tester.getTopLeft(find.text('Today').last), origin);
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('sheets that fit move as a whole', (tester) async {
    final (controller, _) = await _pump(tester, tab: 2);
    final sheet = find.byType(BottomSheet);
    Future<void> check(String what) async {
      await tester.pumpAndSettle();
      _expectStill(tester, sheet, what);
      Navigator.of(tester.element(sheet)).pop();
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('grades-subject-matematyka')));
    await check('subject grades');
    controller.selectTab(6);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('attendance-subject-Fizyka')));
    await check('subject attendance');
    // A message opens on a page of its own, not a sheet.
    controller.selectTab(9);
    await tester.pumpAndSettle();
    // On a phone the Today row opens Today arranged, and Add its gallery.
    await tester.tap(find.byKey(const ValueKey('settings-today-screen')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('today-add')));
    await check('Today gallery');
    await tester.tap(find.byKey(const ValueKey('today-done')));
    controller.selectTab(9);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-short-names')));
    await check('short names');
    await tester.tap(find.byKey(const ValueKey('settings-profile')));
    await check('profiles');
    await tester.tap(find.byKey(const ValueKey('settings-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profiles-add')));
    await check('add profile');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'the login form stays still; an empty day only pulls to refresh',
    (tester) async {
      await _pump(
        tester,
        data: AppSnapshot(
          profile: const StudentProfile(
            id: '',
            name: '',
            school: '',
            provider: '',
          ),
          lessons: const [],
          grades: const [],
          events: const [],
          messages: const [],
          attendance: const [],
          announcements: const [],
          notices: const [],
          lastSync: DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
      await tester.tap(find.byIcon(Icons.login_rounded));
      await tester.pumpAndSettle();
      _expectStill(tester, find.byType(BottomSheet), 'login');
      await tester.pumpWidget(const SizedBox.shrink());

      // A day with no lessons, as the timetable opens on one here. It fits,
      // and moves only to be pulled to refresh, as every other page.
      await _pump(tester, tab: 1);
      final day = find.byType(Scaffold).first;
      expect(
        find.descendant(of: day, matching: find.byType(RefreshIndicator)),
        findsOneWidget,
      );
      final position = tester
          .stateList<ScrollableState>(
            find.descendant(of: day, matching: find.byType(Scrollable)),
          )
          .map((state) => state.position)
          .firstWhere((position) => position.axis == Axis.vertical);
      expect(position.maxScrollExtent, 0, reason: 'empty day fits');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('every page starts 16 from the edge', (tester) async {
    for (final tab in [0, 2, 3, 4, 6, 7, 8, 9]) {
      await _pump(tester, tab: tab);
      final cards = _cards(tester);
      expect(cards, isNotEmpty, reason: 'tab $tab');
      expect(cards.first.left, 16, reason: 'tab $tab');
      expect(cards.first.right, 400 - 16, reason: 'tab $tab');
      await tester.pumpWidget(const SizedBox.shrink());
    }
    // Messages open with the search, not a card.
    await _pump(tester, tab: 5);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('messages-search'))).dx,
      16,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cards of a list never touch', (tester) async {
    for (final tab in [3, 6, 7, 8]) {
      await _pump(tester, tab: tab);
      final cards = _cards(tester);
      for (var index = 1; index < cards.length; index++) {
        final gap = cards[index].top - cards[index - 1].bottom;
        expect(gap, greaterThanOrEqualTo(8), reason: 'tab $tab, card $index');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('sheets have one kind of title', (tester) async {
    final (controller, _) = await _pump(tester, tab: 2);
    Future<TextStyle> title(String text) async {
      await tester.pumpAndSettle();
      final style = tester.widget<Text>(find.text(text).last).style!;
      Navigator.of(tester.element(find.text(text).last)).pop();
      await tester.pumpAndSettle();
      return style;
    }

    final expected = Theme.of(tester.element(find.byType(Scaffold).first))
        .textTheme
        .headlineSmall!;
    final styles = <String, TextStyle>{};
    await tester.tap(find.byKey(const ValueKey('grades-subject-matematyka')));
    styles['subject'] = await title('Matematyka');
    controller.selectTab(9);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    styles['language'] = await title('Language');
    await tester.tap(find.byKey(const ValueKey('settings-today-screen')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('today-edit-tile-grades')));
    styles['tile sizes'] = await title('Average grade');
    await tester.tap(find.byKey(const ValueKey('today-done')));
    controller.selectTab(9);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-timetable')));
    styles['timetable'] = await title('Timetable style');
    await tester.tap(find.byKey(const ValueKey('settings-profile')));
    styles['profiles'] = await title('Profiles');
    for (final MapEntry(key: sheet, value: style) in styles.entries) {
      expect(style.fontSize, expected.fontSize, reason: sheet);
      expect(style.fontWeight, FontWeight.w800, reason: sheet);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('signing out asks first', (tester) async {
    final (controller, repository) = await _pump(tester, tab: 9);
    Future<void> tapLogout() async {
      await tester.tap(find.byKey(const ValueKey('settings-profile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('account-logout')));
      await tester.pumpAndSettle();
    }

    await tapLogout();
    expect(
      find.text(
        'Sign out? Your diary data leaves this phone until you sign in again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.logouts, 0);
    expect(controller.snapshot.profile.provider, 'Librus Synergia');

    await tapLogout();
    await tester.tap(find.byKey(const ValueKey('account-logout-confirm')));
    await tester.pumpAndSettle();
    expect(repository.logouts, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('attendance with no entries says there is no data', (
    tester,
  ) async {
    await _pump(tester, tab: 6, data: _snapshot(attendance: const []));
    expect(find.text('No attendance yet'), findsOneWidget);
    expect(find.text('Attendance summary'), findsNothing);
    expect(find.byType(Card), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('list pages refresh on a pull, as Today does', (tester) async {
    for (final tab in [2, 3, 6, 7, 8]) {
      final (_, repository) = await _pump(tester, tab: tab);
      final page = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      // Far enough for any viewport: the indicator arms at a quarter of it.
      await tester.fling(page.first, const Offset(0, 1500), 1000);
      await tester.pumpAndSettle();
      expect(repository.syncs, 1, reason: 'tab $tab');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

class _Repository extends AppRepository {
  _Repository(this.data);
  final AppSnapshot data;
  int syncs = 0;
  int logouts = 0;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<AppSnapshot> sync(AppSnapshot current) async {
    syncs++;
    return current;
  }

  @override
  Future<AppSnapshot> logout() async {
    logouts++;
    return AppSnapshot(
      profile: const StudentProfile(id: '', name: '', school: '', provider: ''),
      lessons: const [],
      grades: const [],
      events: const [],
      messages: const [],
      attendance: const [],
      announcements: const [],
      notices: const [],
      lastSync: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];

  @override
  Future<SchoolMessageContent> fetchMessageContent(
    SchoolMessage message, {
    String? profileId,
  }) async => SchoolMessageContent(
    id: message.id,
    sender: message.sender,
    subject: message.subject,
    body: 'Krótka treść.',
    receivedAt: message.receivedAt,
  );
}
