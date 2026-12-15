import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/ui/glass/glass_controls_small.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';
import 'package:syberia/src/ui/glass/glass_shell.dart';

import 'support/test_clock.dart';

/// The widget tests' day and time.
final _now = testNow;
final _today = DateTime(_now.year, _now.month, _now.day);

AppSnapshot _snapshot() => AppSnapshot(
  profile: const StudentProfile(
    id: 'p1',
    name: 'Anna Przykładowa',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: const [],
  grades: const [],
  events: const [],
  messages: const [],
  attendance: const [],
  announcements: const [],
  notices: const [],
  freeDays: const [],
  luckyNumbers: [LuckyNumber(number: 7, day: _today)],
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

Finder _key(String key) => find.byKey(ValueKey(key));

/// The app in [design], glass by default, drawn by Flutter unless
/// [backend] says. The edges of glass edit mode blink without end, so
/// animations are off unless [animate].
Future<AppController> _pump(
  WidgetTester tester, {
  String design = 'glass',
  GlassBackend backend = GlassBackend.rendered,
  bool animate = false,
}) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': design,
    'app_locale_v1': 'en',
    'auto_sync_on_open_v1': false,
  });
  GlassPlatform.debugSetBackend(
    design == 'glass' ? backend : GlassBackend.none,
  );
  addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (!animate) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final controller = AppController(
    _Repository(_snapshot()),
    updatesEnabled: false,
  );
  await controller.bootstrap();
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _done(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
}

