import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/theme/wallpaper_colors.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

import 'support/contrast.dart';
import 'support/now_card.dart';
import 'support/profile_fakes.dart';
import 'support/test_clock.dart';

// Today in the Classic and Expressive designs: the same tiles, on the same
// places, as in the glass design, drawn by Material's rules.

/// The widget tests' day and time.
final _now = testNow;
final _today = DateTime(_now.year, _now.month, _now.day);
DateTime _day(int days) =>
    DateTime(_today.year, _today.month, _today.day + days);

Lesson _lesson(String id, String subject, int from) => Lesson(
  id: id,
  subject: subject,
  teacher: 'Ewa Próbna',
  room: '12',
  start: _now.add(Duration(minutes: from)),
  end: _now.add(Duration(minutes: from + 45)),
);

Grade _grade(String id, String subject, String value, int daysAgo) => Grade(
  id: id,
  subject: subject,
  value: value,
  description: 'Kartkówka',
  date: _day(-daysAgo),
  weight: 1,
  semester: 1,
);

AttendanceRecord _mark(String id, int daysAgo, AttendanceKind kind) =>
    AttendanceRecord(
      id: id,
      date: _day(-daysAgo),
      lessonNumber: 1,
      subject: 'Matematyka',
      type: kind.name,
      symbol: '',
      kind: kind,
    );

SchoolMessage _message(String id, String sender, {bool unread = true}) =>
    SchoolMessage(
      id: id,
      sender: sender,
      subject: 'Wycieczka',
      preview: '',
      receivedAt: _now.subtract(const Duration(hours: 1)),
      unread: unread,
    );

/// A full day: lessons on, grades in four subjects, a week of attendance,
/// unread messages from three people, today's lucky number, homework and a
/// test.
AppSnapshot _full({Map<String, String> moduleErrors = const {}}) => _snapshot(
  lessons: [
    _lesson('l1', 'Język polski', -80),
    _lesson('l2', 'Matematyka', -20),
    _lesson('l3', 'Fizyka', 35),
  ],
  grades: [
    _grade('g1', 'Matematyka', '5', 1),
    _grade('g2', 'Matematyka', '4', 3),
    _grade('g3', 'Fizyka', '3', 2),
    _grade('g4', 'Język polski', '6', 4),
    _grade('g5', 'Historia', '2', 5),
    _grade('g6', 'Biologia', '4+', 6),
  ],
  attendance: [
    for (var day = 0; day < 5; day++)
      _mark('p$day', day, AttendanceKind.present),
    _mark('a1', 1, AttendanceKind.absent),
    _mark('t1', 2, AttendanceKind.late),
  ],
  messages: [
    _message('m1', 'Anna Testowa'),
    _message('m2', 'Piotr Przykładowy'),
    _message('m3', 'Maria Wzorcowa'),
  ],
  events: [
    SchoolEvent(
      id: 'h1',
      title: 'Zadania 1-5',
      subject: 'Matematyka',
      date: _day(1),
      kind: EventKind.homework,
    ),
    SchoolEvent(
      id: 'e1',
      title: 'Ułamki',
      subject: 'Matematyka',
      date: _day(3),
      kind: EventKind.exam,
      typeLabel: 'Sprawdzian',
    ),
  ],
  luckyNumbers: [LuckyNumber(number: 13, day: _now)],
  moduleErrors: moduleErrors,
);

