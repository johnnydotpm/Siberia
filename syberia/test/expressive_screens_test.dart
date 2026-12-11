import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/theme/app_symbols.dart';
import 'package:syberia/src/theme/expressive_tokens.dart';
import 'package:syberia/src/theme/wallpaper_colors.dart';
import 'package:syberia/src/ui/expressive/expressive.dart';

import 'support/profile_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WallpaperColors.ask = () async => null;
  });

  /// The app with a lesson on now (the second, 28 minutes in) and grades,
  /// in [design]. The wavy bar keeps moving, so frames are pumped by time.
  Future<AppController> pumpApp(
    WidgetTester tester, {
    AppDesign design = AppDesign.expressive,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _Repository();
    await repository.saveDesign(design);
    final controller = AppController(repository, updatesEnabled: false);
    await controller.bootstrap();
    await tester.pumpWidget(SyberiaApp(controller: controller));
    await settle(tester);
    return controller;
  }

  testWidgets('Today opens with a large title and the lesson on now', (
    tester,
  ) async {
    // Late in the evening the next lesson, 27 minutes on, is tomorrow's and
    // Today shows no next one; skip then rather than fail.
    if (DateTime.now().hour == 23) return;
    await pumpApp(tester);
    final page = find.byType(ExpressiveLargeTitle);
    expect(page, findsOneWidget);
    expect(tester.widget<ExpressiveLargeTitle>(page).text, 'Today');
    // The bar's own title waits until the large one has scrolled away.
    final barTitle = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(barTitle).opacity, 0);

    // The lesson card is laid out as in the other designs, drawn by
    // Expressive's rules: rounder, the lesson on as a wave, the next one's
    // dot a cookie.
    final card = find.byKey(const ValueKey('today-now-card'));
    final shape =
        tester.widget<Material>(card).shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(Corners.extraLarge));
    expect(
      find.descendant(
        of: find.descendant(
          of: card,
          matching: find.byKey(const ValueKey('today-now-progress')),
        ),
        matching: find.byType(WavyProgressIndicator),
      ),
      findsOneWidget,
    );
    final dot = find.descendant(
      of: find.byKey(const ValueKey('today-now-next')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is ShapeDecoration &&
            (widget.decoration as ShapeDecoration).shape ==
                ExpressiveShapes.cookie4,
      ),
    );
    expect(dot, findsOneWidget);

    // The figures are tiles of their own.
    for (final key in const [
      'summary-grades',
      'summary-absences',
      'summary-messages',
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(Material),
        ),
        findsWidgets,
      );
    }
  });

  testWidgets('the bar takes the title once it scrolls away', (tester) async {
    final controller = await pumpApp(tester);
    // Settings are long enough to scroll.
    controller.selectTab(9);
    await settle(tester);
    final barTitle = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(barTitle).opacity, 0);
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await settle(tester);
    expect(tester.widget<AnimatedOpacity>(barTitle).opacity, 1);
  });

  testWidgets('icons are Material Symbols, filled where chosen', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byIcon(AppSymbols.sync), findsWidgets);
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
    expect(find.byIcon(AppSymbols.menu), findsOneWidget);
  });

  testWidgets('the timetable strip is a connected group with the wave', (
    tester,
  ) async {
    // Just after midnight the lesson on now starts at midnight and overlaps
    // the next one; side by side they leave no room for the bar. Skip near
    // midnight rather than fail.
    final now = DateTime.now();
    if (now.hour < 1 || now.hour == 23) return;
    final controller = await pumpApp(tester);
    controller.selectTab(1);
    await settle(tester);
    expect(find.byType(ExpressiveLargeTitle), findsNothing);
    // Every day of the strip is a button of a connected group: its corners
    // are given by start and end, the outer ones fully round.
    final days = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('timetable-day-'),
    );
    expect(days, findsWidgets);
    final first = tester.widget<Material>(
      find.descendant(of: days.first, matching: find.byType(Material)).first,
    );
    final radius =
        (first.shape! as RoundedRectangleBorder).borderRadius
            as BorderRadiusDirectional;
    expect(radius.topStart, const Radius.circular(29));
    expect(find.byType(WavyProgressIndicator), findsWidgets);
  });

  testWidgets('grades: the average on a soft burst, semesters a group', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    controller.selectTab(2);
    await settle(tester);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ShapeBadge && widget.shape == ExpressiveShapes.softBurst,
      ),
      findsOneWidget,
    );
    expect(find.byType(SegmentedGroup<int>), findsOneWidget);
    expect(find.byType(SegmentedButton<int>), findsNothing);
  });

  testWidgets('the classic design keeps its own look', (tester) async {
    await pumpApp(tester, design: AppDesign.classic);
    expect(find.byType(ExpressiveLargeTitle), findsNothing);
    expect(find.byType(WavyProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.sync_rounded), findsWidgets);
    expect(find.byIcon(AppSymbols.sync), findsNothing);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

class _Repository extends AppRepository {
  @override
  Future<AppSnapshot> load() async {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final base = studentSnapshot('s1', 'a');
    // The lesson on now stays today's, also just after midnight: it starts
    // no earlier than the day does.
    Lesson lesson(String id, String subject, int start, int number) {
      var from = now.add(Duration(minutes: start));
      if (start < 0 && start > -45 && from.isBefore(midnight)) from = midnight;
      return Lesson(
        id: id,
        subject: subject,
        teacher: 'Nauczyciel Testowy',
        room: '12',
        start: from,
        end: from.add(const Duration(minutes: 45)),
        lessonNumber: number,
      );
    }

    return AppSnapshot(
      profile: base.profile,
      lessons: [
        lesson('l1', 'Język polski', -83, 1),
        lesson('l2', 'Matematyka', -28, 2),
        lesson('l3', 'Fizyka', 27, 3),
      ],
      grades: base.grades,
      events: const [],
      messages: const [],
      attendance: const [],
      announcements: const [],
      notices: const [],
      lastSync: now,
    );
  }

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}
