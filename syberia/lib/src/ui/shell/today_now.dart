part of '../app_shell.dart';

/// The lesson now, or the next, from the lessons as the timetable shows
/// them: what every design's card for it tells.
TodayNow<_LessonBlock> _todayNow(AppController controller, DateTime now) =>
    TodayNow.of(
      _lessonBlocks(
        controller.snapshot.lessons.where((lesson) => !lesson.cancelled),
      ),
      now,
      lessonOf: (block) => block.lesson,
    );

/// Rebuilds [builder] at the start of every minute, which is as often as
/// lesson times and countdowns change.
class _MinuteClock extends StatefulWidget {
  const _MinuteClock({required this.builder});
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_MinuteClock> createState() => _MinuteClockState();
}

class _MinuteClockState extends State<_MinuteClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _timer = Timer(nextMinute.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

/// What is on now and what comes next, or when lessons start again.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.controller, required this.now});
  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = _todayNow(controller, now);
    final current = state.current;
    final laterToday = state.laterToday;
    final featured = state.featured;
    if (featured == null) {
      return _InfoCard(
        key: const ValueKey('today-now-card'),
        icon: Icons.free_breakfast_rounded,
        text: context.tr('todayNoUpcoming'),
        color: theme.colorScheme.onSurfaceVariant,
      );
    }
    final lesson = featured.lesson;
    final palette = SubjectColors.colors(
      _SubjectScope.colorsOf(context).indexOf(lesson.subject),
      theme.brightness,
    );
    final foreground = palette.foreground;
    final muted = foreground.withValues(alpha: 0.78);
    final sameDay = _sameDay(lesson.start, now);
    final minutesTo = state.minutesTo;

    // The label at the top and the time on its right.
    final String label;
    final String when;
    if (current != null) {
      label = context.tr('nowLesson');
      when = '${_time(lesson.start)}–${_time(lesson.end)}';
    } else if (sameDay) {
      label = context.tr('todayNextLesson');
      when = minutesTo <= 60
          ? context.trArgs('lessonStartsIn', {'minutes': '$minutesTo'})
          : context.trArgs('lessonStartsAt', {'time': _time(lesson.start)});
    } else {
      label = context.tr(state.hadToday ? 'todayDone' : 'todayNoLessons');
      final day = DateTime(
        lesson.start.year,
        lesson.start.month,
        lesson.start.day,
      );
      final dayName = calendarDaysBetween(now, day) == 1
          ? context.tr('widgetTomorrow')
          : _shortWeekday(context, day);
      // The big subject below is that day's first lesson, not today's.
      when =
          '$dayName, ${_shortDate(context, day)} · '
          '${context.tr('todayFirstLesson')}';
    }

    // The line at the bottom: what follows.
    String? footer;
    if (current != null && controller.isParent) {
      // A parent wants to know when the day ends, more than what is next.
      final last = laterToday.lastOrNull ?? current;
      footer = context.trArgs('todayLessonsUntil', {
        'time': _time(last.lesson.end),
      });
    } else if (current != null) {
      final next = laterToday.firstOrNull;
      footer = next == null
          ? context.tr('todayLastLesson')
          : '${context.tr('todayNext')} · ${_time(next.lesson.start)} '
                '${_SubjectScope.of(context, next.lesson.subject)}'
                '${next.lesson.room.isEmpty ? '' : ' · ${_room(context, next.lesson.room)}'}';
    } else if (!sameDay) {
      final thatDay = state.featuredDay;
      footer = context.trArgs('todayDayLessons', {
        'lessons': _lessonCount(
          context,
          thatDay.fold(0, (sum, block) => sum + block.count),
        ),
        'time': _time(thatDay.last.lesson.end),
      });
    } else if (sameDay && laterToday.length > 1) {
      final more = laterToday
          .skip(1)
          .fold(0, (sum, block) => sum + block.count);
      footer = context.trArgs('todayMoreLessons', {
        'lessons': _lessonCount(context, more),
        'time': _time(laterToday.last.lesson.end),
      });
    }

    final progress = state.progress;
    final minutesLeft = state.minutesLeft;
    if (ExpressiveStyle.of(context)) {
      return _ExpressiveNowCard(
        key: const ValueKey('today-now-card'),
        number: featured.number,
        label: label,
        when: when,
        whenOnItsLine: !sameDay && current == null,
        subject: _SubjectScope.of(context, lesson.subject),
        details: [
          if (current == null) '${_time(lesson.start)}–${_time(lesson.end)}',
          _blockDetails(context, featured),
        ].where((value) => value.isNotEmpty).join(' · '),
        progress: current == null ? null : progress,
        left: current == null
            ? null
            : context.trArgs('lessonEndsIn', {'minutes': '$minutesLeft'}),
        footer: footer,
        substitution: lesson.substitution,
        mark: controller.profileMark(lesson.source) == null
            ? null
            : _ProfileMark(lesson.source),
        onTap: () => controller.openTimetableDay(lesson.start),
      );
    }
    return Material(
      key: const ValueKey('today-now-card'),
      color: palette.background,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // The timetable opens at this lesson's day, not where it was left.
        onTap: () => controller.openTimetableDay(lesson.start),
        child: Padding(
          padding: const EdgeInsets.all(_Space.inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, header) => Row(
                  children: [
                    if (current != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: palette.background,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      )
                    else
                      // All the room the time leaves: beside a Spacer it
                      // got only half of it, and "Next lesson" broke in two.
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: muted,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    if (sameDay || current != null) ...[
                      if (current != null) const Spacer(),
                      const SizedBox(width: 8),
                      // At most 60% of the row, smaller rather than past the
                      // edge with large text on a narrow screen.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: header.maxWidth * 0.6,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          // "In 17 min" rolls to 16, as numbers do in iOS.
                          child: _RollingText(
                            when,
                            key: const ValueKey('today-now-when'),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w800,
                              fontFeatures: _tabular,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!sameDay && current == null) ...[
                const SizedBox(height: 2),
                Text(
                  when,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      _SubjectScope.of(context, lesson.subject),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                  ),
                  if (controller.profileMark(lesson.source) != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 8,
                        top: 6,
                      ),
                      child: _ProfileMark(lesson.source),
                    ),
                  if (lesson.substitution)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, top: 4),
                      child: AppIcon(
                        Icons.swap_horiz_rounded,
                        color: foreground,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (current == null)
                    '${_time(lesson.start)}–${_time(lesson.end)}',
                  _blockDetails(context, featured),
                ].where((value) => value.isNotEmpty).join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (current != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _GlidingProgress(
                        key: const ValueKey('today-now-progress'),
                        value: progress,
                        minHeight: 6,
                        color: palette.accent,
                        backgroundColor: foreground.withValues(alpha: 0.15),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _RollingText(
                      context.trArgs('lessonEndsIn', {
                        'minutes': '$minutesLeft',
                      }),
                      key: const ValueKey('today-now-left'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ],
                ),
              ],
              if (footer != null) ...[
                const SizedBox(height: 14),
                Divider(height: 1, color: foreground.withValues(alpha: 0.18)),
                const SizedBox(height: 12),
                Text(
                  footer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The lesson on now, or the next one, in the Expressive design: a card of
/// the primary container, the lesson's number on a nine-sided cookie, its
/// subject in Headline Medium and a wavy bar for how far along it is.
class _ExpressiveNowCard extends StatelessWidget {
  const _ExpressiveNowCard({
    required this.number,
    required this.label,
    required this.when,
    required this.whenOnItsLine,
    required this.subject,
    required this.details,
    required this.progress,
    required this.left,
    required this.footer,
    required this.substitution,
    required this.mark,
    required this.onTap,
    super.key,
  });

  final String? number;
  final String label;
  final String when;

  /// Another day's date goes on a line of its own, under the label.
  final bool whenOnItsLine;
  final String subject;
  final String details;

  /// How far along the lesson on now is; null for one still to come.
  final double? progress;
  final String? left;
  final String? footer;
  final bool substitution;
  final Widget? mark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final emphasized = ExpressiveType.of(context);
    final on = colors.onPrimaryContainer;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      color: on,
      fontFeatures: _tabular,
    );
    return Material(
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corners.extraLarge),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.large),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final badge = switch (number) {
                null => null,
                final number => ShapeBadge(
                  key: const ValueKey('today-now-number'),
                  shape: ExpressiveShapes.cookie9,
                  size: 64,
                  color: colors.primary,
                  child: Text(
                    number,
                    style: emphasized.headlineSmall?.copyWith(
                      color: colors.onPrimary,
                    ),
                  ),
                ),
              };
              // Beside the number a long subject would break inside a word
              // on a narrow phone or with large text: there the number goes
              // above it and the subject takes the whole width.
              final stacked =
                  badge != null &&
                  (constraints.maxWidth - 64 - Space.large < 220 ||
                      MediaQuery.textScalerOf(context).scale(10) > 13);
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
                    children: [
                      if (badge != null && !stacked) ...[
                        badge,
                        const SizedBox(width: Space.large),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (whenOnItsLine) ...[
                              Text(label, style: labelStyle),
                              Text(
                                when,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: on,
                                ),
                              ),
                            ] else
                              _RollingText(
                                '$label · $when',
                                key: const ValueKey('today-now-when'),
                                style: labelStyle,
                              ),
                            // A headline is large already: it grows to 1.5 times
                            // with large text, as Android 14 scales large text
                            // less than small.
                            MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.5,
                              child: Text(
                                subject,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: emphasized.headlineMedium?.copyWith(
                                  color: on,
                                ),
                              ),
                            ),
                            if (details.isNotEmpty)
                              Text(
                                details,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: on,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (mark case final mark?)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: Space.small,
                          ),
                          child: mark,
                        ),
                      if (substitution)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: Space.small,
                          ),
                          child: AppIcon(Icons.swap_horiz_rounded, color: on),
                        ),
                    ],
                  ),
                  if (progress case final progress?) ...[
                    const SizedBox(height: Space.medium),
                    // On the coloured card the track takes the screen's colour.
                    WavyProgressIndicator(
                      key: const ValueKey('today-now-progress'),
                      value: progress,
                      color: colors.primary,
                      trackColor: colors.surface,
                    ),
                    const SizedBox(height: Space.small),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _RollingText(
                        left!,
                        key: const ValueKey('today-now-left'),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: on,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                  ],
                  if (footer case final footer?) ...[
                    const SizedBox(height: Space.medium),
                    Text(
                      footer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: on),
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
