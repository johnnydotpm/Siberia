import 'dart:math' as math;
import 'dart:ui' show FragmentShader, ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass_fade.dart';
import 'glass_items.dart';
import 'glass_material.dart';
import 'glass_plate.dart';
import 'glass_platform.dart';
import 'native_bar_buttons.dart';
import 'native_glass_surface.dart';
import 'native_tab_bar.dart';
import 'rendered_bar_buttons.dart';
import 'rendered_glass_surface.dart';
import 'rendered_tab_bar.dart';

/// Marks a page that lives inside the glass chrome.
///
/// Such a page scrolls behind the floating bars, so it pads its content with
/// the insets from [MediaQuery]. When [largeTitle] is set, the page opens with
/// that title and lets it scroll away under the top bar.
class GlassPageScope extends InheritedWidget {
  const GlassPageScope({
    required this.largeTitle,
    required this.barActions,
    required super.child,
    super.key,
  });

  final String? largeTitle;

  /// Whether a top bar carries the page's actions. Where there is no top bar,
  /// the page has to show them itself.
  final bool barActions;

  static GlassPageScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassPageScope>();

  @override
  bool updateShouldNotify(GlassPageScope oldWidget) =>
      oldWidget.largeTitle != largeTitle || oldWidget.barActions != barActions;
}

/// The large title that opens a page, as in system apps.
class GlassLargeTitle extends StatelessWidget {
  const GlassLargeTitle(this.text, {super.key});

  final String text;

  /// Where system apps start a large title, measured from the screen's edge.
  static const double margin = 16;

  /// How far a page scrolls before the title is fully under the top bar.
  static const double extent = 52;

  /// The title's style.
  static TextStyle styleOf(BuildContext context) => TextStyle(
    color: Theme.of(context).colorScheme.onSurface,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.37,
    height: 41 / 34,
  );

  /// [title] made smaller to fit the width it has, as a long title, as
  /// "Wybierz wiadomości" or a German one, is rather than cut; its line
  /// stays as tall, so nothing under it moves.
  static Widget scaledDown(BuildContext context, Widget title) {
    final style = styleOf(context);
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return SizedBox(
      height: line.ceilToDouble(),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 3, bottom: 8),
    child: Semantics(
      header: true,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: scaledDown(
          context,
          Text(text, maxLines: 1, style: styleOf(context)),
        ),
      ),
    ),
  );
}

/// A rounded glass panel that holds Flutter content: a compact sheet, a
/// dialog or the side menu.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.radius,
    required this.child,
    this.reveal,
    this.clear = false,
    super.key,
  });

  final double radius;
  final Widget child;

  /// Clearer glass, a menu's or the side menu's, that lets more of the page
  /// show through.
  final bool clear;

  /// Runs from 0 to 1 while the panel appears, where Flutter draws the glass
  /// and has to bring it up itself. UIKit's glass follows the route's own
  /// fade.
  final Animation<double>? reveal;

  @override
  Widget build(BuildContext context) {
    final content = Material(type: MaterialType.transparency, child: child);
    if (GlassPlatform.backend == GlassBackend.rendered) {
      return RenderedGlassSurface(
        radius: radius,
        reveal: reveal,
        look: clear ? GlassMaterial.menu : null,
        child: content,
      );
    }
    return NativeGlassSurface(
      radius: radius,
      // A veil of the surface colour keeps the glass light under dark text
      // and dark under light text, whatever happens to be behind it.
      tint: Theme.of(context).colorScheme.surface
          .withValues(alpha: clear ? 0.3 : 0.55),
      child: content,
    );
  }
}

/// The phone layout of the glass design: pages scroll behind a floating tab
/// bar and glass buttons, and the title behaves the way it does in system
/// apps. On iOS 26 the bars are UIKit's own; elsewhere Flutter draws them to
/// the same sizes.
class GlassShell extends StatefulWidget {
  const GlassShell({
    required this.pageIndex,
    required this.title,
    required this.largeTitle,
    required this.tabs,
    required this.selectedTab,
    required this.onTabSelected,
    required this.menuLabel,
    required this.actions,
    required this.drawer,
    required this.body,
    this.onTabReselected,
    this.leading,
    this.actionBar,
    super.key,
  });