AppSnapshot _snapshot({
  List<Lesson> lessons = const [],
  List<Grade> grades = const [],
  List<AttendanceRecord> attendance = const [],
  List<SchoolMessage> messages = const [],
  List<SchoolEvent> events = const [],
  List<FreeDay> freeDays = const [],
  List<LuckyNumber> luckyNumbers = const [],
  Map<String, String> moduleErrors = const {},
}) => AppSnapshot(
  profile: const StudentProfile(
    id: 'p1',
    name: 'Anna Przykładowa',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: lessons,
  grades: grades,
  events: events,
  messages: messages,
  attendance: attendance,
  announcements: const [],
  notices: const [],
  freeDays: freeDays,
  luckyNumbers: luckyNumbers,
  moduleErrors: moduleErrors,
  lastSync: _now,
);

class _Repository extends AppRepository {
  _Repository(this.data);
  final AppSnapshot data;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<AppSnapshot> sync(AppSnapshot current) async => current;

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}

/// Every tile at [size], or the nearest a tile has, placed as the grid
/// places them.
TodayTiles _allAt(TileSize size) => TodayTiles([
  for (final tile in TodayTile.values)
    (
      tile: tile,
      size: tile.sizes.contains(size) ? size : tile.sizes.last,
      visible: true,
    ),
]);

/// Frames for a while: the wavy bar of a lesson on never stops moving, so
/// the page never settles.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [controller]'s app in [design], [size] large, its text [scale] times.
Future<void> _show(
  WidgetTester tester,
  AppController controller, {
  Size size = const Size(412, 2600),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await _frames(tester);
}

/// The app in [design] on [data].
Future<AppController> _pump(
  WidgetTester tester,
  String design,
  AppSnapshot data, {
  Size size = const Size(412, 2600),
  double scale = 1,
  String colors = 'light',
  String locale = 'en',
  TodayTiles? tiles,
}) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': design,
    'app_locale_v1': locale,
    'app_color_mode_v1': colors,
    'auto_sync_on_open_v1': false,
  });
  if (design == 'glass') {
    GlassPlatform.debugSetBackend(GlassBackend.rendered);
    addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
  }
  final controller = AppController(_Repository(data), updatesEnabled: false);
  await controller.bootstrap();
  if (tiles != null) await controller.setTodayTiles(tiles);
  await _show(tester, controller, size: size, scale: scale);
  return controller;
}

Future<void> _done(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
}

final _grid = find.byKey(const ValueKey('today-widgets'));

/// The tiles on Today by their keys.
const _tileKeys = ['summary-grades', 'summary-absences', 'summary-messages'];
final _luckyTile = find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('today-lucky-number-'),
);
Finder _tile(String key) =>
    key == 'lucky' ? _luckyTile : find.byKey(ValueKey(key));

/// Where each tile stands in the grid: its column and its first row,
/// counted from the tiles' order top to bottom.
Map<String, (int, int)> _places(WidgetTester tester) {
  final grid = tester.getRect(_grid);
  final tops = <String, double>{};
  final columns = <String, int>{};
  for (final key in [..._tileKeys, 'lucky']) {
    final rect = tester.getRect(_tile(key));
    tops[key] = rect.top - grid.top;
    columns[key] = rect.left - grid.left < grid.width / 4 ? 0 : 1;
  }
  final rows = (tops.values.toSet().toList()..sort());
  return {
    for (final key in tops.keys) key: (columns[key]!, rows.indexOf(tops[key]!)),
  };
}

