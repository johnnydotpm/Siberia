import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/theme/wallpaper_colors.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

// Today on the real fonts, in each design, on a narrow phone and with
// large text, as it shows and as it is arranged: no word breaks in the
// middle, as the test font's wide squares cannot show.

/// Roboto, the phone's own font in Classic and in Russian, from Flutter's
/// cache beside the test runner.
final _materialFonts =
    '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
    '/material_fonts/';

Future<void> _font(String family, List<Future<ByteData>> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(file);
  }
  await loader.load();
}

Future<ByteData> _file(String path) async =>
    ByteData.sublistView(await File(path).readAsBytes());

/// The texts on screen broken between two letters or digits, with where.
List<String> _brokenWords(WidgetTester tester) {
  final letter = RegExp(r'[\p{L}\p{N}]', unicode: true);
  final broken = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    double top(int offset) =>
        paragraph.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy;
    var previous = top(0);
    for (var offset = 1; offset < text.length; offset++) {
      final now = top(offset);
      if (now > previous + 1 &&
          letter.hasMatch(text[offset - 1]) &&
          letter.hasMatch(text[offset])) {
        broken.add(
          '${text.substring(0, offset)}|${text.substring(offset)}'.replaceAll(
            '\n',
            ' ',
          ),
        );
      }
      previous = now;
    }
  }
  return broken;
}

void main() {
  final fonts = '${_materialFonts}Roboto-Regular.ttf';
  final haveRoboto = File(fonts).existsSync();

  setUpAll(() async {
    if (!haveRoboto) return;
    await _font('Roboto', [
      for (final weight in const ['Regular', 'Medium', 'Bold'])
        _file('${_materialFonts}Roboto-$weight.ttf'),
    ]);
    await _font('Inter', [rootBundle.load('assets/fonts/InterVariable.ttf')]);
    await _font('Google Sans Flex', [
      rootBundle.load('assets/fonts/GoogleSansFlex.ttf'),
    ]);
  });

  testWidgets(
    'Today keeps every word whole on a narrow phone and with large text',
    (tester) async {
      final broken = <String>{};
      for (final design in const ['glass', 'classic', 'expressive']) {
        for (final locale in const ['de', 'pl', 'ru']) {
          SharedPreferences.setMockInitialValues({
            'app_design_v1': design,
            'app_locale_v1': locale,
            'auto_sync_on_open_v1': false,
            'onboarding_done_v1': true,
          });
          WallpaperColors.ask = () async => null;
          GlassPlatform.debugSetBackend(
            design == 'glass' ? GlassBackend.rendered : GlassBackend.none,
          );
          final controller = AppController(
            AppRepository(),
            updatesEnabled: false,
          );
          await controller.bootstrap();
          controller.startDemo();
          for (final (width, scale) in const [(320.0, 1.0), (412.0, 2.0)]) {
            tester.view.physicalSize = Size(width, 6000);
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpWidget(SyberiaApp(controller: controller));
            for (var frame = 0; frame < 20; frame++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(tester.takeException(), isNull);
            broken.addAll([
              for (final text in _brokenWords(tester))
                '$design $locale $width×$scale: $text',
            ]);
            // And Today being arranged.
            await tester.longPress(
              find.byKey(const ValueKey('summary-grades')),
            );
            for (var frame = 0; frame < 10; frame++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(
              find.byKey(const ValueKey('today-edit-hint')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            broken.addAll([
              for (final text in _brokenWords(tester))
                '$design $locale $width×$scale arranged: $text',
            ]);
            await tester.binding.handlePopRoute();
            await tester.pump(const Duration(milliseconds: 500));
          }
          await tester.pumpWidget(const SizedBox.shrink());
          controller.dispose();
        }
      }
      GlassPlatform.debugSetBackend(GlassBackend.none);
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      expect(broken, isEmpty, reason: broken.join('\n'));
    },
    skip: !haveRoboto,
  );
}