  /// Identifies the visible page, so its scroll position can be remembered.
  final int pageIndex;

  final String title;

  /// Whether the visible page opens with a large title that scrolls away
  /// under the bar. A page without one keeps its own header pinned below the
  /// bar, and the bar shows the title all the time.
  final bool largeTitle;

  final List<GlassTab> tabs;

  /// Null when the visible page does not belong to any tab.
  final int? selectedTab;

  final ValueChanged<int> onTabSelected;

  /// The tab already open was tapped again. Its page goes back to the top
  /// in any case; a page may also do more, as the timetable going back to
  /// today.
  final ValueChanged<int>? onTabReselected;

  /// Read by VoiceOver for the button that opens [drawer].
  final String menuLabel;

  /// Buttons on the trailing side of the top bar, in reading order.
  final List<GlassBarButton> actions;

  final Widget drawer;
  final Widget body;

  /// Buttons on the leading side of the top bar in place of the menu, while
  /// the page asks for others, as a way out of picking.
  final List<GlassBarButton>? leading;

  /// Shown in place of the tab bar while the page has picked something to
  /// act on, usually a [GlassToolbar].
  final Widget? actionBar;

  @override
  State<GlassShell> createState() => _GlassShellState();
}

class _GlassShellState extends State<GlassShell> {
  /// Scrolling this far brings the edge effect under the bar in completely.
  static const double _edgeDistance = 12;

  final _scaffold = GlobalKey<ScaffoldState>();

  /// How far each page has been scrolled. The top bar follows the visible one.
  final _offsets = <int, double>{};

  /// Where each page's list lives, to scroll it back to the top.
  final _lists = <int, BuildContext>{};

  /// How strongly content under the top bar is blurred and faded, 0 to 1.
  final _edge = ValueNotifier<double>(0);

  /// How visible the bar's own title is while the large one scrolls away.
  final _barTitle = ValueNotifier<double>(0);

  @override
  void didUpdateWidget(GlassShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageIndex != widget.pageIndex) {
      _follow(_offsets[widget.pageIndex] ?? 0);
    }
  }

  @override
  void dispose() {
    _edge.dispose();
    _barTitle.dispose();
    super.dispose();
  }

  void _follow(double pixels) {
    _edge.value = (pixels / _edgeDistance).clamp(0.0, 1.0);
    _barTitle.value =
        ((pixels - GlassLargeTitle.extent / 2) / (GlassLargeTitle.extent / 4))
            .clamp(0.0, 1.0);
  }

  bool _onScroll(ScrollNotification notification) {
    // Only the page's own vertical list moves the title, not a list nested in
    // it or a horizontal strip.
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      final pixels = math.max(0.0, notification.metrics.pixels);
      _offsets[widget.pageIndex] = pixels;
      final list = notification.context;
      if (list != null) _lists[widget.pageIndex] = list;
      _follow(pixels);
    }
    return false;
  }

  /// Tapping the tab that is already open returns its page to the top, as in
  /// system apps.
  void _onTabSelected(int index) {
    if (index != widget.selectedTab) {
      widget.onTabSelected(index);
      return;
    }
    widget.onTabReselected?.call(index);
    final list = _lists[widget.pageIndex];
    if (list == null || !list.mounted) return;
    Scrollable.maybeOf(list)?.position.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final leading =
        widget.leading ??
        [
          GlassBarButton(
            id: 'menu',
            symbol: GlassSymbol.menu,
            label: widget.menuLabel,
            onPressed: () => _scaffold.currentState?.openDrawer(),
          ),
        ];
    final theme = Theme.of(context);
    return Theme(
      // A message floats above the tab bar. Spanning the screen, it would
      // look cut off by the bar that floats below it.
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      child: ValueListenableBuilder<GlassMetrics>(
        valueListenable: GlassPlatform.metrics,
        builder: (context, metrics, _) => Scaffold(
          key: _scaffold,
          extendBody: true,
          extendBodyBehindAppBar: true,
          drawerScrimColor: Colors.black.withValues(alpha: 0.2),
          drawer: _GlassDrawer(child: widget.drawer),
          appBar: _TopBar(
            height: metrics.navigationBarHeight,
            buttonsCenter: metrics.navigationBarCenter,
            room: metrics.navigationBarRoom,
            title: widget.title,
            largeTitle: widget.largeTitle,
            edge: _edge,
            barTitle: _barTitle,
            leading: leading,
            trailing: widget.actions,
          ),
          body: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.body,
          ),
          bottomNavigationBar: _BottomBar(
            tabs: widget.tabs,
            selectedIndex: widget.selectedTab,
            onSelected: _onTabSelected,
            actionBar: widget.actionBar,
          ),
        ),
      ),
    );
  }
}

