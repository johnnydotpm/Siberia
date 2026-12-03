import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glass_lens.dart';
import 'glass_material.dart';
import 'glass_platform.dart';

/// Makes the glass below come up out of the page as [reveal] runs from 0
/// to 1, the way a glass panel appears, with what lies on it fading in.
///
/// A fade over the glass would not do: a filter over the page has no page
/// to read inside a layer that is being faded, so the glass would show
/// nothing while it came in. What lies beside the glass rather than on it
/// goes in a [GlassRevealFade].
class GlassReveal extends InheritedNotifier<Animation<double>> {
  const GlassReveal({
    required Animation<double> reveal,
    required super.child,
    super.key,
  }) : super(notifier: reveal);

  /// How far the glass under [context] has come in, or null when nothing
  /// above it brings it in.
  static double? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<GlassReveal>()
      ?.notifier
      ?.value
      .clamp(0.0, 1.0);
}

/// What goes with revealing glass but is not glass itself: it fades in as
/// the glass comes in. Glass within it is in at once, so it does not fade
/// twice.
class GlassRevealFade extends StatelessWidget {
  const GlassRevealFade({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: GlassReveal.maybeOf(context) ?? 1,
    child: GlassReveal(reveal: kAlwaysCompleteAnimation, child: child),
  );
}

/// A piece of glass in the given [shape], with [child] on it.
///
/// It is made of what Flutter has on every renderer: a filter over the page
/// behind it, a hairline along its edge and a shadow around it. Where the
/// renderer can also bend the page, the rim of the glass is a lens, bent in
/// the same reading of the page. Several plates under one [BackdropGroup]
/// that do not overlap and have no lens read the page in a single pass.
class GlassPlate extends StatelessWidget {
  const GlassPlate({
    required this.look,
    required this.shape,
    this.child,
    this.over,
    super.key,
  });

  final GlassLook look;
  final ShapeBorder shape;
  final Widget? child;

  /// The colour the glass stands on, where that is all one colour, as a
  /// tile's card under its buttons. Given, the glass is painted the colour
  /// it would show there and reads nothing of the page.
  final Color? over;

  @override
  Widget build(BuildContext context) {
    // Glass on its way in comes up out of the page.
    final shown = GlassReveal.maybeOf(context);
    var look = (shown == null ? this.look : this.look.faded(shown)).densified(
      GlassStyle.densityOf(context),
    );
    final over = this.over;
    if (MediaQuery.maybeHighContrastOf(context) ?? false) {
      look = look.contrasted(Theme.of(context).brightness);
    } else if (GlassStyle.solidOf(context)) {
      look = look.solidified(over ?? Theme.of(context).scaffoldBackgroundColor);
    } else if (GlassStyle.tierOf(context) == GlassTier.light) {
      look = look.lightened();
    }
    if (over != null && look.veil == null) {
      look = GlassLook.veiled(
        look.over(over),
        rim: look.rim,
        shadows: look.shadows,
        visibility: look.visibility,
      );
    }
    final direction = Directionality.maybeOf(context);
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    // Shadows faded to nothing, as on a selection at rest, are not drawn.
    final shadows = [
      for (final shadow in look.shadows)
        if (shadow.color.a > 0) shadow,
    ];
    Widget content = child ?? const SizedBox.expand();
    // What lies on it fades in with it.
    if (shown != null) content = GlassRevealFade(child: content);
    final veil = look.veil;
    final bends = look.bend > 0 && GlassLens.available;
    final corner = _lensCorner(shape, direction);
    GlassEdgeLens lens({GlassLook? under, Widget? child}) => GlassEdgeLens(
      radius: corner.radius,
      power: corner.power,
      band: look.bend,
      fold: look.fold * look.visibility,
      disperse: look.disperse * look.visibility,
      straight: look.straight,
      under: under,
      child: child,
    );
    final Widget glass;
    if (veil != null) {
      // Glass that is plain paint has nothing below it to bend, so its lens
      // goes over what lies on it.
      final filled = ColoredBox(color: veil, child: content);
      glass = !bends
          ? filled
          : Stack(
              fit: StackFit.passthrough,
              children: [
                filled,
                Positioned.fill(child: lens()),
              ],
            );
    } else if (bends) {
      // The lens bends the page in the glass's own reading of it, and
      // nothing that lies on the glass.
      glass = lens(under: look, child: content);
    } else {
      glass = BackdropFilter.grouped(filter: look.filter, child: content);
    }
    // Glass on its way in changes from frame to frame: nothing to keep.
    final keep = look.visibility >= 1;
    return CustomPaint(
      painter: shadows.isEmpty
          ? null
          : _ShadowPainter(shape, shadows, direction, ratio, keep: keep),
      foregroundPainter: look.rim.color.a == 0
          ? null
          : _RimPainter(shape, look.rim, direction, ratio, keep: keep),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape, textDirection: direction),
        child: glass,
      ),
    );
  }
}

