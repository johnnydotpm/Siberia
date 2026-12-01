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
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _GlassTones.of(context, tone),
              borderRadius: BorderRadius.circular(7),
            ),
            child: AppIcon(icon, size: 16, color: Colors.white),
          ),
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
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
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
          if (onAll != null)
            TextButton(
              onPressed: onAll,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsetsDirectional.only(start: 10, end: 0),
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
  }
}

/// Rows on one card, a hairline between them from [indent] on.
class _GlassGroup extends StatelessWidget {
  const _GlassGroup({required this.children, this.indent = 68, this.footer});

  final List<Widget> children;
  final double indent;

  /// Under the rows, across the whole card.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).colorScheme.outlineVariant
        .withValues(alpha: 0.6);
    return Material(
      color: _glassCardColor(context),
      borderRadius: BorderRadius.circular(_glassCardRadius),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, indent: indent, color: line),
            child,
          ],
          if (footer != null) ...[
            Divider(height: 1, thickness: 1, color: line),
            footer!,
          ],
        ],
      ),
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
    final state = _todayNow(controller, now);
    final featured = state.featured;
    final holiday = _glassHoliday(controller.snapshot.freeDays, now);
    if (holiday != null && !state.hadToday) {
      return _GlassHolidayCard(
        controller: controller,
        day: holiday,
        next: featured,
        now: now,
      );
    }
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
    final current = state.current;
    final laterToday = state.laterToday;
    String subjectOf(_LessonBlock block) =>
        _SubjectScope.of(context, block.lesson.subject);

    // The line at the top and the time on its right.
    final String label;
    final String when;
    // The line under the segments: the countdown and when the day ends.
    String? left;
    String? right;
    // What comes after, on the pill at the bottom.
    _LessonBlock? after;
    switch (state.kind) {
      case TodayNowKind.lesson:
        final before = state.today
            .takeWhile((block) => block != current)
            .fold(0, (sum, block) => sum + block.count);
        final all = state.today.fold(0, (sum, block) => sum + block.count);
        label =
            '${context.tr('nowLesson')} · '
            '${context.trArgs('todayLessonOf', {'number': '${before + 1}', 'count': '$all'})}';
        when = '${_time(lesson.start)} – ${_time(lesson.end)}';
        left = context.trArgs('lessonEndsIn', {
          'minutes': '${state.minutesLeft}',
        });
        after = laterToday.firstOrNull;
        right = after == null
            ? context.tr('todayLastLesson')
            : context.trArgs('todayLessonsUntil', {
                'time': _time(state.today.last.lesson.end),
              });
      case TodayNowKind.between:
        label = context.tr('todayBreak');
        when = context.trArgs('todayBreakUntil', {'time': _time(lesson.start)});
        left = context.trArgs('lessonStartsIn', {
          'minutes': '${state.minutesTo}',
        });
        right = context.trArgs('todayLessonsUntil', {
          'time': _time(state.today.last.lesson.end),
        });
        after = laterToday.skip(1).firstOrNull;
      case TodayNowKind.beforeLessons:
        label = context.tr('todayFirstLesson');
        when = '${_time(lesson.start)} – ${_time(lesson.end)}';
        left = state.minutesTo <= 60
            ? context.trArgs('lessonStartsIn', {
                'minutes': '${state.minutesTo}',
              })
            : context.trArgs('lessonStartsAt', {'time': _time(lesson.start)});
        right = _dayLessons(context, state.today);
      case TodayNowKind.nextDay || TodayNowKind.none:
        label = context.tr(state.hadToday ? 'todayDone' : 'todayNoLessons');
        final day = DateTime(
          lesson.start.year,
          lesson.start.month,
          lesson.start.day,
        );
        when = calendarDaysBetween(now, day) == 1
            ? context.tr('widgetTomorrow')
            : '${_shortWeekday(context, day)}, ${_shortDate(context, day)}';
        right = _dayLessons(context, state.featuredDay);
    }
    final dayAhead = state.kind == TodayNowKind.nextDay;
    final timeline = dayAhead ? state.featuredDay : state.today;
    final muted = palette.foreground.withValues(alpha: 0.74);
    final details = [
      if (dayAhead) '${_time(lesson.start)}–${_time(lesson.end)}',
      _blockDetails(context, featured),
    ].where((value) => value.isNotEmpty).join(' · ');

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
            current: current,
            progress: state.progress,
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
            details: [
              _time(after.lesson.start),
              if (after.lesson.room.isNotEmpty)
                _room(context, after.lesson.room),
            ].join(' · '),
            dot: _palette(context, after.lesson.subject).accent,
            onTap: () => controller.openTimetableDay(after!.lesson.start),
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

  /// "6 lessons in all · until 13:20".
  static String? _dayLessons(BuildContext context, List<_LessonBlock> day) =>
      day.isEmpty
      ? null
      : context.trArgs('todayDayLessons', {
          'lessons': _lessonCount(
            context,
            day.fold(0, (sum, block) => sum + block.count),
          ),
          'time': _time(day.last.lesson.end),
        });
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
              Text(label, style: style?.copyWith(color: muted)),
              const SizedBox(width: 10),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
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
    );
  }
}