/// A page opened over a tab, as a message from the list: the same floating
/// top bar, with a way back in place of the menu, and the page's own actions
/// floating at the bottom in place of the tab bar. On iOS 26 the bars are
/// UIKit's; elsewhere Flutter draws them, as in the rest of the app.
class GlassPage extends StatefulWidget {
  const GlassPage({
    required this.leading,
    required this.body,
    this.title = '',
    this.actions = const [],
    this.actionBar,
    super.key,
  });

  /// Shown in the bar once the page has scrolled; none, as in Mail, by
  /// default.
  final String title;

  /// Usually the one button back.
  final List<GlassBarButton> leading;
  final List<GlassBarButton> actions;
  final Widget body;

  /// Usually a [GlassToolbar].
  final Widget? actionBar;

  @override
  State<GlassPage> createState() => _GlassPageState();
}

class _GlassPageState extends State<GlassPage> {
  final _edge = ValueNotifier<double>(0);
  final _barTitle = ValueNotifier<double>(0);

  @override
  void dispose() {
    _edge.dispose();
    _barTitle.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      final pixels = math.max(0.0, notification.metrics.pixels);
      _edge.value = (pixels / _GlassShellState._edgeDistance).clamp(0.0, 1.0);
      _barTitle.value =
          ((pixels - GlassLargeTitle.extent / 2) / (GlassLargeTitle.extent / 4))
              .clamp(0.0, 1.0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<GlassMetrics>(
    valueListenable: GlassPlatform.metrics,
    builder: (context, metrics, _) => Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: _TopBar(
        height: metrics.navigationBarHeight,
        buttonsCenter: metrics.navigationBarCenter,
        room: metrics.navigationBarRoom,
        title: widget.title,
        // The page scrolls under the bar as a page with a large title does,
        // so the bar blurs what passes under it.
        largeTitle: true,
        edge: _edge,
        barTitle: _barTitle,
        leading: widget.leading,
        trailing: widget.actions,
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.body,
      ),
      bottomNavigationBar: widget.actionBar == null
          ? null
          : _BottomBar(
              tabs: const [],
              selectedIndex: null,
              onSelected: (_) {},
              actionBar: widget.actionBar,
            ),
    ),
  );
}

/// The floating top bar: glass buttons over a title drawn by Flutter.
///
/// Everything else Flutter paints here sits below the buttons. Where they are
/// a platform view, no extra layer has to be composited above it.
class _TopBar extends StatelessWidget implements PreferredSizeWidget {
  const _TopBar({
    required this.height,
    required this.buttonsCenter,
    required this.room,
    required this.title,
    required this.largeTitle,
    required this.edge,
    required this.barTitle,
    required this.leading,
    required this.trailing,
  });

  /// The least distance between the buttons and the title.
  static const double _titleGap = 8;

  /// Height of the bar, as UIKit lays it out.
  final double height;

  /// The middle of the buttons, measured from the top of the bar. UIKit does
  /// not centre them in the bar, and the title has to line up with them.
  final double buttonsCenter;

