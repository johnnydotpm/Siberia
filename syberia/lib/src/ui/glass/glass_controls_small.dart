import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_material.dart';
import 'glass_motion.dart';
import 'glass_plate.dart';
import 'glass_platform.dart';
import 'native_glass_surface.dart';
import 'native_view_link.dart';

/// Swells under a finger, as glass buttons do on iOS 26.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.growth, required this.child});

  /// How much larger the glass gets at the bottom of the press.
  final double growth;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _press(true),
    onPointerUp: (_) => _press(false),
    onPointerCancel: (_) => _press(false),
    child: GlassSpring(
      target: _down ? 1 : 0,
      spring: GlassSprings.press,
      builder: (context, press, _, child) =>
          Transform.scale(scale: 1 + widget.growth * press, child: child),
      child: widget.child,
    ),
  );
}

/// The colour of a glyph on small glass.
Color _glyphColor(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFFF2F2F7)
    : const Color(0xFF3C3C43);

/// A veil over UIKit's glass that keeps a glyph on it readable.
Color _nativeTint(BuildContext context, double alpha) =>
    Theme.of(context).colorScheme.surface.withValues(alpha: alpha);

/// A small round glass button: the «−» on a tile in edit mode.
///
/// On iOS 26 the glass is UIKit's; elsewhere Flutter draws it. The button
/// answers taps in [hitPad] around the glass too, so the target is the
/// size of a fingertip.
class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 26,
    this.over,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double size;

  /// The one colour the button stands on, if it does: see
  /// [GlassPlate.over].
  final Color? over;

  /// How far around the glass a tap still counts.
  static const double hitPad = 9;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final glyph = Center(
      child: Icon(icon, size: size * 0.7, color: _glyphColor(brightness)),
    );
    final Widget glass = GlassPlatform.backend == GlassBackend.uikit
        ? NativeGlassSurface(
            radius: size / 2,
            tint: _nativeTint(context, 0.45),
            child: SizedBox.square(dimension: size, child: glyph),
          )
        : SizedBox.square(
            dimension: size,
            child: GlassPlate(
              look: GlassMaterial.button(brightness),
              shape: const CircleBorder(),
              over: over,
              child: glyph,
            ),
          );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(hitPad),
          child: _Pressable(growth: 0.15, child: glass),
        ),
      ),
    );
  }
}

/// A glass capsule with a label: «Add a tile or block» in edit mode.
class GlassCapsuleButton extends StatelessWidget {
  const GlassCapsuleButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final text = brightness == Brightness.dark ? Colors.white : Colors.black;
    final scaler = MediaQuery.textScalerOf(context);
    // The capsule grows with the text, and its ends stay round.
    final height = math.max(50.0, scaler.scale(16) * 1.3 + 26);
    final content = SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 14, end: 22),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(color: text, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: theme.colorScheme.surface),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final Widget glass = GlassPlatform.backend == GlassBackend.uikit
        ? NativeGlassSurface(
            radius: height / 2,
            tint: _nativeTint(context, 0.35),
            child: content,
          )
        : GlassPlate(
            look: GlassMaterial.button(brightness),
            shape: const StadiumBorder(),
            child: content,
          );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: _Pressable(growth: 0.04, child: glass),
      ),
    );
  }
}

/// Where the band of a [GlassCornerHandle] runs inside its box.
///
/// Its centre line is a quarter of the circle of the tile's corner, from
/// the tile's right edge down to its bottom one, each end run on straight
/// for a little, with round ends. Half of it lies on the tile, half off.
@immutable
class _CornerBand {
  const _CornerBand({required this.mirrored});

  final bool mirrored;

  /// The radius of the tile's corner, which the band follows.
  static const double radius = 22;
  static const double thickness = 15;
  static const double run = 4;

  /// The centre of the corner's circle, from the box's top left. The tile's
  /// edges cross the box [GlassCornerHandle.overhang] from its far sides.
  static const double centre =
      GlassCornerHandle.box - GlassCornerHandle.overhang - radius;

  Map<String, Object?> get params => {
    'centerX': centre,
    'centerY': centre,
    'radius': radius,
    'thickness': thickness,
    'run': run,
    'mirrored': mirrored,
  };