/// Holds Today until it is arranged.
Future<void> _edit(WidgetTester tester, {bool settle = true}) async {
  await tester.longPress(_key('summary-grades'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// The tiles on Today, in order.
List<TodayTile> _order(AppController controller) => [
  for (final entry in controller.todayTiles.tiles)
    if (controller.showsTodayTile(entry.tile)) entry.tile,
];

void main() {
  testWidgets('held, Today is arranged; Done and Back end it', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);

    expect(_key('today-edit-hint'), findsOneWidget);
    expect(_key('glass-bar-button-today-done'), findsOneWidget);
    expect(_key('glass-bar-button-sync'), findsNothing);
    // Large blocks fold into bars; the tiles stay as they are.
    expect(_key('today-edit-block-homework'), findsOneWidget);
    expect(_key('today-edit-block-currentLesson'), findsOneWidget);
    expect(_key('today-edit-tile-lucky'), findsOneWidget);
    // Every tile and bar has its «−», every tile its corner and its edge.
    expect(_key('today-remove-tile-grades'), findsOneWidget);
    expect(_key('today-remove-block-homework'), findsOneWidget);
    expect(find.byType(GlassCornerHandle), findsNWidgets(4));
    expect(
      find.byType(GlassBlinkRim),
      findsNWidgets(find.byType(GlassCircleButton).evaluate().length),
    );
    expect(_key('today-add'), findsOneWidget);

    await tester.tap(_key('glass-bar-button-today-done'));
    await tester.pumpAndSettle();
    expect(_key('today-edit-hint'), findsNothing);
    expect(_key('glass-bar-button-sync'), findsOneWidget);

    await _edit(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_key('today-edit-hint'), findsNothing);
    expect(_key('summary-grades'), findsOneWidget);

    // Another tab ends it too.
    await _edit(tester);
    controller.selectTab(2);
    await tester.pumpAndSettle();
    controller.selectTab(0);
    await tester.pumpAndSettle();
    expect(_key('today-edit-hint'), findsNothing);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('the «−» buttons and the corners read nothing of the page: '
      'they stand on the cards', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    for (final finder in [
      find.byType(GlassCircleButton),
      find.byType(GlassCornerHandle),
    ]) {
      expect(finder, findsWidgets);
      expect(
        find.descendant(of: finder, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
    }
    await _done(tester, controller);
  });

  testWidgets('«−» takes a tile or a block away at once, and it stays away', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _edit(tester);

    await tester.tap(_key('today-remove-tile-messages'));
    await tester.pumpAndSettle();
    expect(_key('today-edit-tile-messages'), findsNothing);
    expect(controller.showsTodayTile(TodayTile.messages), isFalse);
    expect(await AppRepository().loadTodayTiles(), controller.todayTiles);

    await tester.tap(_key('today-remove-block-homework'));
    await tester.pumpAndSettle();
    expect(_key('today-edit-block-homework'), findsNothing);
    expect(controller.todayLayout.shows(TodayBlock.homework), isFalse);

    // The place it left stays free, the others keep theirs.
    expect(_key('today-free-0-1'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a small tile left alone keeps its half of the row', (
    tester,
  ) async {
    for (final scale in const [1.0, 1.6]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final controller = await _pump(tester);
      await _edit(tester);
      for (final tile in const ['grades', 'messages', 'lucky']) {
        await tester.tap(_key('today-remove-tile-$tile'));
        await tester.pumpAndSettle();
      }
      await tester.tap(_key('glass-bar-button-today-done'));
      await tester.pumpAndSettle();

      final row = tester.getSize(_key('today-widgets')).width;
      final tile = tester.getSize(_key('summary-absences')).width;
      // With large text every tile has its row whole.
      expect(tile, moreOrLessEquals(scale > 1 ? row : (row - 12) / 2));
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

  testWidgets('a large tile is two rows tall, with little to show too', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _edit(tester);
    await tester.tap(_key('today-edit-tile-messages'));
    await tester.pumpAndSettle();
    await tester.tap(_key('tile-size-large'));
    await tester.pumpAndSettle();
    await tester.tap(_key('glass-bar-button-today-done'));
    await tester.pumpAndSettle();

    // Nothing is unread, and the tile is still large.
    final small = tester.getSize(_key('summary-absences')).height;
    final large = tester.getSize(_key('summary-messages')).height;
    expect(small, greaterThanOrEqualTo(104));
    expect(large, greaterThanOrEqualTo(104 * 2 + 12));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a tile carried to another place stays there, and nothing '
      'else can be touched meanwhile', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    expect(_order(controller).first, TodayTile.grades);

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-edit-tile-grades')),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveBy(const Offset(0, 8));
    await tester.pump();
    // No «−» and no corner anywhere while it is carried.
    expect(find.byType(GlassCircleButton), findsNothing);
    expect(find.byType(GlassCornerHandle), findsNothing);
    expect(_key('today-lifted'), findsOneWidget);

    await gesture.moveTo(tester.getCenter(_key('today-edit-tile-lucky')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_order(controller).last, TodayTile.grades);
    expect(find.byType(GlassCornerHandle), findsNWidgets(4));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a bar carried below another stays there', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    List<TodayBlock> shown() => controller.todayLayout.visible.toList();
    expect(
      shown().indexOf(TodayBlock.homework),
      lessThan(shown().indexOf(TodayBlock.events)),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-edit-block-homework')),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveBy(const Offset(0, 8));
    await tester.pump();
    await gesture.moveTo(
      tester.getCenter(_key('today-edit-block-events')) + const Offset(0, 20),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      shown().indexOf(TodayBlock.homework),
      greaterThan(shown().indexOf(TodayBlock.events)),
    );
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('the corner pulled out makes a tile wide, and says so', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _edit(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-resize-grades')),
    );
    await tester.pump();
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump();
    }
    expect(_key('today-stretching'), findsOneWidget);
    expect(
      find.descendant(of: _key('today-size-chip'), matching: find.text('Wide')),
      findsOneWidget,
    );
    expect(find.text('2 of 4'), findsOneWidget);
    // Only the corner under the finger shows.
    expect(find.byType(GlassCornerHandle), findsOneWidget);
    expect(find.byType(GlassCircleButton), findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.todayTiles.sizeOf(TodayTile.grades), TileSize.wide);
    expect(_key('today-stretching'), findsNothing);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a stretched tile stands in its sizes, not under the finger', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _edit(tester);
    final small = tester.getSize(_key('today-edit-tile-grades')).width;
    final row = small * 2 + 12;

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-resize-grades')),
    );
    await tester.pump();
    for (var step = 0; step < 3; step++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await tester.pump();
    // Pulled 60 out: still small, only a little stretched towards it.
    var width = tester.getSize(_key('today-stretching')).width;
    expect(width, greaterThan(small));
    expect(width, lessThanOrEqualTo(small + 14));

    for (var step = 0; step < 5; step++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await tester.pump();
    // Past the middle: the whole row, whatever the finger.
    width = tester.getSize(_key('today-stretching')).width;
    expect(width, moreOrLessEquals(row, epsilon: 14));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_key('today-stretching'), findsNothing);
    expect(
      tester.getSize(_key('today-edit-tile-grades')).width,
      moreOrLessEquals(row),
    );
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a stretched tile springs to its next size and lands before '
      'it is let in', (tester) async {
    final controller = await _pump(tester, animate: true);
    await _edit(tester, settle: false);
    final small = tester.getSize(_key('today-edit-tile-grades')).width;
    final row = small * 2 + 12;

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-resize-grades')),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(150, 0));
    await tester.pump();
    // Its new place is known a frame later.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 60));
    // On the way: neither the small size nor the row yet.
    final width = tester.getSize(_key('today-stretching')).width;
    expect(width, greaterThan(small + 14));
    expect(width, lessThan(row - 14));

    await gesture.up();
    await tester.pump();
    // Landing: the card is still there for a moment.
    expect(_key('today-stretching'), findsOneWidget);
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_key('today-stretching'), findsNothing);
    expect(controller.todayTiles.sizeOf(TodayTile.grades), TileSize.wide);
    expect(
      tester.getSize(_key('today-edit-tile-grades')).width,
      moreOrLessEquals(row),
    );
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('every corner is on the right; pulled down it makes a tile '
      'tall, the one on the right too', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    for (final tile in const ['grades', 'attendance']) {
      final corner = find.descendant(
        of: _key('today-resize-$tile'),
        matching: find.byType(GlassCornerHandle),
      );
      expect(tester.widget<GlassCornerHandle>(corner).mirrored, isFalse);
      expect(
        tester.getCenter(corner).dx,
        greaterThan(tester.getRect(_key('today-edit-tile-$tile')).center.dx),
      );
    }

    final gesture = await tester.startGesture(
      tester.getCenter(_key('today-resize-attendance')),
    );
    await tester.pump();
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump();
    }
    await tester.pump();
    expect(
      find.descendant(of: _key('today-size-chip'), matching: find.text('Tall')),
      findsOneWidget,
    );
    expect(find.text('3 of 4'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.todayTiles.sizeOf(TodayTile.attendance), TileSize.tall);
    final tall = tester.getRect(_key('today-edit-tile-attendance'));
    final grades = tester.getRect(_key('today-edit-tile-grades'));
    expect(tall.left, greaterThan(grades.right));
    expect(tall.top, moreOrLessEquals(grades.top));
    expect(tall.height, greaterThan(grades.height * 2));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('every figure comes tall, two rows high, and fits', (
    tester,
  ) async {
    for (final scale in const [1.0, 1.3]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final controller = await _pump(tester);
      await _edit(tester);
      for (final tile in const ['grades', 'attendance', 'messages']) {
        await tester.tap(_key('today-edit-tile-$tile'));
        await tester.pumpAndSettle();
        await tester.tap(_key('tile-size-tall'));
        await tester.pumpAndSettle();
      }
      await tester.tap(_key('glass-bar-button-today-done'));
      await tester.pumpAndSettle();
      for (final key in const [
        'summary-grades',
        'summary-absences',
        'summary-messages',
      ]) {
        expect(
          tester.getSize(_key(key)).height,
          greaterThanOrEqualTo(104 * 2 + 12),
        );
      }
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

  testWidgets('tiles stand in one column only, on the left or the right, '
      'and a row below the last takes one', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    for (final tile in const ['messages', 'lucky']) {
      await tester.tap(_key('today-remove-tile-$tile'));
      await tester.pumpAndSettle();
    }
    // One row: grades and attendance.
    expect(_key('today-free-0-1'), findsNothing);

    Future<void> carry(String tile, String to, {required int rows}) async {
      final gesture = await tester.startGesture(
        tester.getCenter(_key('today-edit-tile-$tile')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump();
      // Carried, a row below the other tiles shows, and no more.
      expect(_key('today-free-1-${rows - 1}'), findsOneWidget);
      expect(_key('today-free-0-$rows'), findsNothing);
      expect(_key('today-free-1-$rows'), findsNothing);
      await gesture.moveTo(tester.getCenter(_key(to)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // One row below shows at once.
    await carry('attendance', 'today-free-0-1', rows: 2);
    expect(controller.todayTiles.spots[TodayTile.attendance], (
      column: 0,
      row: 1,
    ));
    expect(_key('today-free-1-0'), findsOneWidget);
    expect(_key('today-free-1-1'), findsOneWidget);

    await tester.tap(_key('glass-bar-button-today-done'));
    await tester.pumpAndSettle();
    final row = tester.getRect(_key('today-widgets'));
    var grades = tester.getRect(_key('summary-grades'));
    var attendance = tester.getRect(_key('summary-absences'));
    expect(attendance.left, moreOrLessEquals(grades.left));
    expect(attendance.top, greaterThan(grades.bottom));
    expect(attendance.right, lessThan(row.center.dx));

    await _edit(tester);
    await carry('grades', 'today-free-1-0', rows: 2);
    await carry('attendance', 'today-free-1-1', rows: 3);
    expect(controller.todayTiles.spots[TodayTile.grades], (column: 1, row: 0));
    expect(controller.todayTiles.spots[TodayTile.attendance], (
      column: 1,
      row: 1,
    ));
    await tester.tap(_key('glass-bar-button-today-done'));
    await tester.pumpAndSettle();
    grades = tester.getRect(_key('summary-grades'));
    attendance = tester.getRect(_key('summary-absences'));
    expect(grades.left, greaterThan(row.center.dx));
    expect(attendance.left, moreOrLessEquals(grades.left));
    expect(attendance.top, greaterThan(grades.bottom));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a tapped tile offers its sizes; the lucky number is never '
      'large', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);

    await tester.tap(_key('today-edit-tile-lucky'));
    await tester.pumpAndSettle();
    expect(_key('today-size-sheet'), findsOneWidget);
    expect(_key('tile-size-small'), findsOneWidget);
    expect(_key('tile-size-wide'), findsOneWidget);
    expect(_key('tile-size-large'), findsNothing);
    await tester.tap(_key('tile-size-wide'));
    await tester.pumpAndSettle();
    expect(controller.todayTiles.sizeOf(TodayTile.lucky), TileSize.wide);

    await tester.tap(_key('today-edit-tile-grades'));
    await tester.pumpAndSettle();
    expect(_key('tile-size-large'), findsOneWidget);
    await tester.tap(_key('tile-remove'));
    await tester.pumpAndSettle();
    expect(controller.showsTodayTile(TodayTile.grades), isFalse);
    // Still arranging.
    expect(_key('today-edit-hint'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('the gallery puts back tiles and blocks, last', (tester) async {
    final controller = await _pump(tester);
    await _edit(tester);
    await tester.tap(_key('today-remove-tile-attendance'));
    await tester.pumpAndSettle();

    await tester.tap(_key('today-add'));
    await tester.pumpAndSettle();
    expect(_key('today-gallery'), findsOneWidget);
    expect(_key('today-gallery-tile-attendance'), findsOneWidget);
    expect(_key('today-gallery-tile-grades'), findsNothing);
    // A student's gallery has no parent's blocks.
    expect(_key('today-gallery-block-grades'), findsOneWidget);
    expect(_key('today-gallery-block-meetings'), findsNothing);

    await tester.enterText(_key('today-gallery-search'), 'recent');
    await tester.pumpAndSettle();
    expect(_key('today-gallery-tile-attendance'), findsNothing);
    expect(_key('today-gallery-block-grades'), findsOneWidget);
    await tester.tap(_key('today-gallery-block-grades'));
    await tester.pumpAndSettle();
    expect(controller.todayLayout.blocks.last, (
      block: TodayBlock.grades,
      visible: true,
    ));
    expect(_key('today-edit-block-grades'), findsOneWidget);

    await tester.tap(_key('today-add'));
    await tester.pumpAndSettle();
    await tester.tap(_key('today-gallery-tile-attendance'));
    await tester.pumpAndSettle();
    expect(controller.showsTodayTile(TodayTile.attendance), isTrue);
    expect(_order(controller).last, TodayTile.attendance);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('every edge blinks on one beat, and stays lit for less motion', (
    tester,
  ) async {
    final controller = await _pump(tester, animate: true);
    await _edit(tester, settle: false);
    final fades = [
      for (final rim in find.byType(GlassBlinkRim).evaluate())
        tester.widget<FadeTransition>(
          find
              .descendant(
                of: find.byWidget(rim.widget),
                matching: find.byType(FadeTransition),
              )
              .first,
        ),
    ];
    expect(fades.length, greaterThan(4));
    expect(fades.map((fade) => fade.opacity).toSet(), hasLength(1));
    final before = fades.first.opacity.value;
    await tester.pump(const Duration(milliseconds: 400));
    expect(fades.first.opacity.value, isNot(before));
    await tester.tap(_key('glass-bar-button-today-done'));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_key('today-edit-hint'), findsNothing);
    await _done(tester, controller);

    final still = await _pump(tester);
    await _edit(tester);
    final fade = tester.widget<FadeTransition>(
      find
          .descendant(
            of: find.byType(GlassBlinkRim).first,
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, 1);
    await tester.pump(const Duration(milliseconds: 400));
    expect(fade.opacity.value, 1);
    await _done(tester, still);
  });

  testWidgets('with large text every tile has a row and nothing overflows', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = await _pump(tester);
    await _edit(tester);
    expect(find.text('Free'), findsNothing);
    final grades = tester.getRect(_key('today-edit-tile-grades'));
    final attendance = tester.getRect(_key('today-edit-tile-attendance'));
    expect(attendance.top, greaterThan(grades.bottom));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('in glass the Today row of settings opens Today arranged', (
    tester,
  ) async {
    final controller = await _pump(tester);
    controller.selectTab(9);
    await tester.pumpAndSettle();
    await tester.tap(_key('settings-today-screen'));
    await tester.pumpAndSettle();
    expect(controller.tabIndex, 0);
    expect(_key('today-edit-hint'), findsOneWidget);
    expect(_key('today-layout-sheet'), findsNothing);
    await _done(tester, controller);
  });

  group('on iOS 26', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    /// The views UIKit holds, by identifier.
    final live = <int, String>{};
    final created = <String>[];

    setUp(() {
      live.clear();
      created.clear();
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final arguments = call.arguments as Map;
          final type = arguments['viewType'] as String;
          live[arguments['id'] as int] = type;
          created.add(type);
        } else if (call.method == 'dispose') {
          live.remove(call.arguments as int);
        }
        return null;
      });
    });

    tearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );

    int count(String type) =>
        live.values.where((value) => value == type).length;

    testWidgets('the «−», the corners and Add are UIKit\'s glass, and go '
        'while a tile is carried', (tester) async {
      final controller = await _pump(tester, backend: GlassBackend.uikit);
      final surfaces = count('siberia/glass_surface');
      await _edit(tester);
      expect(count('siberia/glass_shape'), 4);
      // A «−» for each tile and bar, and Add.
      expect(
        count('siberia/glass_surface') - surfaces,
        find.byType(GlassCircleButton).evaluate().length + 1,
      );

      final gesture = await tester.startGesture(
        tester.getCenter(_key('today-edit-tile-messages')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump();
      expect(count('siberia/glass_shape'), 0);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(count('siberia/glass_shape'), 4);

      await _done(tester, controller);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  testWidgets('a tile carried slowly and let go at once lands where it was '
      'let go, not where it passed', (tester) async {
    final controller = await _pump(tester, animate: true);
    await _edit(tester, settle: false);
    for (final tile in const ['messages', 'lucky']) {
      await tester.tap(_key('today-remove-tile-$tile'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    final from = tester.getCenter(_key('today-edit-tile-attendance'));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveBy(const Offset(0, 8));
    await tester.pump(const Duration(milliseconds: 16));
    final to = tester.getCenter(_key('today-free-0-1'));
    for (var i = 1; i <= 30; i++) {
      await gesture.moveTo(Offset.lerp(from, to, i / 30)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(controller.todayTiles.spots[TodayTile.attendance], (
      column: 0,
      row: 1,
    ));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a carried tile shows a row below at once and one more at '
      'the middle of the last, five at most; dropped there, it stays', (
    tester,
  ) async {
    final controller = await _pump(tester);
    await _edit(tester);
    Offset middle(int row) => Offset(
      tester.getCenter(_key('today-edit-tile-grades')).dx,
      tester.getCenter(_key('today-edit-tile-grades')).dy +
          row *
              (tester.getRect(_key('today-edit-tile-lucky')).top -
                  tester.getRect(_key('today-edit-tile-attendance')).top),
    );
    bool shows(int row) => tester.any(_key('today-free-1-$row'));

    final gesture = await tester.startGesture(middle(1));
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.moveBy(const Offset(0, 4));
    await tester.pump();
    // Messages lifted from the second row: the third shows, the fourth not.
    expect([shows(2), shows(3)], [true, false]);
    // The tile's middle is that of its first cell, a little above the
    // finger on a tile taller than a row.
    await gesture.moveTo(middle(2) - const Offset(0, 30));
    await tester.pump();
    expect(shows(3), isFalse);
    await gesture.moveTo(middle(2) + const Offset(0, 24));
    await tester.pump();
    expect(shows(3), isTrue);
    for (final row in [3, 4, 5, 6]) {
      await gesture.moveTo(middle(row) + const Offset(0, 24));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect([shows(4), shows(5)], [true, false]);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.todayTiles.spots[TodayTile.messages], (
      column: 0,
      row: 4,
    ));
    // The rows between stay.
    expect(_key('today-free-0-2'), findsOneWidget);
    expect(_key('today-free-1-3'), findsOneWidget);

    // Back up, the rows below go again.
    final back = await tester.startGesture(
      tester.getCenter(_key('today-edit-tile-messages')),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await back.moveBy(const Offset(0, 4));
    await tester.pump();
    await back.moveTo(middle(1) + const Offset(0, 4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect([shows(2), shows(3)], [true, false]);
    await back.up();
    await tester.pumpAndSettle();
    expect(controller.todayTiles.spots[TodayTile.messages], (
      column: 0,
      row: 1,
    ));
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  group('carried smoothly', () {
    double lift(WidgetTester tester) => tester
        .widget<Transform>(_key('today-lift').first)
        .transform
        .getMaxScaleOnAxis();

    double shown(WidgetTester tester, String key) => tester
        .widget<Opacity>(
          find.ancestor(of: _key(key), matching: find.byType(Opacity)).first,
        )
        .opacity;

    Future<void> frames(WidgetTester tester, int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('a tile rises as it is picked up, not at once', (tester) async {
      final controller = await _pump(tester, animate: true);
      await _edit(tester, settle: false);
      final gesture = await tester.startGesture(
        tester.getCenter(_key('today-edit-tile-grades')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 50));
      final rising = lift(tester);
      expect(rising, greaterThan(1.0));
      expect(rising, lessThan(1.055));
      await frames(tester, 40);
      expect(lift(tester), closeTo(1.06, 0.002));
      await gesture.up();
      await frames(tester, 60);
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    });

    testWidgets('a tile let go flies to its place and settles there; the '
        '«−» comes back after', (tester) async {
      final controller = await _pump(tester, animate: true);
      await _edit(tester, settle: false);
      await frames(tester, 30);
      final gesture = await tester.startGesture(
        tester.getCenter(_key('today-edit-tile-grades')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump();
      // Let go off the middle of the place it takes.
      await gesture.moveTo(
        tester.getCenter(_key('today-edit-tile-lucky')) + const Offset(30, 20),
      );
      await frames(tester, 30);
      expect(_key('today-landing'), findsNothing);
      await gesture.up();
      await tester.pump();
      expect(_key('today-landing'), findsOneWidget);
      expect(_key('today-lifted'), findsNothing);
      expect(shown(tester, 'today-edit-tile-grades'), 0);
      expect(find.byType(GlassCircleButton), findsNothing);

      final path = <Rect>[];
      for (var i = 0; i < 40 && tester.any(_key('today-landing')); i++) {
        path.add(tester.getRect(_key('today-landing')));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_key('today-landing'), findsNothing);
      expect(shown(tester, 'today-edit-tile-grades'), 1);
      final place = tester.getRect(_key('today-edit-tile-grades'));
      expect((path.first.topLeft - place.topLeft).distance, greaterThan(20));
      expect((path.last.topLeft - place.topLeft).distance, lessThan(2));
      for (var i = 1; i < path.length; i++) {
        expect(
          (path[i].topLeft - path[i - 1].topLeft).distance,
          lessThan(20),
          reason: 'frame $i',
        );
      }
      expect(_order(controller).last, TodayTile.grades);
      await frames(tester, 20);
      expect(find.byType(GlassCircleButton), findsWidgets);
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    });

    testWidgets('a tile making way turns back without a jolt', (tester) async {
      final controller = await _pump(tester, animate: true);
      await _edit(tester, settle: false);
      await frames(tester, 30);
      final from = tester.getCenter(_key('today-edit-tile-grades'));
      final across =
          tester.getCenter(_key('today-edit-tile-attendance')).dx - from.dx;
      final left = tester.getRect(_key('today-edit-tile-attendance')).left;
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 4));
      await tester.pump();
      final xs = <double>[];
      Future<void> watch(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          xs.add(tester.getRect(_key('today-edit-tile-attendance')).left);
        }
      }

      await gesture.moveTo(from + Offset(across, 4));
      await watch(7);
      // Back while it is still on its way.
      await gesture.moveTo(from + const Offset(0, 4));
      await watch(30);
      final steps = [for (var i = 1; i < xs.length; i++) xs[i] - xs[i - 1]];
      // It stays where it was the frame its place changes, not showing
      // there first.
      expect(xs.first, left);
      expect(
        steps.firstWhere((step) => step != 0),
        lessThan(0),
        reason: 'it went left first',
      );
      expect(steps.last.abs(), lessThan(1));
      // Its speed changes smoothly: the spring pulls hardest as it turns,
      // some 11 points a frame; a frame standing still on the way would
      // change it by 20, a jump to the other side by 40.
      for (var i = 1; i < steps.length; i++) {
        expect(
          (steps[i] - steps[i - 1]).abs(),
          lessThan(15),
          reason: 'frame $i of $steps',
        );
      }
      await gesture.up();
      await frames(tester, 60);
      expect(_order(controller).first, TodayTile.grades);
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    });

    testWidgets('a cell left keeps its well as it was, and one taken keeps '
        'its well under the tile', (tester) async {
      final controller = await _pump(tester, animate: true);
      await _edit(tester, settle: false);
      await frames(tester, 30);
      expect(_key('today-free-0-1'), findsNothing);
      expect(_key('today-well-0-1'), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(_key('today-edit-tile-messages')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 4));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(_key('today-free-0-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_key('today-free-0-1'), findsOneWidget);
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: _key('today-free-0-1'),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, 1);
      expect(_key('today-well-0-2'), findsOneWidget);
      await gesture.up();
      await frames(tester, 60);
      expect(controller.todayTiles.spots[TodayTile.messages], (
        column: 0,
        row: 2,
      ));
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    });

    testWidgets('a tile takes the next cell only once well into it; with '
        'less motion it lands at once', (tester) async {
      final controller = await _pump(tester);
      await _edit(tester);
      final middle =
          (tester.getRect(_key('today-edit-tile-grades')).right +
              tester.getRect(_key('today-edit-tile-attendance')).left) /
          2;
      Future<void> carry(double past) async {
        final from = tester.getCenter(_key('today-edit-tile-grades'));
        final gesture = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 400));
        await gesture.moveBy(const Offset(0, 4));
        await tester.pump();
        await gesture.moveTo(Offset(middle + past, from.dy + 4));
        await tester.pump();
        await gesture.up();
        await tester.pump();
        expect(_key('today-landing'), findsNothing);
        await tester.pumpAndSettle();
      }

      await carry(10);
      expect(controller.todayTiles.spots[TodayTile.grades], (
        column: 0,
        row: 0,
      ));
      await carry(24);
      expect(controller.todayTiles.spots[TodayTile.grades], (
        column: 1,
        row: 0,
      ));
      expect(tester.takeException(), isNull);
      await _done(tester, controller);
    });
  });
  // Classic and Expressive arrange Today as glass does, drawn flat by
  // Material's rules.
  for (final design in const ['classic', 'expressive']) {
    group('in $design', () {
      testWidgets('held, Today is arranged, with no glass; Done and Back '
          'end it', (tester) async {
        final controller = await _pump(tester, design: design);
        await _edit(tester);

        expect(_key('today-edit-hint'), findsOneWidget);
        expect(_key('today-done'), findsOneWidget);
        expect(_key('sync-button'), findsNothing);
        expect(_key('profile-button'), findsNothing);
        expect(_key('today-edit-block-homework'), findsOneWidget);
        expect(_key('today-edit-tile-lucky'), findsOneWidget);
        expect(_key('today-remove-tile-grades'), findsOneWidget);
        expect(_key('today-remove-block-homework'), findsOneWidget);
        expect(_key('today-resize-grades'), findsOneWidget);
        expect(tester.widget(_key('today-add')), isA<FloatingActionButton>());
        for (final glass in const [
          GlassCircleButton,
          GlassCornerHandle,
          GlassCapsuleButton,
          GlassBlinkRim,
          GlassBlinkScope,
          GlassPanel,
          BackdropFilter,
        ]) {
          expect(find.byType(glass), findsNothing, reason: '$glass');
        }
        // A «−» answers in 48 points, as Material asks.
        expect(
          tester.getSize(_key('today-remove-tile-grades')),
          const Size(48, 48),
        );

        await tester.tap(_key('today-done'));
        await tester.pumpAndSettle();
        expect(_key('today-edit-hint'), findsNothing);
        expect(_key('sync-button'), findsOneWidget);

        await _edit(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_key('today-edit-hint'), findsNothing);
        expect(_key('summary-grades'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('«−» takes a tile and a block away; the wells and bars '
          'have the corners of the design', (tester) async {
        final controller = await _pump(tester, design: design);
        await _edit(tester);
        await tester.tap(_key('today-remove-tile-messages'));
        await tester.pumpAndSettle();
        expect(controller.showsTodayTile(TodayTile.messages), isFalse);
        await tester.tap(_key('today-remove-block-homework'));
        await tester.pumpAndSettle();
        expect(controller.todayLayout.shows(TodayBlock.homework), isFalse);

        BorderRadiusGeometry? corner(String key) =>
            (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: _key(key),
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration)
                .borderRadius;
        final radius = BorderRadius.circular(design == 'classic' ? 14 : 28);
        expect(corner('today-free-0-1'), radius);
        expect(corner('today-edit-block-events'), radius);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('a tile and a bar carried to other places stay there', (
        tester,
      ) async {
        final controller = await _pump(tester, design: design);
        await _edit(tester);

        var gesture = await tester.startGesture(
          tester.getCenter(_key('today-edit-tile-grades')),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await gesture.moveBy(const Offset(0, 8));
        await tester.pump();
        expect(_key('today-lifted'), findsOneWidget);
        expect(_key('today-remove-tile-grades'), findsNothing);
        await gesture.moveTo(tester.getCenter(_key('today-edit-tile-lucky')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_order(controller).last, TodayTile.grades);

        List<TodayBlock> shown() => controller.todayLayout.visible.toList();
        gesture = await tester.startGesture(
          tester.getCenter(_key('today-edit-block-homework')),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await gesture.moveBy(const Offset(0, 8));
        await tester.pump();
        await gesture.moveTo(
          tester.getCenter(_key('today-edit-block-events')) +
              const Offset(0, 20),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          shown().indexOf(TodayBlock.homework),
          greaterThan(shown().indexOf(TodayBlock.events)),
        );
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('the corner pulled out makes a tile wide, and says so', (
        tester,
      ) async {
        final controller = await _pump(tester, design: design);
        await _edit(tester);
        final gesture = await tester.startGesture(
          tester.getCenter(_key('today-resize-grades')),
        );
        await tester.pump();
        for (var step = 0; step < 6; step++) {
          await gesture.moveBy(const Offset(25, 0));
          await tester.pump();
        }
        expect(_key('today-stretching'), findsOneWidget);
        expect(
          find.descendant(
            of: _key('today-size-chip'),
            matching: find.text('Wide'),
          ),
          findsOneWidget,
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(controller.todayTiles.sizeOf(TodayTile.grades), TileSize.wide);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('the gallery puts back a tile and a block', (tester) async {
        final controller = await _pump(tester, design: design);
        await _edit(tester);
        await tester.tap(_key('today-remove-tile-attendance'));
        await tester.pumpAndSettle();
        await tester.tap(_key('today-add'));
        await tester.pumpAndSettle();
        expect(_key('today-gallery'), findsOneWidget);
        await tester.tap(_key('today-gallery-block-grades'));
        await tester.pumpAndSettle();
        expect(_key('today-edit-block-grades'), findsOneWidget);
        await tester.tap(_key('today-add'));
        await tester.pumpAndSettle();
        await tester.tap(_key('today-gallery-tile-attendance'));
        await tester.pumpAndSettle();
        expect(controller.showsTodayTile(TodayTile.attendance), isTrue);
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });

      testWidgets('the Today row of settings opens Today arranged on a '
          'phone, and the sheet on a wide screen', (tester) async {
        final controller = await _pump(tester, design: design);
        controller.selectTab(9);
        await tester.pumpAndSettle();
        await tester.tap(_key('settings-today-screen'));
        await tester.pumpAndSettle();
        expect(controller.tabIndex, 0);
        expect(_key('today-edit-hint'), findsOneWidget);
        expect(_key('today-layout-sheet'), findsNothing);

        await tester.tap(_key('today-done'));
        await tester.pumpAndSettle();
        tester.view.physicalSize = const Size(1000, 2400);
        controller.selectTab(9);
        await tester.pumpAndSettle();
        await tester.tap(_key('settings-today-screen'));
        await tester.pumpAndSettle();
        expect(_key('today-layout-sheet'), findsOneWidget);
        expect(_key('today-edit-hint'), findsNothing);
        await _done(tester, controller);
      });

      testWidgets('with large text on a narrow phone nothing overflows and '
          'Add keeps to the screen', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = await _pump(tester, design: design);
        tester.view.physicalSize = const Size(320, 2400);
        await tester.pumpAndSettle();
        await _edit(tester);
        expect(_key('today-edit-hint'), findsOneWidget);
        final add = tester.getRect(_key('today-add'));
        expect(add.left, greaterThanOrEqualTo(0));
        expect(add.right, lessThanOrEqualTo(320));
        expect(tester.takeException(), isNull);
        await _done(tester, controller);
      });
    });
  }
}