  /// Room the buttons' view needs above and below the bar.
  final double room;

  final String title;
  final bool largeTitle;
  final ValueListenable<double> edge;
  final ValueListenable<double> barTitle;
  final List<GlassBarButton> leading;
  final List<GlassBarButton> trailing;

  @override
  Size get preferredSize => Size.fromHeight(height);

  /// The width [buttons] take on one side of the bar, up to where the title
  /// may begin.
  static double _reserved(List<GlassBarButton> buttons) {
    if (buttons.isEmpty) return GlassBarButton.edgeGap;
    final groups = GlassBarButton.groups(buttons);
    return GlassBarButton.edgeGap +
        groups.fold(
          0.0,
          (width, group) => width + GlassBarButton.groupWidth(group.length),
        ) +
        (groups.length - 1) * GlassBarButton.groupGap +
        _titleGap;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = MediaQuery.paddingOf(context).top;
    // Like UIKit's, the bar title grows only a little with the text size
    // setting: the row it sits in has a fixed height.
    final titleText = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: theme.colorScheme.onSurface,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.41,
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The same as under the classic top bar. On Android it also keeps the
      // status bar clear, so the page shows through behind the clock.
      value:
          theme.appBarTheme.systemOverlayStyle ??
          (theme.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // A page without a large title pins its own header below the bar,
          // so nothing ever slides under it.
          if (largeTitle)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top + height + _ScrollEdge.tail,
              child: _ScrollEdge(solidExtent: top + height, strength: edge),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: top,
            height: buttonsCenter * 2,
            child: IgnorePointer(
              child: CustomSingleChildLayout(
                delegate: _TitleLayout(
                  leading: _reserved(leading),
                  trailing: _reserved(trailing),
                  textDirection: Directionality.of(context),
                ),
                child: largeTitle
                    // The large title in the page is the heading until it has
                    // scrolled away; this one only takes its place visually.
                    ? ExcludeSemantics(
                        child: ValueListenableBuilder<double>(
                          valueListenable: barTitle,
                          builder: (context, value, child) =>
                              Opacity(opacity: value, child: child),
                          child: titleText,
                        ),
                      )
                    : Semantics(header: true, child: titleText),
              ),
            ),
          ),
          if (GlassPlatform.backend == GlassBackend.rendered)
            // Flutter's own buttons paint their shadows past their bounds, so
            // they need no more room than the row UIKit puts its buttons in.
            Positioned(
              left: 0,
              right: 0,
              top: top,
              height: buttonsCenter * 2,
              child: RenderedGlassBarButtons(
                leading: leading,
                trailing: trailing,
              ),
            )
          else
            // The view is taller than the row: glass buttons cast a wide
            // shadow that would otherwise end in a line at the view's edge.
            Positioned(
              left: 0,
              right: 0,
              top: top - room,
              height: height + room * 2,
              child: NativeGlassBarButtons(
                leading: leading,
                trailing: trailing,
              ),
            ),
        ],
      ),
    );
  }
}

/// What iOS shows where content slides under a bar.
///
/// On iOS 26 the content blurs and fades into the background, more strongly
/// the closer it gets to the screen's edge. iOS 27 lays one even, denser
/// layer under the bar instead, with a hairline below it, and so does this
/// edge unless the glass is set nearly clear. That takes a single reading
/// of the page where the soft edge takes several (the iOS 27 look as
/// third-party screenshots show it; not measured on a phone here).
class _ScrollEdge extends StatefulWidget {
  const _ScrollEdge({required this.solidExtent, required this.strength});

  /// How far below [solidExtent] the effect takes to fade out.
  static const double tail = 36;

  /// The height, from the top, where the effect is at full strength.
  final double solidExtent;

  /// 0 while the page rests at its top, 1 once content is under the bar.
  final ValueListenable<double> strength;

  @override
  State<_ScrollEdge> createState() => _ScrollEdgeState();
}

