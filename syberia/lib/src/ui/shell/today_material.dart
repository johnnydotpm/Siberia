part of '../app_shell.dart';

// Today in the Material designs, after the glass one: the lesson card, the
// headings of the blocks, drawn by Material 3's rules in Classic and by
// Material 3 Expressive's in Expressive. What they tell comes from the same
// content as the glass design's.

/// The scheme made from a block's tone, light or dark: its containers keep
/// their text readable, as any Material scheme's do.
ColorScheme _blockScheme(BuildContext context, (Color, Color) tone) {
  final brightness = Theme.of(context).brightness;
  return _blockSchemes[(tone.$1, brightness)] ??= ColorScheme.fromSeed(
    seedColor: tone.$1,
    brightness: brightness,
  );
}

final _blockSchemes = <(Color, Brightness), ColorScheme>{};

/// Each block's own shape in the Expressive design, so the headings tell
/// apart at a glance.
ShapeBorder _blockShape((Color, Color) tone) => switch (tone) {
  _GlassTones.news => ExpressiveShapes.sunny,
  _GlassTones.homework => ExpressiveShapes.cookie4,
  _GlassTones.events => ExpressiveShapes.clover4,
  _GlassTones.grades => ExpressiveShapes.flower,
  _GlassTones.messages => ExpressiveShapes.oval,
  _GlassTones.notices => ExpressiveShapes.pentagon,
  _GlassTones.meetings => ExpressiveShapes.softBurst,
  _ => ExpressiveShapes.circle,
};

/// A block's icon as its heading has it: on a square of its colour in
/// glass, on a container of its own tone in Classic, and on its own shape
/// in Expressive.
Widget _blockBadge(BuildContext context, IconData icon, (Color, Color) tone) {
  switch (_TodayLook.of(context)) {
    case _TodayLook.glass:
      return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _GlassTones.of(context, tone),
          borderRadius: BorderRadius.circular(7),
        ),
        child: AppIcon(icon, size: 16, color: Colors.white),
      );
    case _TodayLook.classic:
      final scheme = _blockScheme(context, tone);
      return Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(Corners.small),
        ),
        child: AppIcon(icon, size: 18, color: scheme.onPrimaryContainer),
      );
    case _TodayLook.expressive:
      final colors = Theme.of(context).colorScheme;
      return ShapeBadge(
        shape: _blockShape(tone),
        size: 40,
        color: colors.secondaryContainer,
        child: AppIcon(icon, size: 22, color: colors.onSecondaryContainer),
      );
  }
}

/// A heading's title in [room], beside its "All" of [allExtra] points
/// more than its text: whether "All" gives way to its chevron alone, as
/// the title's longest word would not fit beside it, and the title's style,
/// smaller rather than broken inside a word.
({TextStyle? style, bool compact}) _headingFit(
  BuildContext context, {
  required String text,
  required TextStyle? style,
  required double room,
  required bool hasAll,
  required double allExtra,
  double allMin = 0,
}) {
  if (!hasAll) {
    return (style: _fitWords(context, text, style, room), compact: false);
  }
  final all = math.max(
    allMin,
    _textWidth(
          context,
          context.tr('all'),
          Theme.of(context).textTheme.labelLarge ?? const TextStyle(),
        ) +
        allExtra,
  );
  final beside = _fitWords(context, text, style, room - all);
  if (identical(beside, style)) return (style: style, compact: false);
  // The chevron alone: an icon button of 48 points.
  return (style: _fitWords(context, text, style, room - 48), compact: true);
}

/// "All" as its chevron alone, for a heading short of room.
Widget _compactAll(BuildContext context, VoidCallback onAll) => IconButton(
  onPressed: onAll,
  tooltip: context.tr('all'),
  color: Theme.of(context).colorScheme.primary,
  icon: const AppIcon(Icons.chevron_right_rounded),
);

/// A block's title in the design on screen: its icon, the title, and
/// "All" or a note on the right.
class _TodayHeading extends StatelessWidget {
  const _TodayHeading(
    this.text, {
    required this.icon,
    required this.tone,
    this.count,
    this.note,
    this.onAll,
  });

