import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syberia/src/ui/glass/glass_material.dart';
import 'package:syberia/src/ui/glass/glass_motion.dart';
import 'package:syberia/src/ui/glass/glass_plate.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

/// The drawn glass for those who asked for less transparency, more
/// contrast or less motion.
void main() {
  /// A piece of glass in the middle of a blue page, and the colour in its
  /// middle.
  Future<Color> glass(
    WidgetTester tester,
    GlassLook look, {
    bool solid = false,
  }) async {
    final screen = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: screen,
          child: GlassStyle(
            enabled: true,
            solid: solid,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF2446A8)),
                Center(
                  child: SizedBox.square(
                    dimension: 80,
                    child: GlassPlate(
                      look: look,
                      shape: const RoundedRectangleBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    late Color middle;
    await tester.runAsync(() async {
      final boundary =
          screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = (await image.toByteData())!;
      final at = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
      middle = Color.fromARGB(
        255,
        bytes.getUint8(at),
        bytes.getUint8(at + 1),
        bytes.getUint8(at + 2),
      );
      image.dispose();
    });
    return middle;
  }

  testWidgets('with less transparency the glass is solid and reads nothing '
      'of the page', (tester) async {
    final look = GlassMaterial.chrome(Brightness.light);
    final seen = await glass(tester, look, solid: true);
    expect(find.byType(BackdropFilter), findsNothing);
    final page = ThemeData().scaffoldBackgroundColor;
    final expected = look.densified(GlassStyle.defaultDensity).over(page);
    expect(((seen.r - expected.r) * 255).abs(), lessThanOrEqualTo(2));
    expect(((seen.b - expected.b) * 255).abs(), lessThanOrEqualTo(2));
  });

  testWidgets('with more contrast the glass is solid white with a clear line, '
      'and reads nothing of the page', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(highContrast: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final look = GlassMaterial.panel(Brightness.light);
    expect(await glass(tester, look), const Color(0xFFFFFFFF));
    expect(find.byType(BackdropFilter), findsNothing);
    final contrasted = look.contrasted(Brightness.light);
    expect(contrasted.rim.color.a, greaterThan(0.5));
    expect(contrasted.bend, 0);
  });

  testWidgets('with less motion the springs are on their targets at once, '
      'and a press does not swell the glass', (tester) async {
    double? press, settle;
    Widget springs(double target) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Column(
          children: [
            GlassSpring(
              target: target,
              spring: GlassSprings.press,
              builder: (context, value, _, _) {
                press = value;
                return const SizedBox.shrink();
              },
            ),
            GlassSpring(
              target: target,
              spring: GlassSprings.settle,
              builder: (context, value, _, _) {
                settle = value;
                return const SizedBox.shrink();
              },
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(springs(0));
    await tester.pumpWidget(springs(1));
    expect(settle, 1);
    expect(press, 0);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