class _ScrollEdgeState extends State<_ScrollEdge> {
  /// The blur at full strength, which eases out down the tail, so it lets go
  /// of the content gently.
  static const double _blur = 14;

  /// How much of the background colour covers the blurred content.
  static const double _veil = 0.7;

  /// Where the shader runs, a few blurs, strongest first, each letting go
  /// smoothly where the next one is fully there: the blur turns from one
  /// strength to the next with no line between them.
  static const _levels = [_blur, 7.0, 3.5, 1.5];

  /// Elsewhere a backdrop blur cannot let go by itself, so the tail is cut
  /// into bands, each a little sharper than the one above.
  static const int _bands = 9;

  /// A blur below this, in points, is too slight to see on any screen.
  static const double _slightest = 0.5;

  /// Glass at most this dense keeps the soft edge of iOS 26.
  static const double _softUpTo = 0.25;

  /// How much of the background colour covers the page under the flat
  /// edge, at [GlassStyle.density] 0; at 1 it covers all but a twentieth.
  static const double _flatVeil = 0.7;

  /// UIKit's separator colour, light and dark.
  static const Color _lightHairline = Color(0x4A3C3C43);
  static const Color _darkHairline = Color(0x99545458);

  /// One shader for each level, where the shader can run.
  late final List<FragmentShader>? _shaders = GlassFade.available
      ? [for (final _ in _levels) GlassFade.shader()!]
      : null;

  @override
  void dispose() {
    for (final shader in _shaders ?? const <FragmentShader>[]) {
      shader.dispose();
    }
    super.dispose();
  }

  /// How much a blur of one point takes off detail a little bigger than a
  /// line of text, 32 points across: a Gaussian keeps exp(-2π²σ²/32²) of it.
  static const double _attenuation = 2 * math.pi * math.pi / (32 * 32);

  /// The blur at [t] of the way down the tail. What the eye follows is how
  /// sharp the page looks, so that is what eases from the full blur to none,
  /// without a kink at either end: where sharpness changes its rate at once,
  /// the eye sees a line.
  static double _profile(double t) {
    final floor = math.exp(-_attenuation * _blur * _blur);
    final kept = floor + (1 - floor) * _ease(t);
    return math.sqrt(-math.log(kept) / _attenuation);
  }

