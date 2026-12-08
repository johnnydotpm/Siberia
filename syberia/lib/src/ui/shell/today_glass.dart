part of '../app_shell.dart';

// Today in the glass design: a card for the lesson now tinted in its
// subject's colour, the figures as small widgets, and the lists grouped on
// one card each, as the system's own apps have them.

/// The radius of the glass design's cards on Today.
const double _glassCardRadius = 26;

/// The tones of the section icons: the system's own, light and dark.
abstract final class _GlassTones {
  static const news = (Color(0xFF5856D6), Color(0xFF5E5CE6));
  static const homework = (Color(0xFFFF9500), Color(0xFFFF9F0A));
  static const events = (Color(0xFFFF3B30), Color(0xFFFF453A));
  static const grades = (Color(0xFF34C759), Color(0xFF30D158));
  static const messages = (Color(0xFF007AFF), Color(0xFF0A84FF));
  static const notices = (Color(0xFFAF52DE), Color(0xFFBF5AF2));
  static const meetings = (Color(0xFF30B0C7), Color(0xFF40C8E0));
  static const excuse = (Color(0xFFFF2D55), Color(0xFFFF375F));

  static Color of(BuildContext context, (Color, Color) tone) =>
      Theme.of(context).brightness == Brightness.dark ? tone.$2 : tone.$1;
}

Color _glassCardColor(BuildContext context) =>
    Theme.of(context).cardTheme.color ??
    Theme.of(context).colorScheme.surfaceContainerLowest;

/// Whether the text is so large that Today's widgets go one under another.
bool _glassLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.35;

/// A section's title in the glass design: its icon on a square of its
/// colour, the title, and "All" or a note on the right.
class _GlassHeading extends StatelessWidget {
  const _GlassHeading(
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
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final noteStyle = theme.textTheme.bodySmall?.copyWith(color: muted);
    // With large text the note goes under the title, which keeps its room.
    final noteUnder = note != null && _glassLargeText(context);
    final titleStyle = theme.textTheme.titleLarge?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
    );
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
          room: constraints.maxWidth - 8 - 34 - noteWidth,
          hasAll: onAll != null,
          // A compact TextButton: 56 wide at least (Material's 64 less
          // 8), and 10 of padding before its text.
          allExtra: 10,
          allMin: 56,
        );
        final row = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              _blockBadge(context, icon, tone),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: text,
                    children: [
                      if (count != null)
                        TextSpan(
                          text: ' · $count',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fit.style,
                ),
              ),
              if (note != null && !noteUnder) ...[
                const SizedBox(width: 8),
                // At the end of the row, in at most two fifths of it.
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
              if (onAll != null && fit.compact)
                _compactAll(context, onAll!)
              else if (onAll != null)
                TextButton(
                  onPressed: onAll,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsetsDirectional.only(
                      start: 10,
                      end: 0,
                    ),
                  ),
                  child: Text(context.tr('all')),
                ),
            ],
          ),
        );
        if (!noteUnder) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row,
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 38, top: 2),
              child: Text(note!, style: noteStyle),
            ),
          ],
        );
      },
    );
  }
}

/// The lesson now, or the next, or the days off under way, on a card of the
/// subject's colour: the day's lessons as a line of segments under it, and
/// what comes after it below.
class _GlassNowCard extends StatelessWidget {
  const _GlassNowCard({required this.controller, required this.now});
  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = _NowContent.of(context, controller, now);
    final holiday = content.holiday;
    if (holiday != null) {
      return _GlassHolidayCard(controller: controller, content: holiday);
    }
    final featured = content.featured;
    if (featured == null) {
      return _InfoCard(
        key: const ValueKey('today-now-card'),
        icon: Icons.free_breakfast_rounded,
        text: context.tr('todayNoUpcoming'),
        color: theme.colorScheme.onSurfaceVariant,
      );
    }
    final lesson = featured.lesson;
    final palette = _palette(context, lesson.subject);
    String subjectOf(_LessonBlock block) =>
        _SubjectScope.of(context, block.lesson.subject);
    final label = content.label;
    final when = content.when;
    final left = content.left;
    final right = content.right;
    final after = content.after;
    final timeline = content.timeline;
    final muted = palette.foreground.withValues(alpha: 0.74);
    final details = content.details;

