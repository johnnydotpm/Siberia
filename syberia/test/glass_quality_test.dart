import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app_build_info.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/ui/glass/glass_material.dart';
import 'package:syberia/src/ui/glass/glass_plate.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';
import 'package:syberia/src/ui/glass/glass_quality.dart';

const _budget = Duration(milliseconds: 16);

/// [count] frames, [late] of them over the budget.
List<Duration> _frames(int count, {int late = 0}) => [
  for (var index = 0; index < count; index++)
    index < late
        ? const Duration(milliseconds: 30)
        : const Duration(milliseconds: 8),
];

void main() {
  test('the glass goes down only when the phone keeps falling behind', () {
    final judge = GlassQualityJudge(window: 100);
    expect(judge.add(_frames(1000), _budget), isFalse);
    // A bad window alone is not enough.
    expect(judge.add(_frames(100, late: 40), _budget), isFalse);
    // Nor two bad ones with a good one between them.
    expect(judge.add(_frames(100, late: 10), _budget), isFalse);
    expect(judge.add(_frames(100, late: 40), _budget), isFalse);
    // Two in a row are.
    expect(judge.add(_frames(100, late: 30), _budget), isTrue);
    // And then it counts afresh.
    expect(judge.add(_frames(100, late: 40), _budget), isFalse);
  });

  test('a window counts once it is full, wherever the frames come in', () {
    final judge = GlassQualityJudge(window: 100);
    expect(judge.add(_frames(150, late: 150), _budget), isFalse);
    expect(judge.add(_frames(49, late: 49), _budget), isFalse);
    expect(judge.add(_frames(1, late: 1), _budget), isTrue);
  });

  test('the tiers go down one at a time and stop at the veil', () {
    expect(GlassTier.full.lower, GlassTier.light);
    expect(GlassTier.light.lower, GlassTier.veil);
    expect(GlassTier.veil.lower, GlassTier.veil);
  });

  test('a new build of the app starts with all of the glass again', () async {
    SharedPreferences.setMockInitialValues({
      'glass_tier_v1': 'light',
      'glass_tier_build_v1': '${AppBuildInfo.version}-older',
    });
    final repository = AppRepository();
    expect(await repository.loadGlassTier(), isNull);
    await repository.saveGlassTier('veil');
    expect(await repository.loadGlassTier(), 'veil');
  });

  testWidgets('a lighter tier drops the lens and blurs less; the veil reads '
      'nothing of the page', (tester) async {
    double? blurOf(GlassTier tier) {
      final filter = tester
          .widget<BackdropFilter>(find.byType(BackdropFilter))
          .filter
          .toString();
      return double.parse(
        RegExp(r'blur\(([\d.]+)').firstMatch(filter)!.group(1)!,
      );
    }

    Future<void> pump(GlassTier tier) => tester.pumpWidget(
      MaterialApp(
        home: GlassStyle(
          enabled: true,
          tier: tier,
          child: Center(
            child: SizedBox.square(
              dimension: 80,
              child: GlassPlate(
                look: GlassMaterial.panel(Brightness.light),
                shape: const RoundedRectangleBorder(),
              ),
            ),
          ),
        ),
      ),
    );
    await pump(GlassTier.full);
    final full = blurOf(GlassTier.full)!;
    await pump(GlassTier.light);
    expect(blurOf(GlassTier.light), lessThan(full));
    await pump(GlassTier.veil);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
