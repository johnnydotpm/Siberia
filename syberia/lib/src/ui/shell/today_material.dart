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
    final Widget badge;
    if (expressive) {
      badge = ShapeBadge(
        shape: _blockShape(tone),
        size: 40,
        color: colors.secondaryContainer,
        child: AppIcon(icon, size: 22, color: colors.onSecondaryContainer),
      );
    } else {
      final scheme = _blockScheme(context, tone);
      badge = Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(Corners.small),
        ),
        child: AppIcon(icon, size: 18, color: scheme.onPrimaryContainer),
      );
    }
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
              style: expressive
                  ? ExpressiveType.of(context).titleLarge
                  : theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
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
          // Of the normal size, its touch target the whole 48 points.
          TextButton(
            onPressed: onAll,
            style: TextButton.styleFrom(
              padding: const EdgeInsetsDirectional.only(start: 12, end: 6),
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
  }
}

/// The lesson now, or the next, or the days off under way, in a Material
/// design: the same content as the glass card's, drawn by its rules.
class _MaterialNowCard extends StatelessWidget {
  const _MaterialNowCard({required this.controller, required this.now});
  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final expressive = _TodayLook.of(context) == _TodayLook.expressive;
    final content = _NowContent.of(context, controller, now);
    if (content.holiday case final holiday?) {
      return expressive
          ? _ExpressiveHolidayCard(controller: controller, content: holiday)
          : _ClassicHolidayCard(controller: controller, content: holiday);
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
    return expressive
        ? _ExpressiveLessonCard(
            controller: controller,
            content: content,
            now: now,
          )
        : _ClassicLessonCard(
            controller: controller,
            content: content,
            now: now,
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

/// The lesson card of the Classic design: on the subject's colour, what it
/// is in a pill at the top, the day as rounded segments, and the lesson
/// after on a tonal row.
class _ClassicLessonCard extends StatelessWidget {
  const _ClassicLessonCard({
    required this.controller,
    required this.content,
    required this.now,
  });

  final AppController controller;
  final _NowContent content;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final featured = content.featured!;
    final lesson = featured.lesson;
    final palette = _subjectPalette(context, lesson.subject);
    final on = palette.foreground;
    final muted = _quieter(on, palette.background);
    final label = theme.textTheme.labelLarge;
    final after = content.after;
    return Material(
      key: const ValueKey('today-now-card'),
      color: palette.background,
      borderRadius: BorderRadius.circular(Corners.largeIncreased),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // The timetable opens at this lesson's day, not where it was left.
        onTap: () => controller.openTimetableDay(lesson.start),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Side by side while both fit; with large text one under the
              // other.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: on,
                      borderRadius: BorderRadius.circular(Corners.full),
                    ),
                    child: Text(
                      _capitalize(content.label),
                      style: label?.copyWith(color: palette.background),
                    ),
                  ),
                  Text(
                    content.when,
                    key: const ValueKey('today-now-when'),
                    style: label?.copyWith(
                      color: muted,
                      fontFeatures: _tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _WholeWords(
                      _SubjectScope.of(context, lesson.subject),
                      maxLines: 3,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: on,
                      ),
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
              // The day as a line; a single lesson on, as a bar of how far
              // along it is.
              if (content.timeline.length > 1 || content.current != null) ...[
                const SizedBox(height: 16),
                _ClassicDayLine(
                  key: const ValueKey('today-now-day'),
                  content: content,
                  now: now,
                  done: on.withValues(alpha: 0.18),
                ),
              ],
              if (content.left != null || content.right != null) ...[
                const SizedBox(height: 10),
                _CardBottom(
                  left: content.left,
                  right: content.right,
                  leftStyle: label?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: on,
                    fontFeatures: _tabular,
                  ),
                  rightStyle: theme.textTheme.bodyMedium?.copyWith(
                    color: muted,
                  ),
                ),
              ],
              if (after != null) ...[
                const SizedBox(height: 14),
                _NextRow(
                  subject: _SubjectScope.of(context, after.lesson.subject),
                  details: _NowContent.afterDetails(context, after),
                  dot: _subjectPalette(context, after.lesson.subject).accent,
                  background: on.withValues(alpha: 0.08),
                  foreground: on,
                  muted: _quieter(
                    on,
                    Color.alphaBlend(
                      on.withValues(alpha: 0.08),
                      palette.background,
                    ),
                  ),
                  radius: Corners.medium,
                  onTap: () => controller.openTimetableDay(after.lesson.start),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The day's lessons as rounded segments, a gap between: those over faint,
/// the one on filling up, those to come in their subjects' colours.
class _ClassicDayLine extends StatelessWidget {
  const _ClassicDayLine({
    required this.content,
    required this.now,
    required this.done,
    super.key,
  });

  final _NowContent content;
  final DateTime now;
  final Color done;

  @override
  Widget build(BuildContext context) {
    Color accent(_LessonBlock block) =>
        _subjectPalette(context, block.lesson.subject).accent;
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final (index, block) in content.timeline.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            Expanded(
              flex: block.count,
              child: SizedBox(
                height: 6,
                child: block == content.current
                    // The one on as Material's bar of 2024: the filled part,
                    // a gap, and the rest, gliding as the minutes pass.
                    ? _Gliding(
                        key: const ValueKey('today-now-progress'),
                        value: content.progress,
                        builder: (context, shown) => Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: (shown * 1000).round().clamp(1, 999),
                              child: _Pill(color: accent(block)),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              flex: ((1 - shown) * 1000).round().clamp(1, 999),
                              child: _Pill(
                                color: accent(block).withValues(alpha: 0.32),
                              ),
                            ),
                          ],
                        ),
                      )
                    : _Pill(
                        color: block.lesson.end.isAfter(now)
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

/// "Next ● Physics · 10:45 · room 204 ›": what comes after, a tap away.
class _NextRow extends StatelessWidget {
  const _NextRow({
    required this.subject,
    required this.details,
    required this.dot,
    required this.background,
    required this.foreground,
    required this.muted,
    required this.radius,
    required this.onTap,
    this.dotShape,
  });

  final String subject;
  final String details;
  final Color dot;
  final Color background;
  final Color foreground;
  final Color muted;
  final double radius;
  final VoidCallback onTap;

  /// The dot's shape in the Expressive design; a circle else.
  final ShapeBorder? dotShape;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: foreground);
    return Material(
      key: const ValueKey('today-now-next'),
      color: background,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Text(
                  context.tr('todayNext'),
                  style: style?.copyWith(color: muted),
                ),
                const SizedBox(width: 10),
                SizedBox.square(
                  dimension: dotShape == null ? 8 : 12,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: dot,
                      shape: dotShape ?? const CircleBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: subject,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      children: [
                        TextSpan(
                          text: ' · $details',
                          style: TextStyle(
                            fontWeight: FontWeight.w400,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                    maxLines: _glassLargeText(context) ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                AppIcon(Icons.chevron_right_rounded, size: 20, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The days off under way in the Classic design: on a warm card, how many
/// are left, how far along they are, and the first lesson after.
class _ClassicHolidayCard extends StatelessWidget {
  const _ClassicHolidayCard({required this.controller, required this.content});

  final AppController controller;
  final _HolidayContent content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = content.tone(theme.brightness);
    final on = tone.foreground;
    final muted = _quieter(on, tone.background);
    final label = theme.textTheme.labelLarge;
    final after = content.next;
    return Material(
      key: const ValueKey('today-now-card'),
      color: tone.background,
      borderRadius: BorderRadius.circular(Corners.largeIncreased),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: on,
                    borderRadius: BorderRadius.circular(Corners.full),
                  ),
                  child: Text(
                    content.name,
                    style: label?.copyWith(color: tone.background),
                  ),
                ),
                Text(
                  content.dates,
                  style: label?.copyWith(color: muted, fontFeatures: _tabular),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _WholeWords(
              content.countdown,
              key: const ValueKey('today-holiday-left'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: on,
              ),
            ),
            if (content.length > 1) ...[
              const SizedBox(height: 16),
              ExcludeSemantics(
                child: SizedBox(
                  height: 6,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: (content.fraction * 1000).round().clamp(1, 999),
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
                background: on.withValues(alpha: 0.08),
                foreground: on,
                muted: _quieter(
                  on,
                  Color.alphaBlend(on.withValues(alpha: 0.08), tone.background),
                ),
                radius: Corners.medium,
                onTap: () => controller.openTimetableDay(after.lesson.start),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The lesson card of the Expressive design: on the primary container, the
/// lesson's number on a cookie, the lesson on as a wavy line, the day as a
/// row of shapes, and the lesson after on a piece of the screen's colour.
class _ExpressiveLessonCard extends StatelessWidget {
  const _ExpressiveLessonCard({
    required this.controller,
    required this.content,
    required this.now,
  });

  final AppController controller;
  final _NowContent content;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final emphasized = ExpressiveType.of(context);
    final featured = content.featured!;
    final lesson = featured.lesson;
    final on = colors.onPrimaryContainer;
    final labelStyle = theme.textTheme.labelLarge?.copyWith(
      color: on,
      fontFeatures: _tabular,
    );
    final after = content.after;
    final number = featured.number;
    final current = content.kind == TodayNowKind.lesson;
    return Material(
      key: const ValueKey('today-now-card'),
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.extraLarge),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => controller.openTimetableDay(lesson.start),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final badge = number == null
                  ? null
                  : ShapeBadge(
                      key: const ValueKey('today-now-number'),
                      shape: ExpressiveShapes.cookie9,
                      size: 64,
                      color: colors.primary,
                      child: Text(
                        number,
                        style: _weighted(
                          emphasized.headlineSmall,
                          FontWeight.w700,
                        )?.copyWith(color: colors.onPrimary),
                      ),
                    );
              // Beside the number a long subject would break inside a word
              // on a narrow phone or with large text: there the number goes
              // above it and the subject takes the whole width.
              final stacked =
                  badge != null &&
                  (constraints.maxWidth - 64 - Space.large < 220 ||
                      _glassLargeText(context));
              final text = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_capitalize(content.label), style: labelStyle),
                  Text(
                    content.when,
                    key: const ValueKey('today-now-when'),
                    style: labelStyle?.copyWith(
                      color: _quieter(on, colors.primaryContainer, alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // A headline is large already: it grows to 1.5 times with
                  // large text, as Android 14 scales large text less than
                  // small.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.5,
                    child: _WholeWords(
                      _SubjectScope.of(context, lesson.subject),
                      maxLines: 3,
                      style: _weighted(
                        emphasized.headlineMedium,
                        FontWeight.w600,
                      )?.copyWith(color: on),
                    ),
                  ),
                  if (content.details.isNotEmpty)
                    Text(
                      content.details,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: on),
                    ),
                  // Whose lesson it is, under it: beside the number there
                  // is no room for it.
                  if (controller.profileMark(lesson.source) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.small),
                      child: _ProfileMark(lesson.source),
                    ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stacked) ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: badge,
                    ),
                    const SizedBox(height: Space.medium),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (badge != null && !stacked) ...[
                        badge,
                        const SizedBox(width: Space.large),
                      ],
                      Expanded(child: text),
                      if (lesson.substitution)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 8),
                          child: AppIcon(Icons.swap_horiz_rounded, color: on),
                        ),
                    ],
                  ),
                  if (current) ...[
                    const SizedBox(height: Space.large),
                    // On the coloured card the track takes the screen's
                    // colour.
                    _Gliding(
                      key: const ValueKey('today-now-progress'),
                      value: content.progress,
                      builder: (context, shown) => WavyProgressIndicator(
                        value: shown,
                        color: colors.primary,
                        trackColor: colors.surface,
                      ),
                    ),
                  ],
                  if (content.timeline.length > 1) ...[
                    const SizedBox(height: Space.large),
                    _ShapesDay(
                      key: const ValueKey('today-now-day'),
                      content: content,
                      now: now,
                    ),
                  ],
                  if (content.left != null || content.right != null) ...[
                    const SizedBox(height: Space.medium),
                    _CardBottom(
                      left: content.left,
                      right: content.right,
                      leftStyle: emphasized.labelLarge?.copyWith(
                        color: on,
                        fontFeatures: _tabular,
                      ),
                      rightStyle: theme.textTheme.bodyMedium?.copyWith(
                        color: on,
                      ),
                    ),
                  ],
                  if (after != null) ...[
                    const SizedBox(height: Space.large),
                    _NextRow(
                      subject: _SubjectScope.of(context, after.lesson.subject),
                      details: _NowContent.afterDetails(context, after),
                      dot: _subjectPalette(
                        context,
                        after.lesson.subject,
                      ).accent,
                      dotShape: ExpressiveShapes.cookie4,
                      background: colors.surfaceContainerLowest,
                      foreground: colors.onSurface,
                      muted: colors.onSurfaceVariant,
                      radius: Corners.largeIncreased,
                      onTap: () =>
                          controller.openTimetableDay(after.lesson.start),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The day's lessons as a row of shapes: those over filled faintly, the one
/// on a larger shape of the primary colour, those to come as outlines. A
/// double lesson is a pill twice as long.
class _ShapesDay extends StatelessWidget {
  const _ShapesDay({required this.content, required this.now, super.key});

  final _NowContent content;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final on = colors.onPrimaryContainer;
    const size = 14.0;
    return ExcludeSemantics(
      child: SizedBox(
        height: 20,
        child: Row(
          children: [
            for (final (index, block) in content.timeline.indexed) ...[
              if (index > 0) const SizedBox(width: 6),
              if (block == content.current)
                SizedBox.square(
                  dimension: 20,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: colors.primary,
                      shape: ExpressiveShapes.cookie4,
                    ),
                  ),
                )
              else
                Container(
                  width: size * block.count + 6 * (block.count - 1),
                  height: size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Corners.full),
                    color: block.lesson.end.isAfter(now)
                        ? null
                        : on.withValues(alpha: 0.38),
                    border: block.lesson.end.isAfter(now)
                        ? Border.all(color: on.withValues(alpha: 0.6), width: 2)
                        : null,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The days off under way in the Expressive design: on the tertiary
/// container, a sunny shape, how many days are left, how far along they are
/// as a wavy line, and the first lesson after.
class _ExpressiveHolidayCard extends StatelessWidget {
  const _ExpressiveHolidayCard({
    required this.controller,
    required this.content,
  });

  final AppController controller;
  final _HolidayContent content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final emphasized = ExpressiveType.of(context);
    final on = colors.onTertiaryContainer;
    final label = theme.textTheme.labelLarge?.copyWith(color: on);
    final after = content.next;
    return Material(
      key: const ValueKey('today-now-card'),
      color: colors.tertiaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.extraLarge),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: ShapeBadge(
                    shape: ExpressiveShapes.sunny,
                    size: 56,
                    color: colors.tertiary,
                    child: AppIcon(
                      content.school
                          ? Icons.beach_access_rounded
                          : Icons.event_busy_rounded,
                      color: colors.onTertiary,
                    ),
                  ),
                ),
                const SizedBox(width: Space.large),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(content.name, style: label),
                      Text(
                        content.dates,
                        style: label?.copyWith(
                          color: _quieter(
                            on,
                            colors.tertiaryContainer,
                            alpha: 0.8,
                          ),
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.medium),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.5,
              child: _WholeWords(
                content.countdown,
                key: const ValueKey('today-holiday-left'),
                style: _weighted(
                  emphasized.headlineMedium,
                  FontWeight.w600,
                )?.copyWith(color: on),
              ),
            ),
            if (content.length > 1) ...[
              const SizedBox(height: Space.large),
              WavyProgressIndicator(
                value: content.fraction,
                color: colors.tertiary,
                trackColor: colors.surface,
              ),
              const SizedBox(height: Space.small),
              Text(
                content.dayOf(context),
                style: theme.textTheme.bodyMedium?.copyWith(color: on),
              ),
            ],
            if (after != null) ...[
              const SizedBox(height: Space.large),
              _NextRow(
                subject: _SubjectScope.of(context, after.lesson.subject),
                details: content.nextDetails,
                dot: _subjectPalette(context, after.lesson.subject).accent,
                dotShape: ExpressiveShapes.cookie4,
                background: colors.surfaceContainerLowest,
                foreground: colors.onSurface,
                muted: colors.onSurfaceVariant,
                radius: Corners.largeIncreased,
                onTap: () => controller.openTimetableDay(after.lesson.start),
              ),
            ],
          ],
        ),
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