/// The radius of [shape]'s corners. A stadium, like any shape that does not
/// say, is as round as its size allows.
/// The corners of [shape] as the lens sees them: an Lp circle of [radius]
/// with Lp norm [power]. A rounded rectangle has circles. Flutter's
/// superellipse matches, to under a point, an L3 circle 1.42 times its
/// radius, with the same point halfway round: measured off its outline in
/// Flutter 3.47.
({double radius, double power}) _lensCorner(
  ShapeBorder shape,
  TextDirection? direction,
) => switch (shape) {
  RoundedSuperellipseBorder() => (
    radius: _cornerRadius(shape, direction) * 1.42,
    power: 3,
  ),
  _ => (radius: _cornerRadius(shape, direction), power: 2),
};

double _cornerRadius(ShapeBorder shape, TextDirection? direction) {
  final corners = switch (shape) {
    RoundedRectangleBorder(:final borderRadius) => borderRadius,
    RoundedSuperellipseBorder(:final borderRadius) => borderRadius,
    _ => null,
  };
  return corners?.resolve(direction).topLeft.x ?? double.infinity;
}

/// Rims and shadows drawn once and kept as pixels.
///
/// Impeller draws every frame afresh, the parts of the screen that did not
/// change too. A stroke or a shape under a blur costs it a pass of its own
/// each time: a few for every rim and shadow, over the page as it scrolls.
/// The same pixels kept in an image cost one plain draw. An image is kept
/// for each shape, size and look, so a glass that changes size, as under a
/// finger, draws anew while it moves.
abstract final class _Baked {
  static final _images = <Object, ui.Image>{};

  /// Enough for every glass on a screen and the next one.
  static const _capacity = 24;

  /// Larger than this, a glass draws its rim and shadow as before.
  static const _maxPixels = 3000000;

  /// How often an image has been drawn, for tests.
  static int debugBaked = 0;

  /// The image [draw] makes for [key], [width] by [height] pixels, or null
  /// when it would be too large.
  static ui.Image? image(
    Object key,
    int width,
    int height,
    void Function(Canvas canvas) draw,
  ) {
    if (width <= 0 || height <= 0 || width * height > _maxPixels) return null;
    // Most recently used last.
    final kept = _images.remove(key);
    if (kept != null) return _images[key] = kept;
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    _images[key] = image;
    debugBaked++;
    while (_images.length > _capacity) {
      // A picture that still shows it keeps its own hold on it.
      _images.remove(_images.keys.first)!.dispose();
    }
    return image;
  }

  /// Draws [image], made at [ratio] pixels to a point, over [area].
  static void paint(
    Canvas canvas,
    ui.Image image,
    double ratio,
    Rect area, {
    BlendMode blendMode = BlendMode.srcOver,
  }) => canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    Rect.fromLTWH(
      area.left,
      area.top,
      image.width / ratio,
      image.height / ratio,
    ),
    Paint()
      ..blendMode = blendMode
      ..filterQuality = FilterQuality.low,
  );
}

/// The image of a glass's rim or shadow, kept by GlassPlate. Exposed for
/// tests: how many have been drawn so far.
@visibleForTesting
int get debugGlassImagesBaked => _Baked.debugBaked;

/// The hairline iOS 26 draws at the edge of its glass: strongest at the very
/// edge and gone a point further in. On its way to iOS 27's, a dark line
/// goes under it, laid over the glass rather than added to it.
class _RimPainter extends CustomPainter {
  const _RimPainter(
    this.shape,
    this.rim,
    this.direction,
    this.ratio, {
    required this.keep,
  });

  final ShapeBorder shape;
  final GlassRim rim;
  final TextDirection? direction;

  /// Pixels to a point on this screen, for the kept image.
  final double ratio;

  /// Whether the rim is kept as an image; not while the glass fades in.
  final bool keep;

  @override
  void paint(Canvas canvas, Size size) {
    if (rim.shade.a > 0) _paint(canvas, size, dark: true);
    _paint(canvas, size, dark: false);
  }

  void _paint(Canvas canvas, Size size, {required bool dark}) {
    final width = (size.width * ratio).ceil();
    final height = (size.height * ratio).ceil();
    final image = !keep
        ? null
        : _Baked.image(
            ('rim', shape, rim, direction, size, ratio, dark),
            width,
            height,
            (canvas) {
              canvas.scale(ratio);
              _draw(canvas, size, dark: dark);
            },
          );
    if (image == null) {
      _draw(canvas, size, dark: dark);
      return;
    }
    // Drawn in the rim's own way, as each stroke was: light is added, the
    // dark line laid over.
    _Baked.paint(
      canvas,
      image,
      ratio,
      Offset.zero & size,
      blendMode: dark ? BlendMode.srcOver : rim.blendMode,
    );
  }