  final String text;
  final IconData icon;
  final (Color, Color) tone;
  final int? count;
  final String? note;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final look = _TodayLook.of(context);
    if (look == _TodayLook.glass) {
      return _GlassHeading(
        text,
        icon: icon,
        tone: tone,
        count: count,
        note: note,
        onAll: onAll,
      );
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final expressive = look == _TodayLook.expressive;
    final muted = colors.onSurfaceVariant;
    final noteStyle = theme.textTheme.bodySmall?.copyWith(color: muted);
    // With large text the note goes under the title, which keeps its room.
    final noteUnder = note != null && _glassLargeText(context);
    final badge = _blockBadge(context, icon, tone);
    final titleStyle = expressive
        ? ExpressiveType.of(context).titleLarge
        : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    return LayoutBuilder(
      builder: (context, constraints) {
        final noteWidth = note == null || noteUnder
            ? 0.0
            : 8 +
                  math.min(
                    _textWidth(context, note!, noteStyle ?? const TextStyle()),
                    MediaQuery.sizeOf(context).width * 0.4,
                  );
        final fit = _headingFit(
          context,
          text: text,
          style: titleStyle,
          // The badge and the 12 after it.
          room: constraints.maxWidth - (expressive ? 52 : 44) - noteWidth,
          hasAll: onAll != null,
          // 18 of padding and the chevron of 20.
          allExtra: 38,
          allMin: 64,
        );
        final row = Row(
          children: [
            ExcludeSemantics(child: badge),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    text: text,
                    children: [
                      if (count != null)
                        TextSpan(
                          text: ' · $count',
                          style: TextStyle(
                            color: muted,
                            fontWeight: expressive ? null : FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fit.style,
                ),
              ),
            ),
            if (note != null && !noteUnder) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                ),
                child: Text(
                  note!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: noteStyle,
                ),
              ),
            ],
            if (onAll != null)
              fit.compact
                  ? _compactAll(context, onAll!)
                  // Of the normal size, its touch target the whole 48
                  // points.
                  : TextButton(
                      onPressed: onAll,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsetsDirectional.only(
                          start: 12,
                          end: 6,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(context.tr('all')),
                          const AppIcon(Icons.chevron_right_rounded, size: 20),
                        ],
                      ),
                    ),
          ],
        );
        if (!noteUnder) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row,
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: expressive ? 52 : 44,
                top: 2,
              ),
              child: Text(note!, style: noteStyle),
            ),
          ],
        );
      },
    );
  }
}

/// The lesson now, or the next, or the days off under way, in a Material
/// design: the same content as the glass card's, laid out as it is and drawn
/// by the design's rules.
class _MaterialNowCard extends StatelessWidget {
  const _MaterialNowCard({required this.controller, required this.now});
  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final expressive = _TodayLook.of(context) == _TodayLook.expressive;
    final content = _NowContent.of(context, controller, now);
    if (content.holiday case final holiday?) {
      return _MaterialHolidayCard(
        controller: controller,
        content: holiday,
        expressive: expressive,
      );
    }
    if (content.featured == null) {
      return expressive
          ? const _ExpressiveNothingCard()
          : _InfoCard(
              key: const ValueKey('today-now-card'),
              icon: Icons.free_breakfast_rounded,
              text: context.tr('todayNoUpcoming'),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            );
    }
    return _MaterialLessonCard(
      controller: controller,
      content: content,
      now: now,
      expressive: expressive,
    );
  }
}

/// The colours of [subject] on the lesson card.
({Color background, Color foreground, Color accent}) _subjectPalette(
  BuildContext context,
  String subject,
) => SubjectColors.colors(
  _SubjectScope.colorsOf(context).indexOf(subject),
  Theme.of(context).brightness,
);

/// The marks beside the subject: whose lesson it is in the view together,
/// and a substitution.
List<Widget> _lessonMarks(
  AppController controller,
  Lesson lesson,
  Color color,
) => [
  if (controller.profileMark(lesson.source) != null)
    Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, top: 6),
      child: _ProfileMark(lesson.source),
    ),
  if (lesson.substitution)
    Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, top: 4),
      child: AppIcon(Icons.swap_horiz_rounded, color: color),
    ),
];

/// [style] at [weight]: in Expressive by the font's axis, as its font draws
/// weights only so.
TextStyle? _strong(bool expressive, TextStyle? style, FontWeight weight) =>
    expressive ? _weighted(style, weight) : style?.copyWith(fontWeight: weight);

/// The card under the lesson or the days off, the same in both Material
/// designs but for its corners: Classic's round by 20 points, Expressive's
/// by 28 that spring in a little while it is held down, as the tiles' do.
class _NowCardShell extends StatelessWidget {
  const _NowCardShell({
    required this.expressive,
    required this.background,
    required this.child,
    this.onTap,
  });