  /// How far down the tail the profile comes to [sigma].
  static double _depthOf(double sigma) {
    var low = 0.0, high = 1.0;
    for (var step = 0; step < 30; step++) {
      final middle = (low + high) / 2;
      if (_profile(middle) > sigma) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return (low + high) / 2;
  }

  /// The blur of band [index] at full strength.
  static double _bandBlur(int index) => _profile((index + 0.5) / _bands);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = theme.scaffoldBackgroundColor;
    final solidExtent = widget.solidExtent;
    const tail = _ScrollEdge.tail;
    final density = GlassStyle.densityOf(context);
    // Solid glass has a solid edge, which reads nothing of the page.
    final solid = GlassStyle.solidOf(context);
    // A phone that cannot keep up gets the edge of a single reading.
    final light = GlassStyle.tierOf(context) != GlassTier.full;
    if (density > _softUpTo || solid || light) {
      final veil = solid
          ? 1.0
          : _flatVeil + (0.95 - _flatVeil) * density.clamp(0.0, 1.0);
      final hairline = theme.brightness == Brightness.dark
          ? _darkHairline
          : _lightHairline;
      final line = 1 / MediaQuery.devicePixelRatioOf(context);
      return IgnorePointer(
        child: ValueListenableBuilder<double>(
          valueListenable: widget.strength,
          builder: (context, value, _) {
            if (value <= 0) return const SizedBox.shrink();
            return Stack(
              children: [
                if (!solid) _area(0, solidExtent, _blurOf(_blur * value)),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: solidExtent,
                  child: ColoredBox(
                    color: background.withValues(alpha: veil * value),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: solidExtent - line,
                  height: line,
                  child: ColoredBox(
                    key: const ValueKey('glass-scroll-edge-hairline'),
                    color: hairline.withValues(alpha: hairline.a * value),
                  ),
                ),
              ],
            );
          },
        ),
      );
    }
    return IgnorePointer(
      child: ValueListenableBuilder<double>(
        valueListenable: widget.strength,
        builder: (context, value, _) {
          if (value <= 0) return const SizedBox.shrink();
          final extent = solidExtent + tail;
          return BackdropGroup(
            child: Stack(
              children: [
                ..._shaders == null
                    ? _bandsOf(value)
                    : _fadesOf(
                        value,
                        _shaders,
                        MediaQuery.devicePixelRatioOf(context),
                      ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      // The veil eases out as the blur does, with no kink
                      // where it starts to fade or where it ends.
                      gradient: _easedFade(
                        background,
                        _veil * value,
                        start: solidExtent / extent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The levels, the weakest first and the strongest over it. Each covers
  /// the room from where the stronger one starts to let go to where it is
  /// gone itself, and lets go across the stretch the profile takes from its
  /// strength to the next one's. The edge sits at the top of the screen, and
  /// the shader counts in the screen's pixels: [ratio] turns points into
  /// them.
  List<Widget> _fadesOf(
    double value,
    List<FragmentShader> shaders,
    double ratio,
  ) {
    final solidExtent = widget.solidExtent;
    const tail = _ScrollEdge.tail;
    final depths = [for (final level in _levels) _depthOf(level)];
    double down(double depth) => solidExtent + depth * tail;
    return [
      // Every level reaches up to the top of the screen, under the stronger
      // ones: no level starts part way down, where its own edge could show,
      // and the shader counts from the same top whatever it is given.
      for (var index = _levels.length - 1; index >= 0; index--)
        _area(
          0,
          down(index + 1 < _levels.length ? depths[index + 1] : 1),
          GlassFade.filter(
            shaders[index],
            sigma: _levels[index] * value,
            from: down(depths[index]) * ratio,
            to:
                down(index + 1 < _levels.length ? depths[index + 1] : 1) *
                ratio,
          ),
        ),
    ];
  }

  List<Widget> _bandsOf(double value) {
    final solidExtent = widget.solidExtent;
    const step = _ScrollEdge.tail / _bands;
    return [
      _area(0, solidExtent, _blurOf(_blur * value)),
      for (var index = 0; index < _bands; index++)
        // The last band blurs by a fifth of a point: as if not at all, and
        // a pass less on every frame.
        if (_bandBlur(index) >= _slightest)
          _area(
            solidExtent + index * step,
            solidExtent + (index + 1) * step,
            _blurOf(_bandBlur(index) * value),
          ),
    ];
  }

  static ImageFilter _blurOf(double sigma) =>
      ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);

  static Widget _area(double top, double bottom, ImageFilter filter) =>
      Positioned(
        left: 0,
        right: 0,
        top: top,
        height: bottom - top,
        child: ClipRect(
          child: BackdropFilter.grouped(
            filter: filter,
            child: const SizedBox.expand(),
          ),
        ),
      );
}

/// Centres the title on the screen, like UIKit, and moves it aside only when
/// the buttons leave no room there.
class _TitleLayout extends SingleChildLayoutDelegate {
  _TitleLayout({
    required this.leading,
    required this.trailing,
    required this.textDirection,
  });

  final double leading;
  final double trailing;
  final TextDirection textDirection;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(0.0, constraints.maxWidth - leading - trailing),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final (left, right) = switch (textDirection) {
      TextDirection.ltr => (leading, trailing),
      TextDirection.rtl => (trailing, leading),
    };
    final centred = (size.width - childSize.width) / 2;
    final farthest = math.max(left, size.width - right - childSize.width);
    return Offset(
      centred.clamp(left, farthest),
      (size.height - childSize.height) / 2,
    );
  }

  @override
  bool shouldRelayout(_TitleLayout oldDelegate) =>
      oldDelegate.leading != leading ||
      oldDelegate.trailing != trailing ||
      oldDelegate.textDirection != textDirection;
}

/// The tab bar over a soft fade, so its labels stay readable and the page
/// does not show through below the bar.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    this.actionBar,
  });

  final List<GlassTab> tabs;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? actionBar;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    final Widget bar =
        actionBar ??
        (GlassPlatform.backend == GlassBackend.rendered
            ? RenderedGlassTabBar(
                key: const ValueKey('glass-tabs'),
                tabs: tabs,
                selectedIndex: selectedIndex,
                onSelected: onSelected,
              )
            : NativeGlassTabBar(
                key: const ValueKey('glass-tabs'),
                tabs: tabs,
                selectedIndex: selectedIndex,
                onSelected: onSelected,
              ));
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                // Eased in, with no kink where it starts, where a line
                // would show.
                gradient: _easedFade(background, 0.92, reverse: true),
              ),
            ),
          ),
        ),
        // The tab bar gives way to the actions, and comes back, the way a
        // glass panel settles: it comes up out of the page from a little
        // smaller, its glass reading the page all the way, which a fade
        // over it would stop. UIKit's tab bar is a view of its own that
        // this would not reach.
        if (GlassPlatform.backend == GlassBackend.rendered && !reduceMotion)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => GlassReveal(
              reveal: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.bottomCenter,
              children: [...previous, ?current],
            ),
            child: bar,
          )
        else
          bar,
      ],
    );
  }
}

