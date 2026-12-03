import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The hairline at the very edge of a piece of glass.
@immutable
class GlassRim {
  /// A hairline of one [color] all the way round.
  const GlassRim.even(
    this.color, {
    this.softness = 0.35,
    this.dark = _none,
    this.turn = 0,
  }) : lit = false,
       blendMode = BlendMode.srcOver;

  /// The glint of a light at the upper left, the way iOS 26 puts it on its
  /// bars: [color] in full where the edge faces that light or faces away
  /// from it, less as the edge turns, and nothing where it runs along the
  /// light, at the upper right and the lower left.
  const GlassRim.lit(
    this.color, {
    this.blendMode = BlendMode.srcOver,
    this.softness = 0.35,
    this.dark = _none,
    this.turn = 0,
  }) : lit = true;

  static const Color _none = Color(0x00000000);

  final Color color;
  final bool lit;

  /// The dark line iOS 27 draws along the edge, strongest at the sides, at
  /// its full strength. Drawn as far as [turn] says.
  final Color dark;

  /// How far the rim has turned from iOS 26's to iOS 27's, from 0 to 1. On
  /// iOS 27 the glint is brighter and stands at the top and the bottom
  /// rather than coming from the upper left, and the sides get [dark]
  /// instead (as third-party screenshots of iOS 27 show it; the strengths
  /// are this app's own guess, not measured).
  final double turn;

  /// How the hairline goes over the glass. Light that the glass throws back
  /// is added to it, which leaves bright glass with a white edge and dark
  /// glass with a faint one.
  final BlendMode blendMode;

  /// How gently the hairline fades towards the inside of the glass, as the
  /// sigma of a blur in points.
  final double softness;

  /// The way the light goes, in radians clockwise from the right: down the
  /// diagonal from the upper left on iOS 26, straight down on iOS 27.
  double get light => math.pi / 4 * (1 + turn);

  /// The glint as it is drawn.
  Color get shown => lit
      ? color.withValues(alpha: math.min(1, color.a * (1 + 0.4 * turn)))
      : color;

  /// The dark line as it is drawn.
  Color get shade => dark.withValues(alpha: dark.a * turn);

  GlassRim _copy({Color? color, Color? dark, double? turn}) => lit
      ? GlassRim.lit(
          color ?? this.color,
          blendMode: blendMode,
          softness: softness,
          dark: dark ?? this.dark,
          turn: turn ?? this.turn,
        )
      : GlassRim.even(
          color ?? this.color,
          softness: softness,
          dark: dark ?? this.dark,
          turn: turn ?? this.turn,
        );

  GlassRim faded(double show) => _copy(
    color: color.withValues(alpha: color.a * show),
    dark: dark.withValues(alpha: dark.a * show),
  );

  /// This rim [turn] of the way to iOS 27's.
  GlassRim turned(double turn) => _copy(turn: turn.clamp(0.0, 1.0));

  @override
  bool operator ==(Object other) =>
      other is GlassRim &&
      other.color == color &&
      other.lit == lit &&
      other.blendMode == blendMode &&
      other.softness == softness &&
      other.dark == dark &&
      other.turn == turn;

  @override
  int get hashCode => Object.hash(color, lit, blendMode, softness, dark, turn);
}

/// What one kind of glass does to the page behind it and how its edge looks.
///
/// Measured on iOS 26, Apple's Liquid Glass shows the page under a bar or a
/// panel blurred a little and with its colours remapped: contrast pressed
/// flat, colours made richer, and everything lifted towards white or, in the
/// dark appearance, held near black. [tone] is that remapping.
@immutable
class GlassLook {
  /// Glass that blurs the page by [blur] and remaps its colours with [tone].
  const GlassLook({
    required this.blur,
    required this.tone,
    required this.rim,
    this.bend = 0,
    this.fold = 1,
    this.disperse = 0,
    this.straight = 1,
    this.shadows = const [],
    this.visibility = 1,
  }) : veil = null;

  /// Glass that only lays [veil] over the page, like glass filled with a
  /// colour. It takes no reading of the page, so it is plain paint. With
  /// [bend], its rim bends the veil together with what lies on the glass.
  const GlassLook.veiled(
    Color this.veil, {
    required this.rim,
    this.bend = 0,
    this.fold = 1,
    this.disperse = 0,
    this.straight = 1,
    this.shadows = const [],
    this.visibility = 1,
  }) : blur = 0,
       tone = _identity;