  final bool expressive;
  final Color background;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (expressive) {
      return _SpringCard(
        materialKey: const ValueKey('today-now-card'),
        background: background,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        onTap: onTap,
        child: child,
      );
    }
    final padded = Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: child,
    );
    return Material(
      key: const ValueKey('today-now-card'),
      color: background,
      borderRadius: BorderRadius.circular(Corners.largeIncreased),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? padded : InkWell(onTap: onTap, child: padded),
    );
  }
}

/// What it is in a pill and when on its right, side by side while both fit;
/// with large text one under the other.
class _CardTop extends StatelessWidget {
  const _CardTop({
    required this.label,
    required this.when,
    required this.on,
    required this.background,
    required this.muted,
    required this.expressive,
    this.whenKey,
  });

  final String label;
  final String when;
  final Color on;
  final Color background;
  final Color muted;
  final bool expressive;
  final Key? whenKey;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final pill = expressive
        ? _weighted(ExpressiveType.of(context).labelLarge, FontWeight.w600)
        : style;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: on,
            borderRadius: BorderRadius.circular(Corners.full),
          ),
          child: Text(label, style: pill?.copyWith(color: background)),
        ),
        Text(
          when,
          key: whenKey,
          style: style?.copyWith(color: muted, fontFeatures: _tabular),
        ),
      ],
    );
  }
}

/// The lesson card of the Material designs, laid out as the glass one: on
/// the subject's colour, what it is in a pill at the top, the subject, the
/// day as rounded segments with the lesson on filling up, and the lesson
/// after on a tonal row. Expressive draws it rounder, in its emphasized
/// type, the lesson on as a wave and the next one's dot a cookie.
class _MaterialLessonCard extends StatelessWidget {
  const _MaterialLessonCard({
    required this.controller,
    required this.content,
    required this.now,
    required this.expressive,
  });

  final AppController controller;
  final _NowContent content;
  final DateTime now;
  final bool expressive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = expressive ? ExpressiveType.of(context) : theme.textTheme;
    final featured = content.featured!;
    final lesson = featured.lesson;
    final palette = _subjectPalette(context, lesson.subject);
    final on = palette.foreground;
    final muted = _quieter(on, palette.background);
    final after = content.after;
    return _NowCardShell(
      expressive: expressive,
      background: palette.background,
      // The timetable opens at this lesson's day, not where it was left.
      onTap: () => controller.openTimetableDay(lesson.start),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTop(
            label: _capitalize(content.label),
            when: content.when,
            whenKey: const ValueKey('today-now-when'),
            on: on,
            background: palette.background,
            muted: muted,
            expressive: expressive,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _WholeWords(
                  _SubjectScope.of(context, lesson.subject),
                  maxLines: 3,
                  style: _strong(
                    expressive,
                    type.headlineSmall,
                    FontWeight.w700,
                  )?.copyWith(color: on),
                ),
              ),
              ..._lessonMarks(controller, lesson, on),
            ],
          ),
          if (content.details.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              content.details,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ],
          // The day as a line; a single lesson on, as a bar of how far along
          // it is.
          if (content.timeline.length > 1 || content.current != null) ...[
            const SizedBox(height: 16),
            _DayLine(
              key: const ValueKey('today-now-day'),
              content: content,
              now: now,
              done: on.withValues(alpha: 0.18),
              wavy: expressive,
            ),
          ],
          if (content.left != null || content.right != null) ...[
            const SizedBox(height: 10),
            _CardBottom(
              left: content.left,
              right: content.right,
              leftStyle: _strong(
                expressive,
                type.labelLarge,
                FontWeight.w700,
              )?.copyWith(color: on, fontFeatures: _tabular),
              rightStyle: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ],
          if (after != null) ...[
            const SizedBox(height: 14),
            _NextRow(
              subject: _SubjectScope.of(context, after.lesson.subject),
              details: _NowContent.afterDetails(context, after),
              dot: _subjectPalette(context, after.lesson.subject).accent,
              on: on,
              background: palette.background,
              expressive: expressive,
              onTap: () => controller.openTimetableDay(after.lesson.start),
            ),
          ],
        ],
      ),
    );
  }
}

/// The day's lessons as rounded segments, a gap between: those over faint,
/// the one on filling up, those to come in their subjects' colours. With
/// [wavy], as Expressive draws them: thinner, the one on as a wave where it
/// is long enough for one.
class _DayLine extends StatelessWidget {
  const _DayLine({
    required this.content,
    required this.now,
    required this.done,
    required this.wavy,
    super.key,
  });

