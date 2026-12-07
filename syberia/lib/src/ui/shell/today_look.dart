part of '../app_shell.dart';

// How Today looks in each design. The three designs tell the same things on
// the same layout; only the look of the cards, the tiles and the headings
// differs, and it is worked out here.

/// Which design draws Today.
enum _TodayLook {
  /// Liquid Glass: the system's own look of iOS.
  glass,

  /// Plain Material 3.
  classic,

  /// Material 3 Expressive: shapes, springs and the wallpaper's colours.
  expressive;

  static _TodayLook of(BuildContext context) => GlassStyle.of(context)
      ? glass
      : ExpressiveStyle.of(context)
      ? expressive
      : classic;
}

/// [style] of [weight]: Google Sans Flex takes its weight from its axis,
/// the system's font, in Russian and Ukrainian, from [FontWeight].
TextStyle? _weighted(TextStyle? style, FontWeight weight) => style?.copyWith(
  fontWeight: weight,
  fontVariations: [
    ...?style.fontVariations?.where((variation) => variation.axis != 'wght'),
    FontVariation.weight(weight.value.toDouble()),
  ],
);

/// The colours of a tile: its card, its figures, its quieter lines, and
/// what stands out on it.
typedef _TileTone = ({Color background, Color text, Color muted, Color accent});

/// The tone of the tile around: the pieces of a tile take their colours
/// from it. Without one they take the screen's.
class _TileInk extends InheritedWidget {
  const _TileInk({required this.tone, required super.child});

  final _TileTone tone;

  static _TileTone? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TileInk>()?.tone;

  @override
  bool updateShouldNotify(_TileInk oldWidget) => oldWidget.tone != tone;
}

/// The warm scheme of the lucky number, from amber: its containers keep
/// their text readable as any scheme's do.
ColorScheme _luckyScheme(Brightness brightness) =>
    brightness == Brightness.dark ? _luckyDark : _luckyLight;

final _luckyLight = ColorScheme.fromSeed(seedColor: const Color(0xFFFFB300));
final _luckyDark = ColorScheme.fromSeed(
  seedColor: const Color(0xFFFFB300),
  brightness: Brightness.dark,
);

/// How Today's tiles look in the design on screen: their card, their text,
/// and the small pictures on them. The tiles take their look only from it,
/// so the same tile draws itself in any design.
class _TileLook {
  _TileLook._(this.look, this.theme, [this._desktop = false]);

  factory _TileLook.of(BuildContext context) => _TileLook._(
    _TodayLook.of(context),
    Theme.of(context),
    _DesktopScope.of(context),
  );

  final _TodayLook look;
  final ThemeData theme;

  /// Whether the tile is on Today laid out for a computer.
  final bool _desktop;

  ColorScheme get colors => theme.colorScheme;

  /// The Emphasized styles of the Expressive design, or the theme's own.
  TextTheme get emphasized =>
      theme.extension<ExpressiveType>()?.emphasized ?? theme.textTheme;
  bool get glass => look == _TodayLook.glass;
  bool get expressive => look == _TodayLook.expressive;

  /// The corner of a tile's card: on a computer, as the cards around.
  double get radius => _desktop
      ? 16
      : switch (look) {
          _TodayLook.glass => 22,
          // As the Classic design's other cards.
          _TodayLook.classic => 14,
          _TodayLook.expressive => Corners.extraLarge,
        };

  EdgeInsets get padding => glass
      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
      : const EdgeInsets.all(16);

  /// The colour of a tile with no tone of its own.
  Color neutral(BuildContext context) => _glassCardColor(context);

  /// The tone of [tile], or null for the card of the screen's colours.
  _TileTone? toneOf(BuildContext context, TodayTile tile) {
    if (tile == TodayTile.lucky) {
      if (glass) {
        final tone = SubjectColors.tone(46, theme.brightness);
        return (
          // Lighter than the tone, as the mockup's warm tile.
          background: Color.alphaBlend(
            tone.background.withValues(alpha: 0.6),
            _glassCardColor(context),
          ),
          text: tone.foreground,
          muted: tone.foreground,
          accent: tone.accent,
        );
      }
      final warm = _luckyScheme(theme.brightness);
      return (
        background: warm.primaryContainer,
        text: warm.onPrimaryContainer,
        muted: warm.onPrimaryContainer,
        accent: warm.primary,
      );
    }
    if (!expressive) return null;
    // Each figure a tile of its own colour, from the wallpaper's scheme.
    return switch (tile) {
      TodayTile.grades => (
        background: colors.tertiaryContainer,
        text: colors.onTertiaryContainer,
        muted: colors.onTertiaryContainer,
        accent: colors.tertiary,
      ),
      TodayTile.attendance => (
        background: colors.secondaryContainer,
        text: colors.onSecondaryContainer,
        muted: colors.onSecondaryContainer,
        accent: colors.secondary,
      ),
      _ => (
        background: colors.primaryContainer,
        text: colors.onPrimaryContainer,
        muted: colors.onPrimaryContainer,
        accent: colors.primary,
      ),
    };
  }