  Path path(Size size) {
    const c = Offset(centre, centre);
    const h = thickness / 2;
    const top = Offset(centre + radius, centre - run);
    const left = Offset(centre - run, centre + radius);
    final path = Path()
      ..moveTo(centre + radius + h, centre - run)
      ..lineTo(centre + radius + h, centre)
      ..arcTo(
        Rect.fromCircle(center: c, radius: radius + h),
        0,
        math.pi / 2,
        false,
      )
      ..lineTo(centre - run, centre + radius + h)
      ..arcTo(
        Rect.fromCircle(center: left, radius: h),
        math.pi / 2,
        math.pi,
        false,
      )
      ..lineTo(centre, centre + radius - h)
      ..arcTo(
        Rect.fromCircle(center: c, radius: radius - h),
        math.pi / 2,
        -math.pi / 2,
        false,
      )
      ..lineTo(centre + radius - h, centre - run)
      ..arcTo(Rect.fromCircle(center: top, radius: h), math.pi, math.pi, false)
      ..close();
    if (!mirrored) return path;
    return path.transform(
      (Matrix4.identity()
            ..translateByDouble(size.width, 0, 0, 1)
            ..scaleByDouble(-1, 1, 1, 1))
          .storage,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _CornerBand && other.mirrored == mirrored;

  @override
  int get hashCode => mirrored.hashCode;
}

/// The outline of a [_CornerBand], for Flutter's glass.
class _CornerBandBorder extends ShapeBorder {
  const _CornerBandBorder(this.band);

  final _CornerBand band;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      band.path(rect.size).shift(rect.topLeft);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is _CornerBandBorder && other.band == band;

  @override
  int get hashCode => band.hashCode;
}

/// The handle on a tile's corner in edit mode, as Control Center draws it:
/// a thick band of glass bent along the corner.
///
/// It is [box] square and goes on the tile's bottom corner, [overhang] past
/// both of the tile's edges. It only shows; whoever places it answers the
/// finger. While [active], when the tile is being stretched and the handle
/// moves with the finger, Flutter draws it in the accent colour on every
/// platform: UIKit's glass would trail behind.
class GlassCornerHandle extends StatelessWidget {
  const GlassCornerHandle({
    this.mirrored = false,
    this.active = false,
    this.over,
    super.key,
  });

  /// On the bottom left corner: for a tile that grows to the left.
  final bool mirrored;
  final bool active;

  /// The one colour the handle stands on, if it does: see
  /// [GlassPlate.over].
  final Color? over;

  static const double box = 52;
  static const double overhang = 15;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final band = _CornerBand(mirrored: mirrored);
    final Widget glass;
    if (!active && GlassPlatform.backend == GlassBackend.uikit) {
      glass = _NativeCornerBand(band: band);
    } else {
      glass = GlassPlate(
        look: active
            ? GlassMaterial.prominent(
                theme.brightness,
                theme.colorScheme.primary,
              )
            : GlassMaterial.button(theme.brightness),
        shape: _CornerBandBorder(band),
        over: over,
      );
    }
    return SizedBox.square(dimension: box, child: glass);
  }
}

/// UIKit's glass in the shape of the band, hosted as a platform view.
class _NativeCornerBand extends StatefulWidget {
  const _NativeCornerBand({required this.band});

  final _CornerBand band;

  @override
  State<_NativeCornerBand> createState() => _NativeCornerBandState();
}

class _NativeCornerBandState extends State<_NativeCornerBand> {
  final _link = NativeViewLink('siberia/glass_shape');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _link.update(_params());
  }

  @override
  void didUpdateWidget(_NativeCornerBand oldWidget) {
    super.didUpdateWidget(oldWidget);
    _link.update(_params());
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Map<String, Object?> _params() => {
    ...widget.band.params,
    'tint': _nativeTint(context, 0.3).toARGB32(),
    'dark': Theme.of(context).brightness == Brightness.dark,
  };

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: UiKitView(
      viewType: _link.viewType,
      creationParams: _link.params,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _link.attach,
    ),
  );
}

/// The beat every edge in edit mode blinks to, so they all blink together.
///
/// It runs while at least one edge is on screen, and not at all when the
/// system asks for less motion.
class GlassBlinkScope extends StatefulWidget {
  const GlassBlinkScope({required this.child, super.key});

  final Widget child;

  @override
  State<GlassBlinkScope> createState() => _GlassBlinkScopeState();
}

class _GlassBlinkScopeState extends State<GlassBlinkScope>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  /// From fully lit down to a tenth and back, easing at both ends.
  late final _opacity = _controller.drive(
    Tween<double>(
      begin: 1,
      end: 0.1,
    ).chain(CurveTween(curve: Curves.easeInOut)),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _BlinkBeat(opacity: _opacity, child: widget.child);
}

class _BlinkBeat extends InheritedWidget {
  const _BlinkBeat({required this.opacity, required super.child});

  final Animation<double> opacity;

  @override
  bool updateShouldNotify(_BlinkBeat oldWidget) => oldWidget.opacity != opacity;
}

/// A light edge just outside a card in edit mode that fades in and out on
/// the beat of the nearest [GlassBlinkScope]. Only its opacity changes, so
/// a blink costs no repaint.
class GlassBlinkRim extends StatelessWidget {
  const GlassBlinkRim({required this.radius, super.key});

  /// The radius of the card's corners.
  final double radius;

  /// How far outside the card the edge lies, and how thick it is.
  static const double gap = 1;
  static const double width = 2;

  @override
  Widget build(BuildContext context) {
    final beat = context.dependOnInheritedWidgetOfExactType<_BlinkBeat>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ring = RepaintBoundary(
      child: CustomPaint(
        painter: _RimPainter(radius: radius + gap + width, dark: dark),
      ),
    );
    return Positioned(
      left: -(gap + width),
      top: -(gap + width),
      right: -(gap + width),
      bottom: -(gap + width),
      child: IgnorePointer(
        child: beat == null
            ? ring
            : FadeTransition(opacity: beat.opacity, child: ring),
      ),
    );
  }
}

class _RimPainter extends CustomPainter {
  const _RimPainter({required this.radius, required this.dark});

  final double radius;
  final bool dark;

  // White running to a cool grey and back, as on the canvas.
  static const _light = [
    Color(0xFFFFFFFF),
    Color(0xD9B2B6C2),
    Color(0xB3FFFFFF),
    Color(0xE6BEBECA),
  ];
  static const _dark = [
    Color(0xF2FFFFFF),
    Color(0x8CCDD4E4),
    Color(0x59FFFFFF),
    Color(0xB3DCDCEB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const half = GlassBlinkRim.width / 2;
    final rect = (Offset.zero & size).deflate(half);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = GlassBlinkRim.width
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark ? _dark : _light,
        stops: const [0, 0.45, 0.7, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - half)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dark != dark;
}