  /// Glass that keeps [gain] of the page's contrast after making its colours
  /// [saturation] times as rich, and adds [lift] to every channel, counted
  /// in steps of 255.
  factory GlassLook.regular({
    required double blur,
    required double saturation,
    required double gain,
    required double lift,
    required GlassRim rim,
    double bend = 0,
    double disperse = 0,
    double straight = 1,
    List<BoxShadow> shadows = const [],
  }) {
    // Saturation moves every colour away from its own grey (Rec. 709 luma).
    const lumaR = 0.2126, lumaG = 0.7152, lumaB = 0.0722;
    final grey = gain * (1 - saturation);
    final own = gain * saturation;
    return GlassLook(
      blur: blur,
      tone: [
        grey * lumaR + own, grey * lumaG, grey * lumaB, lift, //
        grey * lumaR, grey * lumaG + own, grey * lumaB, lift, //
        grey * lumaR, grey * lumaG, grey * lumaB + own, lift,
      ],
      rim: rim,
      bend: bend,
      disperse: disperse,
      straight: straight,
      shadows: shadows,
    );
  }

  static const _identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];

  /// How far the page is blurred, as the sigma of a Gaussian in points.
  final double blur;

  /// Three rows, for the red, green and blue that show through the glass.
  /// Each holds what it takes of the page's red, green and blue, and what is
  /// added, counted in steps of 255.
  final List<double> tone;

  /// The colour laid over the page by glass that does nothing else.
  final Color? veil;

  final GlassRim rim;

  /// How many points in from its edge the glass bends what shows through it,
  /// where the renderer can do that: the rim is a lens. Zero for glass that
  /// is flat to the edge.
  final double bend;

  /// How far towards its middle the very edge of the glass reaches for what
  /// it shows, from 0 to 1. Apple's bars and panels reach all the way, which
  /// mirrors the picture in the rim.
  final double fold;

  /// How much the rim parts the colours of what it bends, as thick glass
  /// does where the renderer can bend. 0 keeps them together.
  final double disperse;

  /// How much the lens bends along the straight sides, against its corners,
  /// from 0 to 1. A panel that stands still bends the page little there.
  final double straight;

  /// Shadows cast outside the glass. Nothing of them shows through it.
  final List<BoxShadow> shadows;

  /// How far the glass has appeared, from 0 to 1. See [faded].
  final double visibility;

  /// The look this one has when it is [visibility] of the way to appearing
  /// out of nothing.
  GlassLook faded(double visibility) {
    if (visibility >= 1) return this;
    final show = visibility.clamp(0.0, 1.0);
    final rim = this.rim.faded(show);
    final shadows = [
      for (final shadow in this.shadows)
        shadow.copyWith(
          color: shadow.color.withValues(alpha: shadow.color.a * show),
        ),
    ];
    final veil = this.veil;
    if (veil != null) {
      return GlassLook.veiled(
        veil.withValues(alpha: veil.a * show),
        rim: rim,
        bend: bend,
        fold: fold,
        disperse: disperse,
        straight: straight,
        shadows: shadows,
        visibility: this.visibility * show,
      );
    }
    return GlassLook(
      blur: blur * show,
      tone: [
        for (var index = 0; index < 12; index++)
          ui.lerpDouble(_identity[index], tone[index], show)!,
      ],
      rim: rim,
      // The lens stays and bends less: see [visibility].
      bend: bend,
      fold: fold,
      disperse: disperse,
      straight: straight,
      shadows: shadows,
      visibility: this.visibility * show,
    );
  }

  /// The most iOS 27's tint takes of what the page would show through its
  /// clearest glass, at the far end of the setting. A third party measured
  /// iOS 27.0 on an iPhone 13 (shayann07/liquidglass, not verified): from
  /// its clearest to its most tinted, glass covers the page from 0.42 to
  /// 0.73, so lets through 0.27 / 0.58 of what it did.
  static const double _mostTint = 1 - 0.27 / 0.58;

  /// This look on iOS 27, [density] of the way from its clearest glass,
  /// which is iOS 26's and this look as it is, to its most tinted. Halfway
  /// is where iOS 27 starts.
  ///
  /// Tinted, the glass takes in a grey of its own, by the same measurements
  /// about 241 of 255 on the light material and 35 on the dark one, blurs
  /// the page further and casts a fainter shadow: iOS 27 lights its glass
  /// from inside instead. Its rim turns to iOS 27's on the way to where
  /// iOS 27 starts, halfway: see [GlassRim.turn]. Glass of one colour and
  /// clear glass stay as they are. Glass on its way in keeps its way: see
  /// [faded].
  GlassLook densified(double density) {
    final tint = density.clamp(0.0, 1.0) * _mostTint;
    final shown = visibility.clamp(0.0, 1.0);
    if (tint <= 0 || shown <= 0 || veil != null) return this;
    if (listEquals(tone, _identity)) return this;
    // The tone the glass has once in, before [faded] eased it.
    final full = [
      for (var index = 0; index < 12; index++)
        _identity[index] + (tone[index] - _identity[index]) / shown,
    ];
    // Light glass lifts the page towards white, dark glass holds it near
    // black.
    final light = (full[3] + full[7] + full[11]) / 3 > 100;
    final grey = light ? 241.0 : 35.0;
    final shade = (1 - tint * 1.5).clamp(0.0, 1.0);
    return GlassLook(
      blur: blur * (1 + tint * 2.5),
      tone: [
        for (var index = 0; index < 12; index++)
          _identity[index] +
              shown *
                  (full[index] * (1 - tint) +
                      (index % 4 == 3 ? tint * grey : 0) -
                      _identity[index]),
      ],
      rim: rim.turned(density * 2),
      bend: bend,
      fold: fold,
      disperse: disperse,
      straight: straight,
      shadows: [
        for (final shadow in shadows)
          shadow.copyWith(
            color: shadow.color.withValues(alpha: shadow.color.a * shade),
          ),
      ],
      visibility: visibility,
    );
  }

  /// The filter that turns the page behind the glass into what shows
  /// through it.
  ui.ImageFilter get filter => filterAround(null);

  /// [filter] with [lens] bending the page first, in the same reading of
  /// it.
  ///
  /// The blur comes last. Impeller blurs only as much of the page as the
  /// glass covers when the blur is the outermost filter, and the whole of
  /// it otherwise (as a renderer's changelog and flutter/flutter#196728
  /// report; not measured here). The colours are remapped before the blur,
  /// which comes to the same over all but the most saturated edges.
  ui.ImageFilter filterAround(ui.ImageFilter? lens) {
    ui.ImageFilter filter = ColorFilter.matrix([
      tone[0], tone[1], tone[2], 0, tone[3], //
      tone[4], tone[5], tone[6], 0, tone[7], //
      tone[8], tone[9], tone[10], 0, tone[11], //
      0, 0, 0, 1, 0,
    ]);
    if (lens != null) {
      filter = ui.ImageFilter.compose(outer: filter, inner: lens);
    }
    if (blur <= 0) return filter;
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        // At the screen's edge the blur has to make up what lies beyond it.
        tileMode: TileMode.mirror,
      ),
      inner: filter,
    );
  }

  /// This glass where the phone cannot keep up with all of it: no lens,
  /// and a lighter blur.
  GlassLook lightened() {
    final veil = this.veil;
    if (veil != null) {
      return GlassLook.veiled(
        veil,
        rim: rim,
        shadows: shadows,
        visibility: visibility,
      );
    }
    return GlassLook(
      blur: blur * 0.6,
      tone: tone,
      rim: rim,
      shadows: shadows,
      visibility: visibility,
    );
  }

  /// This glass made solid, for less transparency: the colour it shows
  /// over a plain page of [page]'s colour, with no lens. Glass of one
  /// colour keeps it.
  GlassLook solidified(Color page) {
    final shown = visibility.clamp(0.0, 1.0);
    final veil = this.veil;
    return GlassLook.veiled(
      veil ?? over(page).withValues(alpha: shown),
      rim: rim,
      shadows: shadows,
      visibility: visibility,
    );
  }

  /// This glass for more contrast: white on the light material, black on
  /// the dark one, with a clear line round it. Glass of one colour keeps
  /// it and gets the line.
  GlassLook contrasted(Brightness brightness) {
    final shown = visibility.clamp(0.0, 1.0);
    final dark = brightness == Brightness.dark;
    final fill = dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    final line = dark ? const Color(0x99FFFFFF) : const Color(0x8A000000);
    return GlassLook.veiled(
      veil ?? fill.withValues(alpha: shown),
      rim: GlassRim.even(line, softness: 0).faded(shown),
      shadows: shadows,
      visibility: visibility,
    );
  }

  /// What this glass shows over a page all of [page]'s colour: the blur
  /// changes nothing there, so only [tone] does.
  Color over(Color page) {
    double channel(int row) =>
        (tone[row * 4] * page.r +
                tone[row * 4 + 1] * page.g +
                tone[row * 4 + 2] * page.b +
                tone[row * 4 + 3] / 255)
            .clamp(0.0, 1.0);
    return Color.from(
      alpha: 1,
      red: channel(0),
      green: channel(1),
      blue: channel(2),
    );
  }
}