    return _GlassTintedCard(
      key: const ValueKey('today-now-card'),
      background: palette.background,
      onTap: () => controller.openTimetableDay(lesson.start),
      children: [
        _GlassCardTop(
          label: label,
          when: when,
          accent: palette.accent,
          muted: muted,
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              // A long subject smaller rather than broken inside a word.
              child: _WholeWords(
                subjectOf(featured),
                maxLines: 3,
                style: _glassTitleStyle(context, palette.foreground),
              ),
            ),
            if (controller.profileMark(lesson.source) != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, top: 8),
                child: _ProfileMark(lesson.source),
              ),
            if (lesson.substitution)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, top: 6),
                child: AppIcon(
                  Icons.swap_horiz_rounded,
                  color: palette.foreground,
                ),
              ),
          ],
        ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            details,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontSize: 15,
              color: muted,
            ),
          ),
        ],
        if (timeline.length > 1) ...[
          const SizedBox(height: 16),
          _GlassDayLine(
            key: const ValueKey('today-now-day'),
            blocks: timeline,
            now: now,
            current: content.current,
            progress: content.progress,
            foreground: palette.foreground,
          ),
        ],
        if (left != null || right != null) ...[
          const SizedBox(height: 8),
          _GlassCardBottom(
            left: left,
            right: right,
            accent: palette.accent,
            muted: muted,
          ),
        ],
        if (after != null) ...[
          const SizedBox(height: 14),
          _GlassNextPill(
            label: context.tr('todayNext'),
            subject: subjectOf(after),
            details: _NowContent.afterDetails(context, after),
            dot: _palette(context, after.lesson.subject).accent,
            onTap: () => controller.openTimetableDay(after.lesson.start),
          ),
        ],
      ],
    );
  }

  ({Color background, Color foreground, Color accent}) _palette(
    BuildContext context,
    String subject,
  ) => SubjectColors.colors(
    _SubjectScope.colorsOf(context).indexOf(subject),
    Theme.of(context).brightness,
  );
}

/// The school's or the class's days off under way today, if any.
FreeDay? _glassHoliday(List<FreeDay> days, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return (days
          .where(
            (day) =>
                day.wholeDays &&
                day.kind != FreeDayKind.teacher &&
                day.covers(today),
          )
          .toList()
        ..sort((a, b) => a.from.compareTo(b.from)))
      .firstOrNull;
}

TextStyle? _glassTitleStyle(BuildContext context, Color color) =>
    Theme.of(context).textTheme.headlineMedium?.copyWith(
      fontSize: 30,
      height: 1.2,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
      color: color,
    );

/// A card of one colour, rounded as the glass design's cards on Today.
class _GlassTintedCard extends StatelessWidget {
  const _GlassTintedCard({
    required this.background,
    required this.children,
    this.onTap,
    super.key,
  });

  final Color background;
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
    borderRadius: BorderRadius.circular(_glassCardRadius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// "NOW · LESSON 2 OF 6" and the time on its right.
class _GlassCardTop extends StatelessWidget {
  const _GlassCardTop({
    required this.label,
    required this.when,
    required this.accent,
    required this.muted,
  });

  final String label;
  final String when;
  final Color accent;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    // Side by side while both fit; with large text the time goes under.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      runSpacing: 2,
      children: [
        Text(
          label.toUpperCase(),
          style: style?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: accent,
          ),
        ),
        Text(
          when,
          key: const ValueKey('today-now-when'),
          style: style?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: muted,
            fontFeatures: _tabular,
          ),
        ),
      ],
    );
  }
}

/// The countdown on the left and when the day ends on the right.
class _GlassCardBottom extends StatelessWidget {
  const _GlassCardBottom({
    required this.left,
    required this.right,
    required this.accent,
    required this.muted,
  });

  final String? left;
  final String? right;
  final Color accent;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    // Side by side while both fit; with large text one under the other.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 2,
      children: [
        if (left != null)
          // "In 17 min" rolls to 16, as numbers do in iOS.
          _RollingText(
            left!,
            key: const ValueKey('today-now-left'),
            style: style?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: accent,
              fontFeatures: _tabular,
            ),
          ),
        if (right != null)
          Text(
            right!,
            style: style?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
      ],
    );
  }
}

/// The day's lessons as segments: those over dimmed, the one on filling
/// up, those to come in their subjects' colours.
class _GlassDayLine extends StatelessWidget {
  const _GlassDayLine({
    required this.blocks,
    required this.now,
    required this.current,
    required this.progress,
    required this.foreground,
    super.key,
  });