  void _draw(Canvas canvas, Size size, {required bool dark}) {
    final bounds = Offset.zero & size;
    final outline = shape.getOuterPath(bounds, textDirection: direction);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..blendMode = dark ? BlendMode.srcOver : rim.blendMode
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, rim.softness);
    canvas
      ..save()
      // Only the inner half of the stroke is part of the glass.
      ..clipPath(outline);
    if (dark) {
      // Strongest where the edge runs along the light.
      _paintLit(
        canvas,
        bounds,
        outline,
        stroke,
        rim.shade,
        rim.light + math.pi / 2,
      );
    } else if (rim.lit) {
      _paintLit(canvas, bounds, outline, stroke, rim.shown, rim.light);
    } else {
      canvas.drawPath(outline, stroke..color = rim.color);
    }
    canvas.restore();
  }

  /// The light goes the way of [angle], in radians clockwise from the
  /// right. How much of it an edge throws back depends on the way the edge
  /// faces, which at a corner is the way from the corner's centre: so
  /// across each corner the strength runs evenly from full where the edge
  /// faces the light, through nothing where it lies along it, to full
  /// again. The top and the bottom face up and down, the sides to the left
  /// and the right.
  void _paintLit(
    Canvas canvas,
    Rect bounds,
    Path outline,
    Paint stroke,
    Color full,
    double angle,
  ) {
    final radius = math.min(
      _cornerRadius(shape, direction),
      bounds.shortestSide / 2,
    );
    final toward = Offset(math.cos(angle), math.sin(angle));
    final none = full.withValues(alpha: 0);
    final corners = [
      for (final bottom in [false, true])
        for (final right in [false, true])
          Rect.fromLTWH(
            right ? bounds.right - radius : bounds.left,
            bottom ? bounds.bottom - radius : bounds.top,
            radius,
            radius,
          ),
    ];
    final centers = [
      corners[0].bottomRight,
      corners[1].bottomLeft,
      corners[2].topRight,
      corners[3].topLeft,
    ];
    canvas.save();
    for (final corner in corners) {
      canvas.clipRect(corner, clipOp: ui.ClipOp.difference);
    }
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          bounds.left + radius,
          bounds.top,
          bounds.right - radius,
          bounds.bottom,
        ),
      )
      ..drawPath(
        outline,
        stroke..color = full.withValues(alpha: full.a * toward.dy.abs()),
      )
      ..restore()
      ..clipRect(
        Rect.fromLTRB(
          bounds.left,
          bounds.top + radius,
          bounds.right,
          bounds.bottom - radius,
        ),
      )
      ..drawPath(
        outline,
        stroke..color = full.withValues(alpha: full.a * toward.dx.abs()),
      )
      ..restore();
    final reach = toward * radius;
    stroke.color = const Color(0xFF000000);
    for (final (index, corner) in corners.indexed) {
      canvas
        ..save()
        ..clipRect(corner)
        ..drawPath(
          outline,
          stroke
            ..shader = ui.Gradient.linear(
              centers[index] - reach,
              centers[index] + reach,
              [full, none, full],
              const [0, 0.5, 1],
            ),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.rim != rim ||
      oldDelegate.direction != direction ||
      oldDelegate.ratio != ratio ||
      oldDelegate.keep != keep;
}

/// Shadows around the glass and none under it, where they would show
/// through.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(
    this.shape,
    this.shadows,
    this.direction,
    this.ratio, {
    required this.keep,
  });

  final ShapeBorder shape;
  final List<BoxShadow> shadows;
  final TextDirection? direction;

  /// Pixels to a point on this screen, for the kept image.
  final double ratio;

  /// Whether the shadow is kept as an image; not while the glass fades in.
  final bool keep;

  @override
  void paint(Canvas canvas, Size size) {
    var reach = 0.0;
    for (final shadow in shadows) {
      final extent =
          shadow.blurRadius * 2 + shadow.spreadRadius + shadow.offset.distance;
      if (extent > reach) reach = extent;
    }
    final area = (Offset.zero & size).inflate(reach);
    // A soft shadow keeps its look at fewer pixels, where a large glass
    // would take too many.
    var scale = ratio;
    while (scale > 1 &&
        area.width * area.height * scale * scale > _Baked._maxPixels) {
      scale -= 1;
    }
    final image = !keep
        ? null
        : _Baked.image(
            ('shadow', shape, shadows.join('|'), direction, size, scale),
            (area.width * scale).ceil(),
            (area.height * scale).ceil(),
            (canvas) {
              canvas
                ..scale(scale)
                ..translate(reach, reach);
              _draw(canvas, size, reach);
            },
          );
    if (image == null) {
      _draw(canvas, size, reach);
      return;
    }
    _Baked.paint(canvas, image, scale, area);
  }

  void _draw(Canvas canvas, Size size, double reach) {
    final bounds = Offset.zero & size;
    final outline = shape.getOuterPath(bounds, textDirection: direction);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(bounds.inflate(reach))
          ..addPath(outline, Offset.zero),
      );
    for (final shadow in shadows) {
      canvas.drawPath(
        shape.getOuterPath(
          bounds.inflate(shadow.spreadRadius).shift(shadow.offset),
          textDirection: direction,
        ),
        shadow.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.direction != direction ||
      oldDelegate.ratio != ratio ||
      oldDelegate.keep != keep ||
      !_same(oldDelegate.shadows, shadows);

  static bool _same(List<BoxShadow> a, List<BoxShadow> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}