  final _NowContent content;
  final DateTime now;
  final Color done;
  final bool wavy;

  @override
  Widget build(BuildContext context) {
    Color accent(_LessonBlock block) =>
        _subjectPalette(context, block.lesson.subject).accent;
    Widget bar(Color color) => wavy
        ? Center(
            child: SizedBox(
              height: WavyProgressIndicator.thickness,
              width: double.infinity,
              child: _Pill(color: color),
            ),
          )
        : _Pill(color: color);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final (index, block) in content.timeline.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            Expanded(
              flex: block.count,
              child: SizedBox(
                height: wavy ? WavyProgressIndicator.height : 6,
                child: block == content.current
                    ? _Gliding(
                        key: const ValueKey('today-now-progress'),
                        value: content.progress,
                        builder: (context, shown) => wavy
                            ? LayoutBuilder(
                                builder: (context, constraints) =>
                                    WavyProgressIndicator(
                                      value: shown,
                                      color: accent(block),
                                      trackColor: accent(block)
                                          .withValues(alpha: 0.32),
                                      // Too short for a wave, Material's flat
                                      // bar.
                                      flat:
                                          constraints.maxWidth <
                                          2 * WavyProgressIndicator.wavelength,
                                    ),
                              )
                            // The one on as Material's bar of 2024: the filled
                            // part, a gap, and the rest, gliding as the minutes
                            // pass.
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    flex: (shown * 1000).round().clamp(1, 999),
                                    child: _Pill(color: accent(block)),
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    flex: ((1 - shown) * 1000).round().clamp(
                                      1,
                                      999,
                                    ),
                                    child: _Pill(
                                      color: accent(block)
                                          .withValues(alpha: 0.32),
                                    ),
                                  ),
                                ],
                              ),
                      )
                    : bar(
                        block.lesson.end.isAfter(now)
                            ? accent(block).withValues(alpha: 0.5)
                            : done,
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// How far a lesson is, gliding to a new value rather than jumping, as the
/// minutes pass or a sync moves the lesson: at once with Reduce Motion.
class _Gliding extends StatelessWidget {
  const _Gliding({required this.value, required this.builder, super.key});

  final double value;
  final Widget Function(BuildContext context, double shown) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: _motion(context, const Duration(milliseconds: 900)),
    curve: ExpressiveStyle.of(context)
        ? Easing.emphasizedDecelerate
        : Curves.easeInOut,
    builder: (context, shown, _) => builder(context, shown),
  );
}

/// [on] faded to [alpha] over [background], or less faded where a
/// subject's or a wallpaper's colours need it to read at 4.5:1.
Color _quieter(Color on, Color background, {double alpha = 0.78}) {
  double luminance(Color color) => color.computeLuminance() + 0.05;
  final back = luminance(background);
  for (var step = alpha; step < 1; step += 0.02) {
    final color = on.withValues(alpha: step);
    final front = luminance(Color.alphaBlend(color, background));
    if (math.max(front, back) / math.min(front, back) >= 4.5) return color;
  }
  return on;
}

/// A fully rounded bar of [color].
class _Pill extends StatelessWidget {
  const _Pill({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(Corners.full),
    ),
  );
}

/// The countdown on the left and when the day ends on the right, one under
/// the other when they do not fit side by side.
class _CardBottom extends StatelessWidget {
  const _CardBottom({
    required this.left,
    required this.right,
    required this.leftStyle,
    required this.rightStyle,
  });

  final String? left;
  final String? right;
  final TextStyle? leftStyle;
  final TextStyle? rightStyle;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 2,
    children: [
      if (left != null)
        _RollingText(
          left!,
          key: const ValueKey('today-now-left'),
          style: leftStyle,
        ),
      if (right != null) Text(right!, style: rightStyle),
    ],
  );
}

/// "Next ● Physics · 10:45 · room 204 ›": what comes after, a tap away, on a
/// faint layer of [on] over the card's [background]. Expressive's corners are
/// rounder, its dot a cookie and its weights by the font's axis.
class _NextRow extends StatelessWidget {
  const _NextRow({
    required this.subject,
    required this.details,
    required this.dot,
    required this.on,
    required this.background,
    required this.expressive,
    required this.onTap,
  });