/// The side menu as a card of glass that floats beside the screen's left
/// edge, as iOS 26's sidebars do: its top level with the top bar's buttons,
/// so it covers the menu button whole and the status bar stays in sight, a
/// gap from the edges, and every corner rounded.
class _GlassDrawer extends StatelessWidget {
  const _GlassDrawer({required this.child});

  final Widget child;

  /// The gap between the card and the screen's edges.
  static const _inset = 8.0;

  /// The height of the top bar's buttons, whose top the card starts at.
  static const _barButton = 44.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final safe = media.viewPadding;
    return Drawer(
      width: math.min(320.0, media.size.width - 64),
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      // The glass rounds its own corners. A rounded Material shape would clip
      // the platform view and flatten the material.
      shape: const RoundedRectangleBorder(),
      clipBehavior: Clip.none,
      child: Padding(
        // Level with the top of the bar's buttons, which UIKit centres a
        // little below the status bar, and at the bottom clear of most of the
        // home indicator, which may sit over the card's edge as it does over
        // any other glass.
        padding: EdgeInsets.fromLTRB(
          _inset + safe.left,
          safe.top +
              math.max(
                0.0,
                GlassPlatform.metrics.value.navigationBarCenter -
                    _barButton / 2,
              ),
          _inset,
          math.max(_inset, safe.bottom - 14),
        ),
        // Liquid glass, as iOS 26's sidebars are: the page shows through it,
        // not a panel's glass that holds it back.
        child: GlassPanel(
          radius: 28,
          clear: true,
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            removeBottom: true,
            removeLeft: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Smoothstep: from 0 to 1 over [t] from 0 to 1, flat at both ends.
double _ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// [color] at [alpha] down to nothing, top to bottom, held until [start] and
/// then eased out, with no kink anywhere for the eye to read as a line; with
/// [reverse], from nothing at the top up to [alpha] at the bottom.
LinearGradient _easedFade(
  Color color,
  double alpha, {
  double start = 0,
  bool reverse = false,
}) {
  const steps = 16;
  final colors = <Color>[];
  final stops = <double>[];
  if (start > 0 && !reverse) {
    colors.add(color.withValues(alpha: alpha));
    stops.add(0);
  }
  for (var index = 0; index <= steps; index++) {
    final t = index / steps;
    final shown = reverse ? _ease(t) : 1 - _ease(t);
    colors.add(color.withValues(alpha: alpha * shown));
    stops.add(start + (1 - start) * t);
  }
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: colors,
    stops: stops,
  );
}
