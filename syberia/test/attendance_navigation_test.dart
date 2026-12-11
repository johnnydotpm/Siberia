import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/domain/profiles.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

AttendanceRecord _record(String id, DateTime date, AttendanceKind kind) =>
    AttendanceRecord(
      id: id,
      date: date,
      lessonNumber: 1,
      subject: 'Matematyka',
      type: 'Obecność',
      symbol: 'ob',
      kind: kind,
    );

Future<AppController> _pump(
  WidgetTester tester, {
  Locale? locale,
  List<AttendanceRecord>? attendance,
  List<Grade> grades = const [],
  SchoolProfile? profile,
  Map<String, Object?> providerData = const {},
}) async {
  // Tall enough for the whole attendance page, narrow enough for the bar.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final now = clock.now();
  final day = DateTime(now.year, now.month, now.day);
  final controller = AppController(
    _Repository(
      AppSnapshot(
        profile: const StudentProfile(
          id: 'test',
          name: 'Test',
          school: 'School',
          provider: 'Librus Synergia',
        ),
        lessons: const [],
        grades: grades,
        events: const [],
        messages: const [],
        attendance:
            attendance ??
            [
              _record('a1', day, AttendanceKind.present),
              _record('a2', day, AttendanceKind.absent),
            ],
        announcements: const [],
        notices: const [],
        lastSync: now,
        attendanceComplete: profile?.providerId != 'prymus',
        providerData: providerData,
      ),
      activeProfile: profile,
    ),
    updatesEnabled: false,
  );
  await controller.bootstrap();
  if (locale != null) await controller.setLocale(locale);
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

NavigationBarThemeData _navigationTheme(WidgetTester tester) => tester
    .widget<NavigationBarTheme>(
      find
          .ancestor(
            of: find.byType(NavigationBar),
            matching: find.byType(NavigationBarTheme),
          )
          .first,
    )
    .data;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () => SharedPreferences.setMockInitialValues({'app_design_v1': 'classic'}),
  );

  testWidgets('under glass bars the calendar days follow their weekdays', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_design_v1': 'glass'});
    GlassPlatform.debugSetBackend(GlassBackend.rendered);
    addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
    // A phone's notch and home indicator, which the page passes on.
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    final controller = await _pump(tester, locale: const Locale('ru'));
    controller.selectTab(6);
    await tester.pumpAndSettle();

    final weekdays = tester.getRect(find.text('Пн'));
    final grid = tester.getRect(find.byType(GridView));
    final first = tester.getRect(
      find.descendant(of: find.byType(GridView), matching: find.text('1')),
    );
    // In the first row, right below, not after the screen's safe area.
    final cell = grid.width / 7;
    expect(first.center.dy - weekdays.bottom, lessThan(cell));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Prymus displays official percentages with zero absence rows', (
    tester,
  ) async {
    final controller = await _pump(
      tester,
      locale: const Locale('en'),
      attendance: const [],
      profile: const SchoolProfile(
        id: 'test',
        account: 'fixture',
        synergiaLogin: null,
        name: 'Test',
        providerId: 'prymus',
      ),
      providerData: const {
        'attendance': {
          'metadata': {
            'schoolYear': '2026/2027',
            'term': 'I',
            'percentages': [
              {'schoolYear': '2025/2026', 'term': 'I', 'month': '77'},
              {
                'schoolYear': '2026/2027',
                'term': 'I',
                'month': '95.25',
                'termPresence': '0',
              },
            ],
          },
        },
      },
    );
    controller.selectTab(6);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('prymus-attendance-percentages')),
      findsOneWidget,
    );
    expect(find.text('95.3%'), findsOneWidget);
    expect(find.text('0.0%'), findsOneWidget);
    expect(find.text('77%'), findsNothing);
    expect(find.text('Full year'), findsOneWidget); // Period selector only.
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Prymus distinguishes school averages from unassigned grades', (
    tester,
  ) async {
    final controller = await _pump(
      tester,
      locale: const Locale('en'),
      profile: const SchoolProfile(
        id: 'test',
        account: 'fixture',
        synergiaLogin: null,
        name: 'Test',
        providerId: 'prymus',
      ),
      grades: [
        Grade(
          id: 'unassigned',
          subject: 'Mathematics',
          value: '5',
          description: '',
          date: DateTime(2026, 11),
          weight: 1,
          semester: 0,
        ),
      ],
      providerData: const {
        'grades': {
          'metadata': {
            'averages': [
              {
                'subject': null,
                'term': 'I',
                'type': 'S',
                'classMark': 0,
                'value': '4.20',
              },
              {
                'subject': null,
                'term': 'I',
                'type': 'S',
                'classMark': 1,
                'value': '4.50',
              },
            ],
          },
        },
      },
    );
    controller.selectTab(2);
    await tester.pumpAndSettle();
    expect(find.text('No semester'), findsOneWidget);
    expect(find.text('Mathematics'), findsOneWidget);
    await tester.tap(find.text('Semester 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Averages reported by the school'));
    await tester.pumpAndSettle();
    expect(find.text('4.20'), findsOneWidget);
    expect(find.text('4.50'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('the attendance calendar and rate follow the app language', (
    tester,
  ) async {
    final controller = await _pump(tester, locale: const Locale('ru'));
    controller.selectTab(6);
    await tester.pumpAndSettle();

    final month = DateFormat.yMMMM('ru').format(clock.now());
    expect(
      find.text('${month[0].toUpperCase()}${month.substring(1)}'),
      findsOneWidget,
    );
    expect(find.text('Пн'), findsOneWidget);
    expect(find.text('Вс'), findsOneWidget);
    expect(find.text('Pn'), findsNothing);
    expect(find.textContaining('50,0'), findsWidgets);
    expect(find.textContaining('50.0'), findsNothing);
    expect(find.textContaining('урок 1'), findsWidgets);
    expect(find.textContaining('lekcja'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('attendance-calendar-legend')),
        matching: find.text('Частичное отсутствие'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the legends fit a narrow phone with large text', (tester) async {
    final now = clock.now();
    final day = DateTime(now.year, now.month, now.day);
    final controller = await _pump(
      tester,
      locale: const Locale('pl'),
      attendance: [
        for (final (index, kind) in AttendanceKind.values.indexed)
          _record('k$index', day, kind),
      ],
    );
    tester.view.physicalSize = const Size(360, 2400);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    controller.selectTab(6);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('attendance-calendar-legend')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a day with absences and a late lesson is partly absent', (
    tester,
  ) async {
    final now = clock.now();
    final day = DateTime(now.year, now.month, now.day);
    final controller = await _pump(
      tester,
      attendance: [
        _record('a1', day, AttendanceKind.absent),
        _record('a2', day, AttendanceKind.absent),
        // The last lesson was attended, only late.
        _record('a3', day, AttendanceKind.late),
      ],
    );
    controller.selectTab(6);
    await tester.pumpAndSettle();
    final legend = find.byKey(const ValueKey('attendance-calendar-legend'));
    expect(
      find.descendant(of: legend, matching: find.text('Partly absent')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Absent')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'flat chart has visible proportional segments in AMOLED and an empty term stays valid',
    (tester) async {
      final date = clock.now();
      const counts = [129, 64, 17, 11];
      const kinds = [
        AttendanceKind.present,
        AttendanceKind.absent,
        AttendanceKind.absentExcused,
        AttendanceKind.late,
      ];
      final controller = await _pump(
        tester,
        locale: const Locale('pl'),
        attendance: [
          for (var kind = 0; kind < kinds.length; kind++)
            for (var index = 0; index < counts[kind]; index++)
              _record('$kind-$index', date, kinds[kind]),
        ],
      );
      await controller.setColorMode(AppColorMode.amoled);
      await controller.setAttendanceChartStyle(AttendanceChartStyle.bar);
      controller.selectTab(6);
      await tester.pumpAndSettle();
      final bar = find.byKey(const ValueKey('attendance-flat-chart'));
      final segments = find.descendant(
        of: bar,
        matching: find.byType(ColoredBox),
      );
      expect(segments, findsNWidgets(4));
      final size = tester.getSize(bar);
      for (var index = 0; index < counts.length; index++) {
        final segment = tester.getSize(segments.at(index));
        expect(segment.height, size.height);
        expect(segment.height, greaterThan(0));
        expect(segment.width, closeTo(size.width * counts[index] / 221, 0.01));
      }
      expect(find.textContaining('63,3%'), findsWidgets);
      await tester.tap(find.text('Semestr 2'));
      await tester.pumpAndSettle();
      expect(segments, findsOneWidget);
      expect(tester.getSize(segments).height, size.height);
      expect(find.textContaining('0,0%'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('a page from the menu leaves no tab selected', (tester) async {
    final controller = await _pump(tester);
    expect(_navigationTheme(tester).indicatorColor, isNot(Colors.transparent));

    for (final tab in [3, 4, 6, 7, 8, 9]) {
      controller.selectTab(tab);
      await tester.pumpAndSettle();
      expect(_navigationTheme(tester).indicatorColor, Colors.transparent);
    }

    // Today is still one tap away.
    await tester.tap(find.text('Today').last);
    await tester.pumpAndSettle();
    expect(controller.tabIndex, 0);
    expect(_navigationTheme(tester).indicatorColor, isNot(Colors.transparent));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _Repository extends AppRepository {
  _Repository(this.data, {this.activeProfile});
  final AppSnapshot data;
  @override
  final SchoolProfile? activeProfile;

  @override
  List<SchoolProfile> get profiles => [?activeProfile];

  @override
  Future<AppSnapshot> load() async => data;

  // The real one would reach Librus; the Today look-ahead asks for weeks.
  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}