  final String subject;
  final String details;
  final Color dot;
  final Color on;
  final Color background;
  final bool expressive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final layer = on.withValues(alpha: 0.08);
    final muted = _quieter(on, Color.alphaBlend(layer, background));
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(color: on);
    final large = _glassLargeText(context);
    final next = Text(
      context.tr('todayNext'),
      style: style?.copyWith(color: muted),
    );
    final dotBox = SizedBox.square(
      dimension: expressive ? 12 : 8,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: dot,
          shape: expressive ? ExpressiveShapes.cookie4 : const CircleBorder(),
        ),
      ),
    );
    final lesson = Text.rich(
      TextSpan(
        text: subject,
        style: _strong(expressive, const TextStyle(), FontWeight.w600),
        children: [
          TextSpan(
            text: ' · $details',
            style: _strong(
              expressive,
              TextStyle(color: muted),
              FontWeight.w400,
            ),
          ),
        ],
      ),
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return Material(
      key: const ValueKey('today-now-next'),
      color: layer,
      borderRadius: BorderRadius.circular(
        expressive ? Corners.largeIncreased : Corners.medium,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                if (large)
                  // With large text the lesson under "Next", so the row
                  // never runs past the card.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: next),
                            const SizedBox(width: 10),
                            dotBox,
                          ],
                        ),
                        lesson,
                      ],
                    ),
                  )
                else ...[
                  next,
                  const SizedBox(width: 10),
                  dotBox,
                  const SizedBox(width: 10),
                  Expanded(child: lesson),
                ],
                AppIcon(Icons.chevron_right_rounded, size: 20, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The days off under way in the Material designs, laid out as the lesson
/// card: on a warm card, their name in a pill and the dates, how many days
/// are left, how far along they are, and the first lesson after. Expressive
/// draws it rounder, in its emphasized type, how far along as a wave.
class _MaterialHolidayCard extends StatelessWidget {
  const _MaterialHolidayCard({
    required this.controller,
    required this.content,
    required this.expressive,
  });

  final AppController controller;
  final _HolidayContent content;
  final bool expressive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = expressive ? ExpressiveType.of(context) : theme.textTheme;
    final tone = content.tone(theme.brightness);
    final on = tone.foreground;
    final muted = _quieter(on, tone.background);
    final after = content.next;
    return _NowCardShell(
      expressive: expressive,
      background: tone.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTop(
            label: content.name,
            when: content.dates,
            on: on,
            background: tone.background,
            muted: muted,
            expressive: expressive,
          ),
          const SizedBox(height: 12),
          _WholeWords(
            content.countdown,
            key: const ValueKey('today-holiday-left'),
            style: _strong(
              expressive,
              type.headlineSmall,
              FontWeight.w700,
            )?.copyWith(color: on),
          ),
          if (content.length > 1) ...[
            const SizedBox(height: 16),
            ExcludeSemantics(
              child: expressive
                  ? WavyProgressIndicator(
                      value: content.fraction,
                      color: tone.accent,
                      trackColor: on.withValues(alpha: 0.16),
                    )
                  : SizedBox(
                      height: 6,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: (content.fraction * 1000).round().clamp(
                              1,
                              999,
                            ),
                            child: _Pill(color: tone.accent),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            flex: ((1 - content.fraction) * 1000).round().clamp(
                              1,
                              999,
                            ),
                            child: _Pill(color: on.withValues(alpha: 0.16)),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Text(
              content.dayOf(context),
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ],
          if (after != null) ...[
            const SizedBox(height: 14),
            _NextRow(
              subject: _SubjectScope.of(context, after.lesson.subject),
              details: content.nextDetails,
              dot: _subjectPalette(context, after.lesson.subject).accent,
              on: on,
              background: tone.background,
              expressive: expressive,
              onTap: () => controller.openTimetableDay(after.lesson.start),
            ),
          ],
        ],
      ),
    );
  }
}

/// No lesson ahead at all, in the Expressive design: a cup on a soft burst.
class _ExpressiveNothingCard extends StatelessWidget {
  const _ExpressiveNothingCard();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('today-now-card'),
      color: _glassCardColor(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.extraLarge),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.large),
        child: Row(
          children: [
            ExcludeSemantics(
              child: ShapeBadge(
                shape: ExpressiveShapes.softBurst,
                size: 48,
                color: colors.secondaryContainer,
                child: AppIcon(
                  Icons.free_breakfast_rounded,
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(width: Space.large),
            Expanded(
              child: Text(
                context.tr('todayNoUpcoming'),
                style: ExpressiveType.of(context).titleMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
