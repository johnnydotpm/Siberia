part of '../app_shell.dart';

/// How long things on screen take to move, and how, close to iOS.
abstract final class _Motion {
  /// Rows coming and going.
  static const list = Duration(milliseconds: 250);

  /// A day or a week sliding in.
  static const page = Duration(milliseconds: 300);

  static const curve = Curves.easeInOutCubic;
}

/// Whether the system asks for less motion.
bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [duration], or none when the system asks for less motion: then things
/// change at once.
Duration _motion(BuildContext context, Duration duration) =>
    _reduceMotion(context) ? Duration.zero : duration;

/// Expressive's spring for what fades, grows and shrinks: the default
/// effects spring, which never overshoots.
final _effectsSpring = SpringCurve(Springs.defaultEffects);

/// How long rows take to come and go: the effects spring's time in the
/// Expressive design, and none when the system asks for less motion.
Duration _listMotion(BuildContext context) => _motion(
  context,
  ExpressiveStyle.of(context) ? _effectsSpring.duration : _Motion.list,
);

/// The curve rows come and go on: the effects spring in the Expressive
/// design.
Curve _motionCurve(BuildContext context) =>
    ExpressiveStyle.of(context) ? _effectsSpring : _Motion.curve;

/// Text whose changed part rolls when it changes, as numbers do in iOS: the
/// old digits slide up and away, the new ones come in from below, and the
/// rest stays still. "In 17 min" to "In 16 min" rolls only the 7. At rest,
/// when the system asks for less motion, and when the text takes more than
/// a line, it is plain text.
class _RollingText extends StatefulWidget {
  const _RollingText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle? style;

  @override
  State<_RollingText> createState() => _RollingTextState();
}