  final List<_LessonBlock> blocks;
  final DateTime now;
  final _LessonBlock? current;
  final double progress;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final indexes = _SubjectScope.colorsOf(context);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final (index, block) in blocks.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            Expanded(
              flex: block.count,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 8,
                  child: block == current
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: SubjectColors.colors(
                                indexes.indexOf(block.lesson.subject),
                                brightness,
                              ).accent.withValues(alpha: 0.3),
                            ),
                            FractionallySizedBox(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: progress,
                              child: ColoredBox(
                                color: SubjectColors.colors(
                                  indexes.indexOf(block.lesson.subject),
                                  brightness,
                                ).accent,
                              ),
                            ),
                          ],
                        )
                      : ColoredBox(
                          color: block.lesson.end.isAfter(now)
                              ? SubjectColors.colors(
                                  indexes.indexOf(block.lesson.subject),
                                  brightness,
                                ).accent.withValues(alpha: 0.45)
                              : foreground.withValues(alpha: 0.16),
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Next ● Physics · 9:50 · s. 105 ›": what comes after, a tap away.
class _GlassNextPill extends StatelessWidget {
  const _GlassNextPill({
    required this.label,
    required this.subject,
    required this.details,
    required this.dot,
    required this.onTap,
  });

  final String label;
  final String subject;
  final String details;
  final Color dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyLarge?.copyWith(fontSize: 15);
    final large = _glassLargeText(context);
    final marker = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
    );
    final lesson = Text.rich(
      TextSpan(
        text: subject,
        style: const TextStyle(fontWeight: FontWeight.w600),
        children: [
          TextSpan(
            text: ' · $details',
            style: TextStyle(fontWeight: FontWeight.w400, color: muted),
          ),
        ],
      ),
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return Material(
      key: const ValueKey('today-now-next'),
      color: Colors.white.withValues(alpha: dark ? 0.08 : 0.8),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // With large text the label stands above the lesson, which
              // takes the whole width: beside it, the subject's name had
              // no room left and broke in the middle of a word.
              if (large)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style?.copyWith(color: muted),
                            ),
                          ),
                          const SizedBox(width: 10),
                          marker,
                        ],
                      ),
                      const SizedBox(height: 2),
                      lesson,
                    ],
                  ),
                )
              else ...[
                Text(label, style: style?.copyWith(color: muted)),
                const SizedBox(width: 10),
                marker,
                const SizedBox(width: 10),
                Expanded(child: lesson),
              ],
              AppIcon(Icons.chevron_right_rounded, size: 20, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The days off under way, in place of the lesson card: how many are left,
/// how far along they are, and the first lesson after them.
class _GlassHolidayCard extends StatelessWidget {
  const _GlassHolidayCard({required this.controller, required this.content});

  final AppController controller;
  final _HolidayContent content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = content.tone(theme.brightness);
    final muted = tone.foreground.withValues(alpha: 0.74);
    final after = content.next;
    return _GlassTintedCard(
      key: const ValueKey('today-now-card'),
      background: tone.background,
      children: [
        _GlassCardTop(
          label: content.name,
          when: content.dates,
          accent: tone.accent,
          muted: muted,
        ),
        const SizedBox(height: 8),
        _WholeWords(
          content.countdown,
          key: const ValueKey('today-holiday-left'),
          style: _glassTitleStyle(context, tone.foreground),
        ),
        if (content.length > 1) ...[
          const SizedBox(height: 16),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: content.fraction,
                minHeight: 8,
                color: tone.accent,
                backgroundColor: tone.foreground.withValues(alpha: 0.14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _GlassCardBottom(
            left: null,
            right: content.dayOf(context),
            accent: tone.accent,
            muted: muted,
          ),
        ],
        if (after != null) ...[
          const SizedBox(height: 14),
          _GlassNextPill(
            label: context.tr('todayNext'),
            subject: _SubjectScope.of(context, after.lesson.subject),
            details: content.nextDetails,
            dot: SubjectColors.colors(
              _SubjectScope.colorsOf(context).indexOf(after.lesson.subject),
              theme.brightness,
            ).accent,
            onTap: () => controller.openTimetableDay(after.lesson.start),
          ),
        ],
      ],
    );
  }
}