  /// The card of a tile of [tone], [child] on it in its colours.
  Widget card({required Widget child, _TileTone? tone, VoidCallback? onTap}) {
    final inked = tone == null ? child : _TileInk(tone: tone, child: child);
    if (expressive) {
      // A screen reader reads a tile as one button: what it shows, then
      // what a tap does.
      return MergeSemantics(
        child: _SpringCard(
          background: tone?.background,
          onTap: onTap,
          padding: padding,
          child: inked,
        ),
      );
    }
    final card = Builder(
      builder: (context) => Material(
        color: tone?.background ?? neutral(context),
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: inked),
        ),
      ),
    );
    return glass ? card : MergeSemantics(child: card);
  }

  /// The small line naming what a tile shows.
  TextStyle? label(Color color) => glass
      ? theme.textTheme.bodyMedium?.copyWith(fontSize: 13, color: color)
      : theme.textTheme.labelLarge?.copyWith(color: color);

  /// A tile's big figure, [size] large in the glass design.
  TextStyle? value(Color color, {double size = 28}) => switch (look) {
    _TodayLook.glass => theme.textTheme.headlineMedium?.copyWith(
      fontSize: size,
      height: 1.2,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
      color: color,
      fontFeatures: _tabular,
    ),
    _TodayLook.classic => theme.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.2,
      color: color,
      fontFeatures: _tabular,
    ),
    _TodayLook.expressive => _weighted(
      emphasized.headlineLarge,
      FontWeight.w600,
    )?.copyWith(height: 1.15, color: color, fontFeatures: _tabular),
  };

  /// A line under a figure.
  TextStyle? caption(Color color) => glass
      ? theme.textTheme.bodySmall?.copyWith(fontSize: 12, color: color)
      : theme.textTheme.bodySmall?.copyWith(color: color);

  /// A line of a list on a tile, as a subject and its average.
  TextStyle? line({Color? color}) => glass
      ? theme.textTheme.bodyMedium?.copyWith(fontSize: 13, color: color)
      : theme.textTheme.bodyMedium?.copyWith(color: color);

  /// How far along [value] is, from 0 to 1: good, middling or poor.
  Color status(double value) {
    if (glass) {
      final dark = theme.brightness == Brightness.dark;
      return value >= 0.9
          ? (dark ? const Color(0xFF30D158) : const Color(0xFF34C759))
          : value >= 0.75
          ? (dark ? const Color(0xFFFF9F0A) : const Color(0xFFFF9500))
          : (dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30));
    }
    return value >= 0.9
        ? colors.primary
        : value >= 0.75
        ? colors.tertiary
        : colors.error;
  }

  /// The colours of how a lesson was attended: present, absent and late.
  ({Color present, Color absent, Color late}) get attendance {
    if (glass) {
      final dark = theme.brightness == Brightness.dark;
      return (
        present: dark ? const Color(0xFF30D158) : const Color(0xFF34C759),
        absent: dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30),
        late: dark ? const Color(0xFFFF9F0A) : const Color(0xFFFF9500),
      );
    }
    return (
      present: colors.primary,
      absent: colors.error,
      late: colors.tertiary,
    );
  }

  /// The thickness of a bar on a tile, and the corner of its ends.
  double get bar => expressive ? 8 : 6;
  double get barRadius => expressive ? 4 : 3;
}

/// A card of the Expressive design, a tile's or the lesson's: its corners
/// spring in a little while it is held down, and back when it is let go.
class _SpringCard extends StatefulWidget {
  const _SpringCard({
    required this.child,
    required this.padding,
    this.background,
    this.onTap,
    this.materialKey = const ValueKey('today-tile-card'),
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? background;
  final VoidCallback? onTap;

  /// The key of the card itself, for finding it.
  final Key materialKey;

  @override
  State<_SpringCard> createState() => _SpringCardState();
}

class _SpringCardState extends State<_SpringCard>
    with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 held down; past them a little as the spring overshoots.
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
  );

  void _held(bool down) {
    final target = down ? 1.0 : 0.0;
    if (_reduceMotion(context)) {
      _press.value = target;
      return;
    }
    _press.animateWith(
      SpringSimulation(
        Springs.fastSpatial,
        _press.value,
        target,
        _press.velocity,
      ),
    );
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.background ?? _glassCardColor(context);
    return AnimatedBuilder(
      animation: _press,
      builder: (context, child) => Material(
        key: widget.materialKey,
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            ui.lerpDouble(
              Corners.extraLarge,
              Corners.largeIncreased,
              _press.value.clamp(-0.2, 1.2),
            )!,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: widget.onTap == null ? null : _held,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
  }
}