class _RollingTextState extends State<_RollingText>
    with SingleTickerProviderStateMixin {
  late final _roll = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  late final _curve = CurvedAnimation(
    parent: _roll,
    curve: Curves.easeOutCubic,
  );

  /// The text rolling away; null at rest.
  String? _from;

  /// Counts the rolls, so one cut short by the next does not end it.
  var _rolls = 0;

  @override
  void didUpdateWidget(_RollingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text) return;
    if (_reduceMotion(context)) {
      _from = null;
      _roll.value = 1;
      return;
    }
    _from = oldWidget.text;
    final roll = ++_rolls;
    _roll.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted && roll == _rolls) setState(() => _from = null);
    });
  }

  @override
  void dispose() {
    _curve.dispose();
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = _from;
    final text = widget.text;
    if (from == null) return Text(text, style: widget.style);
    // What the two have in common at either end stays; the middle rolls.
    final old = from.characters.toList();
    final now = text.characters.toList();
    var start = 0;
    while (start < old.length &&
        start < now.length &&
        old[start] == now[start]) {
      start++;
    }
    var end = 0;
    while (end < old.length - start &&
        end < now.length - start &&
        old[old.length - 1 - end] == now[now.length - 1 - end]) {
      end++;
    }
    final prefix = now.take(start).join();
    final suffix = now.skip(now.length - end).join();
    final leaving = old.sublist(start, old.length - end).join();
    final coming = now.sublist(start, now.length - end).join();
    // The roll is a line: where the text wraps, a long countdown with large
    // text, it would run past its card for the roll and then jump back.
    return LayoutBuilder(
      builder: (context, constraints) =>
          _lineWidth(context, [prefix, coming, suffix]) > constraints.maxWidth
          ? Text(text, style: widget.style)
          : _rolling(prefix, leaving, coming, suffix, label: text),
    );
  }

  /// How wide [pieces] are side by side, each laid out as its own [Text].
  double _lineWidth(BuildContext context, List<String> pieces) {
    var style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (MediaQuery.boldTextOf(context)) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    var width = 0.0;
    for (final piece in pieces) {
      if (piece.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: piece, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      )..layout();
      width += painter.width;
      painter.dispose();
    }
    return width;
  }

  /// [leaving] slides up and away, [coming] in from below, between the
  /// [prefix] and [suffix] that stay; [label] is read out.
  Widget _rolling(
    String prefix,
    String leaving,
    String coming,
    String suffix, {
    required String label,
  }) {
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _curve,
            builder: (context, _) {
              final t = _curve.value;
              return Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (prefix.isNotEmpty) Text(prefix, style: widget.style),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FractionalTranslation(
                        translation: Offset(0, 1 - t),
                        child: Opacity(
                          opacity: t,
                          child: Text(coming, style: widget.style),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        child: FractionalTranslation(
                          translation: Offset(0, -t),
                          child: Opacity(
                            opacity: 1 - t,
                            child: Text(leaving, style: widget.style),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (suffix.isNotEmpty) Text(suffix, style: widget.style),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A progress bar that glides to a new value rather than jumping, as the
/// minutes of a lesson pass.
class _GlidingProgress extends StatelessWidget {
  const _GlidingProgress({
    required this.value,
    required this.minHeight,
    required this.color,
    required this.backgroundColor,
    this.radius = 4,
  });

  final double value;
  final double minHeight;
  final Color color;
  final Color backgroundColor;
  final double radius;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: _motion(context, const Duration(milliseconds: 900)),
    curve: Curves.easeInOut,
    builder: (context, shown, _) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: LinearProgressIndicator(
        value: shown,
        minHeight: minHeight,
        color: color,
        backgroundColor: backgroundColor,
      ),
    ),
  );
}

/// A column whose children come and go smoothly: a new one unfolds and
/// fades in, one taken out fades and folds away, and the rest slide into
/// place. Children are told apart by their keys, which must be unique.
///
/// The first build shows everything as it is; only later changes move.
class _AnimatedColumn extends StatefulWidget {
  const _AnimatedColumn({required this.children, this.spacing = 0, super.key});

  final List<Widget> children;

  /// The room above each child but the first.
  final double spacing;

  @override
  State<_AnimatedColumn> createState() => _AnimatedColumnState();
}

class _ColumnEntry {
  _ColumnEntry(this.widget, this.controller)
    : size = CurvedAnimation(parent: controller, curve: _Motion.curve);

  Widget widget;
  final AnimationController controller;
  final CurvedAnimation size;

  /// Taken out, and folding away.
  bool leaving = false;

  /// The room above it, kept while it leaves.
  double gap = 0;

  void dispose() {
    size.dispose();
    controller.dispose();
  }
}

class _AnimatedColumnState extends State<_AnimatedColumn>
    with TickerProviderStateMixin {
  var _entries = <_ColumnEntry>[];

  _ColumnEntry _entry(Widget child, {required bool shown}) {
    assert(child.key != null, 'Each child needs a key.');
    final entry = _ColumnEntry(
      child,
      AnimationController(
        vsync: this,
        duration: _Motion.list,
        value: shown ? 1 : 0,
      ),
    );
    entry.controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && entry.leaving) {
        _drop(entry);
      }
    });
    return entry;
  }

  /// Done folding away: out of the column.
  void _drop(_ColumnEntry entry) {
    if (!mounted) return;
    setState(() => _entries.remove(entry));
    // Not from within its own listener.
    WidgetsBinding.instance.addPostFrameCallback((_) => entry.dispose());
  }

  @override
  void initState() {
    super.initState();
    _entries = [
      for (final child in widget.children) _entry(child, shown: true),
    ];
  }

  @override
  void didUpdateWidget(_AnimatedColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    final animate = !_reduceMotion(context);
    final keys = {for (final child in widget.children) child.key};
    assert(keys.length == widget.children.length, 'Keys must be unique.');
    final byKey = {for (final entry in _entries) entry.widget.key: entry};
    // One taken out stays where it was: after the child it followed.
    final after = <Key?, List<_ColumnEntry>>{};
    final gone = <_ColumnEntry>[];
    Key? last;
    for (final entry in _entries) {
      final key = entry.widget.key;
      if (keys.contains(key)) {
        last = key;
        continue;
      }
      if (!animate) {
        gone.add(entry);
        continue;
      }
      after.putIfAbsent(last, () => []).add(entry);
      if (!entry.leaving) {
        entry.leaving = true;
        entry.controller.reverse();
      }
    }
    final next = <_ColumnEntry>[...?after[null]];
    for (final child in widget.children) {
      var entry = byKey[child.key];
      if (entry == null) {
        entry = _entry(child, shown: !animate);
        if (animate) entry.controller.forward();
      } else {
        entry.widget = child;
        if (entry.leaving) {
          // Back before it was gone.
          entry.leaving = false;
          entry.controller.forward();
        }
      }
      next.add(entry);
      next.addAll(after[child.key] ?? const []);
    }
    _entries = next;
    if (gone.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final entry in gone) {
          entry.dispose();
        }
      });
    }
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var shown = 0;
    for (final entry in _entries) {
      if (!entry.leaving) entry.gap = shown++ == 0 ? 0.0 : widget.spacing;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _entries)
          KeyedSubtree(
            key: ValueKey(('slot', entry.widget.key)),
            child: IgnorePointer(
              // On its way out, it takes no taps.
              ignoring: entry.leaving,
              child: _Unfold(
                size: entry.size,
                opacity: entry.controller,
                child: AnimatedPadding(
                  duration: _listMotion(context),
                  curve: _motionCurve(context),
                  padding: EdgeInsets.only(top: entry.gap),
                  child: entry.widget,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// [child] unfolding to its height and fading in as [size] and [opacity]
/// run from 0 to 1, from the top down. Fully there, it is the child itself,
/// with no clip and no layer of its own, which a row at rest would otherwise
/// cost on every frame of a scroll.
class _Unfold extends AnimatedWidget {
  const _Unfold({
    required Animation<double> size,
    required this.opacity,
    required this.child,
  }) : super(listenable: size);

  final Animation<double> opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shown = (listenable as Animation<double>).value.clamp(0.0, 1.0);
    return ClipRect(
      clipBehavior: shown < 1 ? Clip.hardEdge : Clip.none,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: shown,
        child: _LightOpacity(
          opacity: opacity.value.clamp(0.0, 1.0),
          child: child,
        ),
      ),
    );
  }
}

/// [child] fading in as [opacity] runs from 0 to 1, with no layer of its
/// own once it is fully there.
class _Fade extends AnimatedWidget {
  const _Fade({required Animation<double> opacity, required this.child})
    : super(listenable: opacity);

  final Widget child;

  @override
  Widget build(BuildContext context) => _LightOpacity(
    opacity: (listenable as Animation<double>).value.clamp(0.0, 1.0),
    child: child,
  );
}

/// Opacity that is no layer at all when its child shows fully or not at
/// all. The framework's own is a layer whenever anything shows, which every
/// row at rest would cost on every frame of a scroll.
class _LightOpacity extends SingleChildRenderObjectWidget {
  const _LightOpacity({required this.opacity, super.child});

  final double opacity;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLightOpacity(opacity);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderLightOpacity).opacity = opacity;
  }
}