/// The glass Flutter draws where the system has none of its own.
///
/// Every drawn surface takes its look from here, so the bars, the buttons and
/// the panels are made of the same material. The numbers were read off
/// screenshots of UIKit's glass on iOS 26 over this app's own pages, and
/// reproduce its colours there to within a step or two of 255.
abstract final class GlassMaterial {
  /// The colour of symbols and labels on the glass: iOS draws them black on
  /// its light material and just short of white on the dark one.
  static Color label(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFFF3F3F4)
      : const Color(0xFF000000);

  /// The soft shadow iOS gives light glass, a little stronger below it than
  /// above. Its dark glass casts none.
  static const _shadows = [
    BoxShadow(color: Color(0x19000000), blurRadius: 28, offset: Offset(0, 8)),
  ];

  /// The glint on the edge of a bar or a button: a cool white light added to
  /// the glass, about 35 steps of 255 at its strongest. On the light
  /// material, where that turns the edge white, iOS keeps it crisp.
  static const _glint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
  );
  static const _crispGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    softness: 0.12,
  );

  // The same glints with iOS 27's dark line at the sides: faint on a
  // button, stronger on a bar, strongest on a menu or a panel, which stand
  // over the most. On the dark material it has to be darker to show at all.
  static const _buttonGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    dark: Color(0x26000000),
  );
  static const _crispButtonGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    softness: 0.12,
    dark: Color(0x0D000000),
  );
  static const _barGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    dark: Color(0x33000000),
  );
  static const _crispBarGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    softness: 0.12,
    dark: Color(0x14000000),
  );
  static const _menuGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    dark: Color(0x4D000000),
  );
  static const _crispMenuGlint = GlassRim.lit(
    Color(0x30D1F4FD),
    blendMode: BlendMode.plus,
    softness: 0.12,
    dark: Color(0x1F000000),
  );

  /// How far from its edge the glass of a bar bends what shows through it.
  static const double _bend = 14;

  /// How much a panel and a menu bend the page along their straight sides,
  /// against their corners: on iOS 27 a panel that stands still bends it
  /// little there (third-party screenshots; the shares are a guess).
  static const double _panelStraight = 0.2;
  static const double _menuStraight = 0.4;

  /// How much the rim of a bar, a panel or a menu parts the colours of what
  /// it bends. iOS 26 showed a faint rainbow there; on iOS 27 a third party
  /// measured under half a pixel of it.
  static const double _disperse = 0.03;

  /// The glass of the tab bar.
  static GlassLook chrome(Brightness brightness) =>
      brightness == Brightness.dark ? _chromeDark : _chromeLight;

  static final _chromeLight = GlassLook.regular(
    blur: 2.4,
    saturation: 2.85,
    gain: 0.246,
    lift: 189.4,
    rim: _crispBarGlint,
    bend: _bend,
    disperse: _disperse,
    shadows: _shadows,
  );

  static final _chromeDark = GlassLook.regular(
    blur: 2.4,
    saturation: 1.94,
    gain: 0.352,
    lift: 17.2,
    rim: _barGlint,
    bend: _bend,
    disperse: _disperse,
  );

  /// The glass of the buttons in the top bar. On the light material iOS
  /// makes it a shade lighter than the tab bar's. Its edge is left flat:
  /// under these buttons the page is blurred away, with nothing to bend.
  static GlassLook button(Brightness brightness) =>
      brightness == Brightness.dark ? _buttonDark : _buttonLight;

  static final _buttonLight = GlassLook.regular(
    blur: 2.4,
    saturation: 2.85,
    gain: 0.246,
    lift: 191.3,
    rim: _crispButtonGlint,
    shadows: _shadows,
  );

  static final _buttonDark = GlassLook.regular(
    blur: 2.4,
    saturation: 1.94,
    gain: 0.352,
    lift: 17.2,
    rim: _buttonGlint,
  );

  /// The glass of the button for a screen's main action: [accent] itself.
  /// The glint on its edge is the accent turned light and towards cyan,
  /// which is what iOS makes of this app's blue.
  static GlassLook prominent(Brightness brightness, Color accent) {
    final hsv = HSVColor.fromColor(accent);
    final glint = hsv
        .withHue((hsv.hue - 19) % 360)
        .withSaturation(0.447)
        .withValue(1)
        .toColor();
    return GlassLook.veiled(
      accent,
      rim: GlassRim.lit(glint, softness: 0.15),
      shadows: brightness == Brightness.dark ? const [] : _shadows,
    );
  }

  /// The glass of a panel that holds text: a sheet, a dialog or the side
  /// menu. It blurs the page further than a bar does and lets less of it
  /// through, so the text on it stays readable over anything. Its cast of
  /// blue is what iOS makes of the app's surface colour as the tint of its
  /// glass. Its rim bends the page over a wider band than a bar's.
  static GlassLook panel(Brightness brightness) =>
      brightness == Brightness.dark ? _panelDark : _panelLight;

  static const _panelLight = GlassLook(
    blur: 6,
    tone: [
      0.2274, 0.0293, -0.0130, 183.6, //
      -0.0082, 0.2014, -0.0127, 202.6, //
      -0.0311, -0.0674, 0.2047, 224.3,
    ],
    rim: GlassRim.even(Color(0xF2F5FFFF), dark: Color(0x1F000000)),
    bend: 24,
    disperse: _disperse,
    straight: _panelStraight,
    shadows: _shadows,
  );

  static const _panelDark = GlassLook(
    blur: 6,
    tone: [
      0.1665, -0.0490, -0.0155, 17.9, //
      -0.0154, 0.1237, -0.0049, 20.4, //
      -0.0233, -0.0381, 0.1813, 22.8,
    ],
    rim: GlassRim.even(Color(0x3AB3D9FF), dark: Color(0x4D000000)),
    bend: 24,
    disperse: _disperse,
    straight: _panelStraight,
  );

  /// The glass of a pull-down menu and of the side menu: the bars' own
  /// glass, blurred further so its labels stay readable, with the bars'
  /// glint and lens at its edge. It lets the page show through, as iOS 26's
  /// menus and sidebars do, where a panel's glass holds it back.
  static GlassLook menu(Brightness brightness) =>
      brightness == Brightness.dark ? _menuDark : _menuLight;

  static final _menuLight = GlassLook.regular(
    blur: 7,
    saturation: 2.85,
    gain: 0.246,
    lift: 189.4,
    rim: _crispMenuGlint,
    bend: 18,
    disperse: _disperse,
    straight: _menuStraight,
    shadows: _shadows,
  );

  static final _menuDark = GlassLook.regular(
    blur: 7,
    saturation: 1.94,
    gain: 0.352,
    lift: 17.2,
    rim: _menuGlint,
    bend: 18,
    disperse: _disperse,
    straight: _menuStraight,
  );

  /// A lens of clear glass, as iOS 26 makes the knob of a switch and the
  /// selection of a segmented control under the finger: thick glass that
  /// shows what lies under it a little smaller, drawing the row around it
  /// into its rim with the colours parted, as a drop of water does, with a
  /// glint along its edge. Light, a soft shadow sets it off the row.
  ///
  /// With [frost] it is frosted too, as a switch's knob on its way: what
  /// lies under it blurs. Clear, it reads the page only to bend its rim.
  /// Where the renderer cannot bend, it is clear paint with the glint. It is
  /// meant only while it shows.
  static GlassLook clearLens(Brightness brightness, {double frost = 0}) {
    final dark = brightness == Brightness.dark;
    final rim = dark ? _clearRimDark : _clearRimLight;
    final shadows = dark ? const <BoxShadow>[] : _clearShadows;
    if (frost <= 0.01) {
      return GlassLook.veiled(
        const Color(0x00FFFFFF),
        rim: rim,
        bend: _clearBend,
        fold: _clearFold,
        disperse: _clearDisperse,
        shadows: shadows,
      );
    }
    return GlassLook(
      blur: 3 * frost.clamp(0.0, 1.0),
      tone: _identity,
      rim: rim,
      bend: _clearBend,
      fold: _clearFold,
      disperse: _clearDisperse,
      shadows: shadows,
    );
  }

  static const _identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];
  static const double _clearBend = 14;
  static const double _clearFold = -0.7;
  static const double _clearDisperse = 0.35;
  static const _clearRimLight = GlassRim.lit(Color(0x59000000), softness: 0.25);
  static const _clearRimDark = GlassRim.lit(
    Color(0x80FFFFFF),
    blendMode: BlendMode.plus,
  );
  static const _clearShadows = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3)),
  ];

  /// The selection of the tab bar while it is held: a clearer, brighter
  /// piece of glass floating over the bar. Its rim stretches the tabs it
  /// passes over. It does not mirror them as the bar's rim does the page:
  /// the tabs are sharp, and a mirror image squeezed into the rim would be a
  /// tangle of thin lines.
  static GlassLook lens(Brightness brightness) => brightness == Brightness.dark
      ? const GlassLook.veiled(
          Color(0x24FFFFFF),
          rim: _glint,
          bend: 10,
          fold: 0.1,
        )
      : const GlassLook.veiled(
          Color(0x80FFFFFF),
          rim: _crispGlint,
          bend: 10,
          fold: 0.1,
          shadows: _shadows,
        );
}
