import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/data/demo_data.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Everything a screen reader can press says what it is, on every page of
  // the phone and in every design.
  for (final design in AppDesign.values) {
    testWidgets('every control on every page has a label: ${design.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'app_design_v1': design.name,
        'onboarding_done_v1': true,
      });
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final controller = AppController(_Repository(), updatesEnabled: false);
      await controller.bootstrap();
      await tester.pumpWidget(SyberiaApp(controller: controller));
      await tester.pumpAndSettle();
      // Today, the timetable, grades, events, homework, messages,
      // attendance, announcements, notices and settings.
      for (var page = 0; page <= 9; page++) {
        controller.selectTab(page);
        await tester.pumpAndSettle();
        await expectLater(
          tester,
          meetsGuideline(labeledTapTargetGuideline),
          reason: 'page $page',
        );
      }
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  }
}

class _Repository extends AppRepository {
  final demo = DemoData();

  @override
  Future<AppSnapshot> load() async => demo.snapshot;

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => demo.timetableWeek(day);
}