class _RenderLightOpacity extends RenderProxyBox {
  _RenderLightOpacity(double opacity)
    : _alpha = Color.getAlphaFromOpacity(opacity);

  int _alpha;

  set opacity(double value) {
    final alpha = Color.getAlphaFromOpacity(value);
    if (alpha == _alpha) return;
    final layered = _layered;
    final visible = _alpha > 0;
    _alpha = alpha;
    if (layered != _layered) markNeedsCompositingBitsUpdate();
    // Gone, it is gone for screen readers too, as with the framework's own.
    if (visible != (_alpha > 0)) markNeedsSemanticsUpdate();
    markNeedsPaint();
  }

  /// Only part of the way there takes a layer to fade in.
  bool get _layered => _alpha > 0 && _alpha < 255;

  @override
  bool get alwaysNeedsCompositing => child != null && _layered;

  @override
  bool paintsChild(RenderBox child) => _alpha > 0;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || _alpha == 0) {
      layer = null;
      return;
    }
    if (_alpha == 255) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushOpacity(
      offset,
      _alpha,
      super.paint,
      oldLayer: layer as OpacityLayer?,
    );
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (child != null && _alpha > 0) visitor(child!);
  }
}

/// Grey shapes where content is about to be, breathing gently, as in iOS,
/// instead of a spinner. Still when the system asks for less motion.
class _Skeleton extends StatefulWidget {
  const _Skeleton({required this.child, super.key});

  /// Made of [_Bone]s.
  final Widget child;

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduceMotion(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FadeTransition(opacity: _pulse, child: widget.child),
  );
}

/// One grey shape of a [_Skeleton]: a line of text, a circle, a card.
class _Bone extends StatelessWidget {
  const _Bone({this.width, this.height = 12, this.radius = 6});

  /// The whole width when null.
  final double? width;
  final double height;
  final double radius;

  const _Bone.circle(double size)
    : width = size,
      height = size,
      radius = size / 2;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Rows of messages about to load: an avatar and two lines each.
class _MessageRowsSkeleton extends StatelessWidget {
  const _MessageRowsSkeleton();
  static const rows = 4;