/// Today's blocks, the card of the lesson on among them.
final _blocks = find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('today-block-'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => WallpaperColors.ask = () async => null);

  for (final design in const ['classic', 'expressive']) {
    group(design, () {
      testWidgets('every tile in every size draws whole', (tester) async {
        for (final width in const [360.0, 412.0]) {
          for (final size in TileSize.values) {
            for (final data in [_full(), _snapshot()]) {
              final controller = await _pump(
                tester,
                design,
                data,
                size: Size(width, 2600),
                tiles: _allAt(size),
              );
              final reason = '$size at $width, ${data.grades.length} grades';
              expect(tester.takeException(), isNull, reason: reason);
              for (final key in _tileKeys) {
                expect(_tile(key), findsOneWidget, reason: '$key, $reason');
              }
              expect(
                _luckyTile,
                data.luckyNumbers.isEmpty ? findsNothing : findsOneWidget,
                reason: reason,
              );
              await _done(tester, controller);
            }
          }
        }
      });

      testWidgets('the tiles stand where they stand in the glass design', (
        tester,
      ) async {
        const tiles = TodayTiles(
          [
            (tile: TodayTile.grades, size: TileSize.wide, visible: true),
            (tile: TodayTile.attendance, size: TileSize.tall, visible: true),
            (tile: TodayTile.messages, size: TileSize.small, visible: true),
            (tile: TodayTile.lucky, size: TileSize.small, visible: true),
          ],
          spots: {
            TodayTile.grades: (column: 0, row: 0),
            TodayTile.attendance: (column: 1, row: 1),
            TodayTile.messages: (column: 0, row: 1),
            TodayTile.lucky: (column: 0, row: 2),
          },
        );
        final glass = await _pump(tester, 'glass', _full(), tiles: tiles);
        final inGlass = _places(tester);
        await _done(tester, glass);
        final controller = await _pump(tester, design, _full(), tiles: tiles);
        expect(_places(tester), inGlass);
        expect(inGlass['summary-grades'], (0, 0));
        expect(inGlass['summary-absences'], (1, 1));
        expect(inGlass['lucky'], (0, 2));
        // The wide tile across both columns, the tall one over two rows.
        final grid = tester.getRect(_grid);
        expect(tester.getSize(_tile('summary-grades')).width, grid.width);
        expect(
          tester.getRect(_tile('summary-absences')).bottom,
          tester.getRect(_luckyTile).bottom,
        );
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('the view together has no tiles', (tester) async {
        SharedPreferences.setMockInitialValues({
          'app_design_v1': design,
          'app_locale_v1': 'en',
          'auto_sync_on_open_v1': false,
        });
        final world = FakeLibrusWorld()..syncedAt = () => clock.now();
        final repository = world.repository();
        final found = await repository.signIn(
          username: familyEmail,
          password: 'x',
        );
        for (final profile in await repository.addProfiles(found.students)) {
          await repository.syncProfile(profile.id);
        }
        final controller = AppController(repository, updatesEnabled: false);
        await controller.bootstrap();
        await controller.openTogether();
        await _show(tester, controller);
        expect(controller.together, isTrue);
        // The figures of both, as a summary, rather than tiles.
        expect(_grid, findsNothing);
        expect(_luckyTile, findsNothing);
        expect(find.byKey(const ValueKey('today-widgets')), findsNothing);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('large text puts the tiles in one column, and fits', (
        tester,
      ) async {
        for (final scale in const [1.35, 2.0]) {
          for (final size in const [TileSize.small, TileSize.large]) {
            final controller = await _pump(
              tester,
              design,
              _full(),
              size: const Size(412, 6000),
              scale: scale,
              tiles: _allAt(size),
            );
            final reason = '$size at $scale';
            expect(tester.takeException(), isNull, reason: reason);
            final grid = tester.getRect(_grid);
            for (final key in [..._tileKeys, 'lucky']) {
              final rect = tester.getRect(_tile(key));
              expect(rect.left, grid.left, reason: '$key, $reason');
              expect(rect.width, grid.width, reason: '$key, $reason');
            }
            await _done(tester, controller);
          }
        }
      });

      testWidgets('with nothing to tell, each part says so', (tester) async {
        // No lessons, grades, unread messages or lucky number.
        var controller = await _pump(
          tester,
          design,
          _snapshot(messages: [_message('m1', 'Anna Testowa', unread: false)]),
        );
        expect(tester.takeException(), isNull);
        expect(_luckyTile, findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('summary-grades')),
            matching: find.text('–'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('summary-messages')),
            matching: find.text('All read'),
          ),
          findsOneWidget,
        );
        await _done(tester, controller);

        // The lessons over, the next ones tomorrow.
        controller = await _pump(
          tester,
          design,
          _snapshot(
            lessons: [
              Lesson(
                id: 'done',
                subject: 'Fizyka',
                teacher: '',
                room: '',
                start: _today,
                end: _today.add(const Duration(seconds: 1)),
              ),
              Lesson(
                id: 'next',
                subject: 'Historia',
                teacher: '',
                room: '',
                start: _day(1).add(const Duration(hours: 8)),
                end: _day(1).add(const Duration(hours: 8, minutes: 45)),
              ),
            ],
          ),
        );
        final card = find.byKey(const ValueKey('today-now-card'));
        expect(
          find.descendant(
            of: card,
            matching: find.text('Lessons are over for today'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('Tomorrow')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await _done(tester, controller);

        // A holiday under way: the card counts its days.
        controller = await _pump(
          tester,
          design,
          _snapshot(
            freeDays: [
              FreeDay(
                id: 'winter',
                kind: FreeDayKind.school,
                name: 'Ferie zimowe',
                from: _day(-2),
                to: _day(2),
              ),
            ],
          ),
        );
        expect(
          find.byKey(const ValueKey('today-holiday-left')),
          findsOneWidget,
        );
        expect(find.text('Ferie zimowe'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('a parent sees the tiles and what to excuse', (tester) async {
        SharedPreferences.setMockInitialValues({
          'app_design_v1': design,
          'app_locale_v1': 'en',
          'auto_sync_on_open_v1': false,
        });
        final world = FakeLibrusWorld()..syncedAt = () => clock.now();
        world.changes['child-parent'] = (data) => AppSnapshot(
          profile: data.profile,
          lessons: data.lessons,
          grades: data.grades,
          events: data.events,
          messages: data.messages,
          announcements: data.announcements,
          notices: data.notices,
          freeDays: data.freeDays,
          lastSync: data.lastSync,
          attendance: [
            _mark('a1', 2, AttendanceKind.absent),
            _mark('a2', 3, AttendanceKind.absent),
          ],
        );
        final repository = world.repository();
        final found = await repository.signIn(
          username: parentEmail,
          password: 'x',
        );
        final added = await repository.addProfiles(found.students);
        for (final profile in added) {
          await repository.syncProfile(profile.id);
        }
        await repository.switchProfile(
          added.firstWhere((profile) => profile.parent).id,
        );
        final controller = AppController(repository, updatesEnabled: false);
        await controller.bootstrap();
        await _show(tester, controller);
        expect(controller.isParent, isTrue);
        expect(_grid, findsOneWidget);
        expect(find.byKey(const ValueKey('today-to-excuse')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('summary-absences')),
            matching: find.text('To excuse: 2'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('a plugin without some modules still shows the rest', (
        tester,
      ) async {
        final controller = await _pump(
          tester,
          design,
          _full(moduleErrors: const {'grades': 'x', 'attendance': 'x'}),
          tiles: _allAt(TileSize.wide),
        );
        expect(
          find.textContaining(RegExp('grades', caseSensitive: false)),
          findsWidgets,
        );
        for (final key in _tileKeys) {
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        }
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('a wide screen keeps two columns of tiles', (tester) async {
        final controller = await _pump(
          tester,
          design,
          _full(),
          size: const Size(1100, 1400),
        );
        expect(tester.takeException(), isNull);
        final grid = tester.getRect(_grid);
        final grades = tester.getRect(_tile('summary-grades'));
        final attendance = tester.getRect(_tile('summary-absences'));
        expect(grades.top, attendance.top);
        expect(grades.width, lessThan(grid.width / 2));
        await _done(tester, controller);
      });

      testWidgets('with Reduce Motion nothing keeps moving', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final controller = await _pump(tester, design, _full());
        // Settles: no wave on the bar, no glide, no counting.
        await tester.pumpAndSettle();
        expect(lessonProgress(tester), closeTo(20 / 45, 0.03));
        // A tile held down answers at once.
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('summary-grades'))),
        );
        await tester.pump();
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('headings, tiles and buttons read, reach and contrast', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        for (final colors in const ['light', 'dark', 'amoled']) {
          final controller = await _pump(
            tester,
            design,
            _full(),
            colors: colors,
          );
          // Each block's heading is a heading.
          expect(
            tester.getSemantics(find.text('Homework')),
            isSemantics(isHeader: true),
          );
          // A tile reads as what it shows, and can be tapped.
          final tile = tester.getSemantics(
            find.byKey(const ValueKey('summary-grades')),
          );
          expect(tile, isSemantics(hasTapAction: true));
          expect(tile.label, contains('Average grade'));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          expect(lowContrast(tester, _blocks), isEmpty, reason: colors);
          await _done(tester, controller);
        }
        handle.dispose();
      });
    });
  }

  testWidgets('Expressive reads well on the colours of any wallpaper', (
    tester,
  ) async {
    const wallpapers = [
      Color(0xFF4A7C45),
      Color(0xFFB3261E),
      Color(0xFFE6C229),
      Color(0xFF6750A4),
      Color(0xFF8A8A8A),
      Color(0xFF00639B),
    ];
    for (final seed in wallpapers) {
      WallpaperColors.ask = () async => {'seed': seed.toARGB32()};
      for (final colors in const ['light', 'dark', 'amoled']) {
        final controller = await _pump(
          tester,
          'expressive',
          _full(),
          colors: colors,
        );
        // As the app does before its first frame on a phone.
        await controller.refreshWallpaperColors();
        await _frames(tester);
        expect(controller.wallpaperColors?.seed, seed);
        expect(
          lowContrast(tester, _blocks),
          isEmpty,
          reason: '${seed.toARGB32().toRadixString(16)} $colors',
        );
        await _done(tester, controller);
      }
    }
  });

  /// The lesson on now with one after it, a break before a lesson, and
  /// days off under way, each with a long subject or name.
  final states = <String, AppSnapshot Function()>{
    'lesson': () => _snapshot(
      lessons: [
        _lesson('a', 'Wychowanie do życia w rodzinie', -10),
        _lesson('b', 'Edukacja dla bezpieczeństwa', 40),
        _lesson('c', 'Fizyka', 90),
      ],
    ),
    'break': () => _snapshot(
      lessons: [
        _lesson('a', 'Fizyka', -60),
        _lesson('b', 'Wychowanie do życia w rodzinie', 10),
      ],
    ),
    'holiday': () => _snapshot(
      lessons: [
        Lesson(
          id: 'after',
          subject: 'Edukacja dla bezpieczeństwa',
          teacher: 'Ewa Próbna',
          room: '12',
          start: _day(3).add(const Duration(hours: 8)),
          end: _day(3).add(const Duration(hours: 8, minutes: 45)),
        ),
      ],
      freeDays: [
        FreeDay(
          id: 'winter',
          kind: FreeDayKind.school,
          name: 'Przerwa świąteczna i ferie zimowe',
          from: _day(-2),
          to: _day(2),
        ),
      ],
    ),
  };

  testWidgets('the lesson card is laid out alike in Classic and Expressive', (
    tester,
  ) async {
    const order = [
      'today-now-when',
      'today-now-day',
      'today-now-left',
      'today-now-next',
    ];
    for (final design in const ['classic', 'expressive']) {
      final controller = await _pump(tester, design, states['lesson']!());
      final card = find.byKey(const ValueKey('today-now-card'));
      final tops = [
        for (final key in order)
          tester
              .getTopLeft(
                find.descendant(of: card, matching: find.byKey(ValueKey(key))),
              )
              .dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()), reason: design);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('today-now-day')),
          matching: find.byKey(const ValueKey('today-now-progress')),
        ),
        findsOneWidget,
        reason: design,
      );
      await _done(tester, controller);
    }
  });

  testWidgets('the lesson card fits in any language, width and text size', (
    tester,
  ) async {
    for (final design in const ['classic', 'expressive']) {
      for (final MapEntry(key: state, value: data) in states.entries) {
        for (final locale in const ['en', 'pl', 'de', 'ru', 'uk']) {
          final controller = await _pump(
            tester,
            design,
            data(),
            locale: locale,
            size: const Size(320, 1400),
          );
          for (final width in const [320.0, 360.0, 412.0]) {
            for (final scale in const [1.0, 1.35, 2.0]) {
              // A new card each time: a row that overflowed says so once.
              await tester.pumpWidget(const SizedBox.shrink());
              await _show(
                tester,
                controller,
                size: Size(width, 1400),
                scale: scale,
              );
              expect(
                tester.takeException(),
                isNull,
                reason: '$design $state $locale $width $scale',
              );
              expect(
                find.byKey(const ValueKey('today-now-card')),
                findsOneWidget,
              );
            }
          }
          await _done(tester, controller);
        }
      }
    }
  });

  testWidgets('the countdown rolls on one line and changes at once on two', (
    tester,
  ) async {
    final rolls = <String, bool>{};
    for (final (locale, scale) in const [('en', 1.0), ('de', 2.0)]) {
      // A lesson ending on a whole minute: its countdown goes down by one
      // as the next minute starts.
      final now = clock.now();
      final minute = DateTime(
        now.year,
        now.month,
        now.day,
        now.hour,
        now.minute,
      );
      Lesson lesson(String id, String subject, int from) => Lesson(
        id: id,
        subject: subject,
        teacher: 'Ewa Próbna',
        room: '12',
        start: minute.add(Duration(minutes: from)),
        end: minute.add(Duration(minutes: from + 45)),
      );
      final controller = await _pump(
        tester,
        'classic',
        _snapshot(
          lessons: [
            lesson('a', 'Wychowanie do życia w rodzinie', -10),
            lesson('b', 'Edukacja dla bezpieczeństwa', 40),
          ],
        ),
        locale: locale,
        size: const Size(412, 1400),
        scale: scale,
      );
      final left = find.byKey(const ValueKey('today-now-left'));
      String label() => tester.getSemantics(left).label;
      final before = label();
      await tester.pump(
        minute.add(const Duration(minutes: 1)).difference(clock.now()),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(label(), isNot(before), reason: locale);
      rolls[locale] = find
          .descendant(of: left, matching: find.byType(Row))
          .evaluate()
          .isNotEmpty;
      expect(tester.takeException(), isNull, reason: locale);
      await _frames(tester);
      await _done(tester, controller);
    }
    // In German with large text the countdown takes two lines: rolled on
    // one, it ran past the card for the roll.
    expect(rolls, {'en': true, 'de': false});
  });
}