/// The days off under way, in place of the lesson card: how many are left,
/// how far along they are, and the first lesson after them.
class _GlassHolidayCard extends StatelessWidget {
  const _GlassHolidayCard({
    required this.controller,
    required this.day,
    required this.next,
    required this.now,
  });

  final AppController controller;
  final FreeDay day;
  final _LessonBlock? next;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final school = day.kind == FreeDayKind.school;
    // Warm for holidays, as the calendar has them.
    final tone = SubjectColors.tone(school ? 46 : 172, theme.brightness);
    final muted = tone.foreground.withValues(alpha: 0.74);
    final today = DateTime(now.year, now.month, now.day);
    final length = calendarDaysBetween(day.from, day.to) + 1;
    final passed = calendarDaysBetween(day.from, today) + 1;
    final name = day.name.isEmpty
        ? context.tr(school ? 'freeDaySchool' : 'freeDayClass')
        : _capitalize(day.name);
    final dates = _sameDay(day.from, day.to)
        ? _shortDate(context, day.from)
        : '${_shortDate(context, day.from)} – ${_shortDate(context, day.to)}';
    final after = next;
    return _GlassTintedCard(
      key: const ValueKey('today-now-card'),
      background: tone.background,
      children: [
        _GlassCardTop(
          label: name,
          when: dates,
          accent: tone.accent,
          muted: muted,
        ),
        const SizedBox(height: 8),
        _WholeWords(
          _freeDaysCountdown(context, day, now),
          key: const ValueKey('today-holiday-left'),
          style: _glassTitleStyle(context, tone.foreground),
        ),
        if (length > 1) ...[
          const SizedBox(height: 16),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (passed / length).clamp(0.0, 1.0),
                minHeight: 8,
                color: tone.accent,
                backgroundColor: tone.foreground.withValues(alpha: 0.14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _GlassCardBottom(
            left: null,
            right: context.trArgs('freeDaysDayOf', {
              'day': '${passed.clamp(1, length)}',
              'days': '$length',
            }),
            accent: tone.accent,
            muted: muted,
          ),
        ],
        if (after != null) ...[
          const SizedBox(height: 14),
          _GlassNextPill(
            label: context.tr('todayNext'),
            subject: _SubjectScope.of(context, after.lesson.subject),
            details:
                '${_shortWeekday(context, after.lesson.start)}, '
                '${_time(after.lesson.start)}',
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

/// The figures as small widgets, two to a row: the average with how the
/// grades spread, attendance with its ring, the unread messages with who
/// they are from, and the lucky number. One a row with large text.
class _GlassWidgets extends StatelessWidget {
  const _GlassWidgets(this.controller, {required this.lucky});
  final AppController controller;
  final List<LuckyNumber> lucky;

  @override
  Widget build(BuildContext context) {
    final data = controller.snapshot;
    final settings = controller.gradeAverage;
    final semester = _preferredSemester(data.grades);
    final grades = data.grades
        .where((grade) => grade.semester == semester)
        .toList();
    final average = settings.average(grades);
    final present = data.attendance
        .where((item) => item.kind.countsAsPresence)
        .length;
    final toExcuse = _absencesToExcuse(data, DateTime.now()).length;
    final unread = data.messages.where((item) => item.unread).toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    final senders = {for (final message in unread) message.sender}.toList();
    final brightness = Theme.of(context).brightness;
    final tiles = <Widget>[
      _GlassTile(
        key: const ValueKey('summary-grades'),
        label: context.tr('averageGrade'),
        value: average == null ? '–' : _decimal(context, average),
        below: _GlassGradeSpread(grades, settings: settings),
        caption: grades.isEmpty
            ? null
            : _plural(context, grades.length, 'grades'),
        onTap: () => controller.selectTab(_Pages.grades),
      ),
      _GlassTile(
        key: const ValueKey('summary-absences'),
        label: context.tr('attendanceRate'),
        value: data.attendance.isEmpty
            ? '–'
            : _percent(context, present / data.attendance.length * 100),
        trailing: data.attendance.isEmpty
            ? null
            : _GlassRing(present / data.attendance.length),
        caption: toExcuse == 0
            ? null
            : '${context.tr('todayToExcuse')}: $toExcuse',
        onTap: () => controller.selectTab(_Pages.attendance),
      ),
      _GlassTile(
        key: const ValueKey('summary-messages'),
        label: context.tr('messagesUnread'),
        value: '${data.unreadMessages}',
        trailing: senders.isEmpty ? null : _GlassAvatars(senders.take(3)),
        caption: senders.isEmpty
            ? context.tr('messagesAllRead')
            : senders.length == 1
            ? context.trArgs('todayUnreadFrom', {'sender': senders.first})
            : context.trArgs('todayUnreadFromMore', {
                'sender': senders.first,
                'more': '${senders.length - 1}',
              }),
        onTap: () => controller.selectTab(_Pages.messages),
      ),
      for (final number in lucky)
        Builder(
          builder: (context) {
            final tone = SubjectColors.tone(46, brightness);
            return _GlassTile(
              key: ValueKey('today-lucky-number-${number.source ?? ''}'),
              label: context.tr('luckyNumbers'),
              mark: number.source,
              value: '${number.number}',
              trailing: AppIcon(
                Icons.casino_outlined,
                size: 28,
                color: tone.accent,
              ),
              caption: context.tr('luckyNumberToday'),
              // Lighter than the tone, as the mockup's warm tile.
              background: Color.alphaBlend(
                tone.background.withValues(alpha: 0.6),
                _glassCardColor(context),
              ),
              foreground: tone.foreground,
            );
          },
        ),
    ];
    if (_glassLargeText(context)) {
      return Column(
        key: const ValueKey('today-widgets'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced(tiles, 12),
      );
    }
    return Column(
      key: const ValueKey('today-widgets'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        for (var index = 0; index < tiles.length; index += 2)
          // The two of a row as tall as the taller; the last alone
          // across the row.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[index]),
                if (index + 1 < tiles.length) ...[
                  const SizedBox(width: 12),
                  Expanded(child: tiles[index + 1]),
                ],
              ],
            ),
          ),
      ], 12),
    );
  }
}

/// One of Today's widgets: what it shows, its figure, and a line under it.
class _GlassTile extends StatelessWidget {
  const _GlassTile({
    required this.label,
    required this.value,
    this.trailing,
    this.below,
    this.caption,
    this.mark,
    this.background,
    this.foreground,
    this.onTap,
    super.key,
  });

  final String label;
  final String value;
  final Widget? trailing;
  final Widget? below;
  final String? caption;

  /// The profile it is of, in the view together.
  final String? mark;
  final Color? background;
  final Color? foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = foreground ?? theme.colorScheme.onSurface;
    final muted = foreground ?? theme.colorScheme.onSurfaceVariant;
    final labelText = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13, color: muted),
    );
    return Material(
      color: background ?? _glassCardColor(context),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mark != null) _MarkedTitle(labelText, mark) else labelText,
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        value,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: text,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
              if (below != null) ...[const SizedBox(height: 6), below!],
              if (caption != null) ...[
                const SizedBox(height: 6),
                Text(
                  caption!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: muted,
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

/// How the grades spread, from the lowest to the highest: a bar of each
/// grade's colour, as long as there are of it.
class _GlassGradeSpread extends StatelessWidget {
  const _GlassGradeSpread(this.grades, {required this.settings});
  final List<Grade> grades;
  final GradeAverageSettings settings;

  @override
  Widget build(BuildContext context) {
    final counts = <int, int>{};
    for (final grade in grades) {
      final value = settings.valueOf(grade.value);
      if (value == null) continue;
      final whole = value.round().clamp(1, 6);
      counts[whole] = (counts[whole] ?? 0) + 1;
    }
    if (counts.isEmpty) return const SizedBox.shrink();
    final brightness = Theme.of(context).brightness;
    final values = counts.keys.toList()..sort();
    return ExcludeSemantics(
      child: SizedBox(
        height: 6,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, value) in values.indexed) ...[
              if (index > 0) const SizedBox(width: 2),
              Expanded(
                flex: counts[value]!,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: SubjectColors.grade(
                      value.toDouble(),
                      brightness,
                    ).accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A ring filled as far as [value], from 0 to 1.
class _GlassRing extends StatelessWidget {
  const _GlassRing(this.value);
  final double value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = value >= 0.9
        ? (dark ? const Color(0xFF30D158) : const Color(0xFF34C759))
        : value >= 0.75
        ? (dark ? const Color(0xFFFF9F0A) : const Color(0xFFFF9500))
        : (dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30));
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 34,
        child: CircularProgressIndicator(
          value: value.clamp(0.0, 1.0),
          strokeWidth: 5,
          strokeCap: StrokeCap.round,
          color: color,
          backgroundColor: color.withValues(alpha: 0.18),
        ),
      ),
    );
  }
}

/// Who the unread messages are from, their initials overlapping.
class _GlassAvatars extends StatelessWidget {
  const _GlassAvatars(this.senders);
  final Iterable<String> senders;

  @override
  Widget build(BuildContext context) {
    final list = senders.toList();
    const size = 30.0;
    const step = 20.0;
    return ExcludeSemantics(
      child: SizedBox(
        width: size + step * (list.length - 1),
        height: size,
        child: Stack(
          children: [
            for (final (index, sender) in list.indexed)
              PositionedDirectional(
                start: step * index,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _glassCardColor(context),
                      width: 2,
                    ),
                  ),
                  child: _SenderAvatar(sender, radius: size / 2 - 2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One row of a glass list: what leads it, a small line over its title,
/// and a note on the right.
class _GlassRow extends StatelessWidget {
  const _GlassRow({
    required this.leading,
    required this.title,
    this.over,
    this.under,
    this.trailing,
    this.onTap,
    super.key,
  });

  final Widget leading;
  final String title;
  final String? over;
  final Widget? under;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = theme.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      color: theme.colorScheme.onSurfaceVariant,
    );
    // With large text the note on the right joins the line over the
    // title, which keeps the row's width.
    final large = _glassLargeText(context);
    final overText = large && trailing != null
        ? [?over, trailing!].join(' · ')
        : over;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (overText != null)
                    Text(
                      overText,
                      maxLines: large ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: meta,
                    ),
                  _WholeWords(
                    title,
                    maxLines: large ? 3 : 2,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ?under,
                ],
              ),
            ),
            if (trailing != null && !large) ...[
              const SizedBox(width: 8),
              Text(trailing!, style: meta),
            ],
          ],
        ),
      ),
    );
  }
}

/// Homework still to do on one card, each with its circle to tick; ticked,
/// it stays struck through until its day, and a tap takes the tick back.
class _GlassHomework extends StatelessWidget {
  const _GlassHomework(this.controller, this.items, {required this.now});
  final AppController controller;
  final List<SchoolEvent> items;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final meta = theme.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      color: muted,
    );
    return _GlassGroup(
      indent: 60,
      children: [
        for (final item in items)
          Builder(
            key: ValueKey('homework-${item.id}'),
            builder: (context) {
              final done = controller.isHomeworkDone(item);
              final canMark = controller.canUseStudentToolsFor(item.source);
              final subject = item.subject.isEmpty
                  ? context.tr('homeworkItem')
                  : _SubjectScope.of(context, item.subject);
              final days = calendarDaysBetween(now, item.date);
              final soon = !done && (days == 0 || days == 1);
              return InkWell(
                onTap: () => _showHomeworkDetails(context, item),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 16, 6),
                  child: Row(
                    children: [
                      if (canMark)
                        _DoneCheck(
                          key: ValueKey('homework-done-${item.id}'),
                          done: done,
                          onChanged: (value) => _setHomeworkDone(
                            context,
                            controller,
                            item,
                            value,
                          ),
                        )
                      else
                        const SizedBox(width: 40),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _homeworkTitle(context, item),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: done ? muted : null,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: SubjectColors.colors(
                                        _SubjectScope.colorsOf(context)
                                            .indexOf(item.subject),
                                        theme.brightness,
                                      ).accent,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '$subject · ${done ? context.tr('homeworkDoneSection') : _dueLabel(context, item.date, now)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: soon
                                          ? meta?.copyWith(
                                              color: theme.colorScheme.error,
                                              fontWeight: FontWeight.w600,
                                            )
                                          : meta,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Tests and events on one card, each under its weekday and day.
class _GlassEvents extends StatelessWidget {
  const _GlassEvents(this.items);
  final List<SchoolEvent> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final red = _GlassTones.of(context, _GlassTones.events);
    return _GlassGroup(
      indent: 68,
      children: [
        for (final item in items)
          Builder(
            key: ValueKey('event-${item.id}'),
            builder: (context) {
              final (:type, :label, :text) = _eventType(item);
              final hasSubject =
                  item.subject.isNotEmpty && item.subject != 'Librus';
              final title = hasSubject
                  ? _SubjectScope.of(context, item.subject)
                  : (item.title.isEmpty ? (label ?? '') : item.title);
              final details = [
                if (label != null &&
                    !_plainPolish(title).startsWith(_plainPolish(label)))
                  label,
                if (hasSubject &&
                    text.trim().isNotEmpty &&
                    _plainPolish(text.trim()) != _plainPolish(label ?? ''))
                  text.trim(),
              ].join(' · ');
              return _GlassRow(
                leading: SizedBox(
                  width: 40,
                  child: Column(
                    children: [
                      Text(
                        _shortWeekday(context, item.date).toUpperCase(),
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: red,
                        ),
                      ),
                      Text(
                        '${item.date.day}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 20,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                title: title,
                under: details.isEmpty
                    ? null
                    : Text(
                        details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                onTap: () =>
                    _ControllerScope.maybeOf(context)?.selectTab(_Pages.events),
              );
            },
          ),
      ],
    );
  }
}