  @override
  Widget build(BuildContext context) => _Skeleton(
    child: Column(
      children: [
        for (var index = 0; index < rows; index++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Bone.circle(40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 3),
                      FractionallySizedBox(
                        widthFactor: const [0.5, 0.65, 0.4, 0.55][index % 4],
                        child: const _Bone(height: 13),
                      ),
                      const SizedBox(height: 8),
                      FractionallySizedBox(
                        widthFactor: const [0.85, 0.7, 0.9, 0.75][index % 4],
                        child: const _Bone(height: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Lines of text about to load, as in a paragraph.
class _TextSkeleton extends StatelessWidget {
  const _TextSkeleton();
  static const lines = 6;

  @override
  Widget build(BuildContext context) => _Skeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < lines; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          FractionallySizedBox(
            // The last line of a paragraph stops short.
            widthFactor: index == lines - 1
                ? 0.45
                : const [1.0, 0.94, 0.97, 0.9][index % 4],
            child: const _Bone(height: 14),
          ),
        ],
      ],
    ),
  );
}

/// Lessons of a day about to load: a time rail and a card each.
class _LessonsSkeleton extends StatelessWidget {
  const _LessonsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _Skeleton(
    child: Column(
      children: [
        for (var index = 0; index < 5; index++)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _TimetableTimeline._axisWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 4),
                      _Bone(width: 36),
                      SizedBox(height: 6),
                      _Bone(width: 28, height: 10),
                    ],
                  ),
                ),
                Expanded(child: _Bone(height: 72, radius: 14)),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The app's pages, one shown at a time, as an [IndexedStack] keeps them,
/// with Material's fade through between them when [animate]: the page left
/// fades out in the first 30% of 300 ms, the one opened fades in over the
/// rest as it grows from 92%. Only the page on screen has running tickers.
class _TabSwitch extends StatefulWidget {
  const _TabSwitch({
    required this.index,
    required this.children,
    required this.animate,
  });

  final int index;
  final List<Widget> children;
  final bool animate;

  @override
  State<_TabSwitch> createState() => _TabSwitchState();
}

class _TabSwitchState extends State<_TabSwitch>
    with SingleTickerProviderStateMixin {
  late final _switch = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  late final Animation<double> _out = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(
      parent: _switch,
      curve: const Interval(0, 0.3, curve: Easing.emphasizedAccelerate),
    ),
  );
  late final Animation<double> _in = CurvedAnimation(
    parent: _switch,
    curve: const Interval(0.3, 1, curve: Easing.emphasizedDecelerate),
  );
  late final Animation<double> _grow = Tween<double>(
    begin: 0.92,
    end: 1,
  ).animate(_in);

  /// The page fading out, while it does.
  int? _previous;

  @override
  void initState() {
    super.initState();
    _switch.addStatusListener((status) {
      if (status == AnimationStatus.completed && _previous != null) {
        setState(() => _previous = null);
      }
    });
  }

  @override
  void didUpdateWidget(_TabSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    if (!widget.animate || _reduceMotion(context)) {
      _previous = null;
      _switch.value = 1;
      return;
    }
    _previous = oldWidget.index;
    _switch.forward(from: 0);
  }

  @override
  void dispose() {
    _switch.dispose();
    super.dispose();
  }

  /// Whether the page [index] is out of sight: neither open nor still
  /// fading out. The one left is gone once it has faded, in the first 30%.
  bool _hidden(int index) =>
      index != widget.index && (index != _previous || _switch.value >= 0.3);

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (index, child) in widget.children.indexed)
        // The same wrappers around every page at every moment, so none
        // loses its state as it comes and goes.
        AnimatedBuilder(
          animation: _switch,
          builder: (context, page) =>
              Offstage(offstage: _hidden(index), child: page),
          child: IgnorePointer(
            ignoring: index != widget.index,
            child: TickerMode(
              enabled: index == widget.index,
              child: FadeTransition(
                opacity: index == widget.index
                    ? _in
                    : index == _previous
                    ? _out
                    : kAlwaysCompleteAnimation,
                child: ScaleTransition(
                  scale: index == widget.index
                      ? _grow
                      : kAlwaysCompleteAnimation,
                  child: child,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Material's fade through for one piece of a page as its key changes: the
/// old fades out in the first 35% of the time, the new fades in after it,
/// so the two never show over one another. At once when the system asks
/// for less motion.
class _FadeThroughSwitcher extends StatelessWidget {
  const _FadeThroughSwitcher({required this.child, super.key});

  final Widget child;

  /// The new one's curve: still for the first 35%, then in.
  static const inCurve = Interval(0.35, 1, curve: Easing.emphasizedDecelerate);

  /// The old one's, run backwards: out in the first 35%.
  static const outCurve = Interval(0.65, 1, curve: Easing.emphasizedAccelerate);

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: _motion(context, const Duration(milliseconds: 250)),
    switchInCurve: inCurve,
    switchOutCurve: outCurve,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [...previous, ?current],
    ),
    child: child,
  );
}

/// Content that fades in afresh when what it shows is changed by hand, as
/// a semester, a period or a day is picked. Each item of a page fades on
/// the one animation, so a list stays lazy: an item scrolled to later does
/// not flash.
mixin _ContentFade<T extends StatefulWidget> on State<T>, TickerProvider {
  late final AnimationController _contentFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );
  late final Animation<double> _contentOpacity = CurvedAnimation(
    parent: _contentFade,
    curve: Easing.emphasizedDecelerate,
  );

  /// Fades the content in again, or does nothing when the system asks for
  /// less motion.
  void refade() {
    if (_reduceMotion(context)) return;
    _contentFade.forward(from: 0);
  }

  /// [child], fading with the rest of the content.
  Widget fading(Widget child) =>
      FadeTransition(opacity: _contentOpacity, child: child);

  @override
  void dispose() {
    _contentFade.dispose();
    super.dispose();
  }
}
