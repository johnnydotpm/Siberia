part of '../app_shell.dart';

/// The latest grades side by side, each with its subject.
class _RecentGrades extends StatelessWidget {
  const _RecentGrades(this.grades, {required this.settings});
  final List<Grade> grades;
  final GradeAverageSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    // One width for all, growing with the text so long words stay whole.
    final width = MediaQuery.textScalerOf(context).scale(84).clamp(84.0, 120.0);
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        // Every grade as tall as the tallest, so the dates line up.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final grade in grades)
                InkWell(
                  key: ValueKey('recent-grade-${grade.id}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showGradeDetails(context, grade),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          // All of them are recent: a "new" dot says nothing.
                          _GradeChip(
                            grade,
                            settings: settings,
                            size: 44,
                            showNew: false,
                          ),
                          const SizedBox(height: 6),
                          // In the view together, a dot of its profile's
                          // colour: no room for its name.
                          Text.rich(
                            TextSpan(
                              children: [
                                if (_ControllerScope.maybeOf(context)
                                        ?.profileMark(grade.source) !=
                                    null)
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 4,
                                      ),
                                      child: _ProfileMark(
                                        grade.source,
                                        dot: true,
                                      ),
                                    ),
                                  ),
                                TextSpan(
                                  text: _SubjectScope.of(
                                    context,
                                    grade.subject,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          const SizedBox(height: 2),
                          Text(
                            _gradeWhen(context, grade.date, now),
                            key: ValueKey('recent-grade-when-${grade.id}'),
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Today", "Yesterday", the weekday within a week, then the date.
String _gradeWhen(BuildContext context, DateTime date, DateTime now) {
  final days = calendarDaysBetween(date, now);
  if (days <= 0) return context.tr('messagesToday');
  if (days == 1) return context.tr('messagesYesterday');
  if (days < 7) return _shortWeekday(context, date);
  return _shortDate(context, date);
}

/// The line to say a sync failed for want of a connection with, rather than
/// a red card: the data on screen is still good, only older.
String? _calmError(AppError error) => switch (error.errorCode) {
  LibrusErrorCode.networkUnavailable => 'syncOffline',
  LibrusErrorCode.networkTimeout => 'syncNoAnswer',
  _ => null,
};

class _Summary extends StatelessWidget {
  const _Summary(this.controller);
  final AppController controller;
  @override
  Widget build(BuildContext context) {
    if (controller.together) return _TogetherSummary(controller);
    final data = controller.snapshot;
    final semester = _preferredSemester(data.grades);
    final average = controller.gradeAverage.average(
      data.grades.where((grade) => grade.semester == semester),
    );
    final present = data.attendance
        .where((item) => item.kind.countsAsPresence)
        .length;
    final colors = Theme.of(context).colorScheme;
    if (ExpressiveStyle.of(context)) {
      final labels = [
        context.tr('averageGrade'),
        context.tr('attendanceRate'),
        context.tr('messagesUnread'),
      ];
      // Each figure a tile of its own colour, rounded as the mockup's, all
      // as tall as the tallest, their labels of one size: the size at
      // which the longest fits its tile.
      return LayoutBuilder(
        builder: (context, constraints) {
          final style = Theme.of(context).textTheme.labelMedium!;
          // A few points to spare: the drawn text can come out a hair
          // wider than measured.
          final room =
              (constraints.maxWidth - 2 * Space.small) / 3 -
              2 * Space.large -
              4;
          var widest = 0.0;
          for (final label in labels) {
            final painter = TextPainter(
              text: TextSpan(text: label, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            if (painter.width > widest) widest = painter.width;
            painter.dispose();
          }
          final labelScale = widest > room && room > 0 ? room / widest : 1.0;
          return _metricTiles(context, labels, labelScale, average, present);
        },
      );
    }
    return Card(
      color: colors.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: _Metric(
                average,
                (value) => _decimal(context, value),
                context.tr('averageGrade'),
                Icons.school_rounded,
                key: const ValueKey('summary-grades'),
                onTap: () => controller.selectTab(_Pages.grades),
              ),
            ),
            Expanded(
              child: _Metric(
                data.attendance.isEmpty
                    ? null
                    : present / data.attendance.length * 100,
                (value) => _percent(context, value),
                context.tr('attendanceRate'),
                Icons.fact_check_rounded,
                key: const ValueKey('summary-absences'),
                onTap: () => controller.selectTab(_Pages.attendance),
              ),
            ),
            Expanded(
              child: _Metric(
                data.unreadMessages.toDouble(),
                (value) => '${value.round()}',
                context.tr('messagesUnread'),
                Icons.mail_rounded,
                key: const ValueKey('summary-messages'),
                onTap: () => controller.selectTab(_Pages.messages),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The Expressive tiles, their labels at [labelScale] of their size.
  Widget _metricTiles(
    BuildContext context,
    List<String> labels,
    double labelScale,
    double? average,
    int present,
  ) {
    final data = controller.snapshot;
    final colors = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spacedRow([
          _Metric(
            average,
            (value) => _decimal(context, value),
            labels[0],
            Icons.school_rounded,
            key: const ValueKey('summary-grades'),
            onTap: () => controller.selectTab(_Pages.grades),
            tile: (colors.tertiaryContainer, colors.onTertiaryContainer),
            labelScale: labelScale,
          ),
          _Metric(
            data.attendance.isEmpty
                ? null
                : present / data.attendance.length * 100,
            (value) => _percent(context, value),
            labels[1],
            Icons.fact_check_rounded,
            key: const ValueKey('summary-absences'),
            onTap: () => controller.selectTab(_Pages.attendance),
            tile: (colors.secondaryContainer, colors.onSecondaryContainer),
            labelScale: labelScale,
          ),
          _Metric(
            data.unreadMessages.toDouble(),
            (value) => '${value.round()}',
            labels[2],
            Icons.mail_rounded,
            key: const ValueKey('summary-messages'),
            onTap: () => controller.selectTab(_Pages.messages),
            tile: (colors.primaryContainer, colors.onPrimaryContainer),
            labelScale: labelScale,
          ),
        ]),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(
    this.value,
    this.format,
    this.label,
    this.icon, {
    required this.onTap,
    this.tile,
    this.labelScale = 1,
    super.key,
  });

  /// Counts its way to a new value after a sync; null shows a dash.
  final double? value;
  final String Function(double value) format;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// The Expressive design's tile: its container and content colours.
  final (Color, Color)? tile;

  /// The size of the tile's label against the theme's, the same for every
  /// tile of a row.
  final double labelScale;

  @override
  Widget build(BuildContext context) {
    if (tile case (final background, final foreground)) {
      final theme = Theme.of(context);
      return Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Corners.extraLarge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.large),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(icon, color: foreground),
                const SizedBox(height: Space.small),
                // One line, smaller in a narrow tile: "4,05" stays whole.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: _CountingText(
                    value,
                    format: format,
                    style: ExpressiveType.of(context).headlineMedium
                        ?.copyWith(color: foreground, fontFeatures: _tabular),
                  ),
                ),
                // One line at the row's size: a long word is not broken and
                // no label is smaller than the others.
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontSize:
                        (theme.textTheme.labelMedium?.fontSize ?? 12) *
                        labelScale,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _plainMetric(context);
  }

  Widget _plainMetric(BuildContext context) => InkWell(
    // The card's corner less its padding, so the two curves follow.
    borderRadius: BorderRadius.circular(10),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Column(
        children: [
          AppIcon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 4),
          _CountingText(
            value,
            format: format,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800, fontFeatures: _tabular),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    ),
  );
}

/// In the view together, each profile's average and attendance on a row of
/// its own, and every unread message under them.
class _TogetherSummary extends StatelessWidget {
  const _TogetherSummary(this.controller);
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = controller.snapshot;
    final semester = _preferredSemester(data.grades);
    final valueStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      fontFeatures: _tabular,
      color: colors.onPrimaryContainer,
    );
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onPrimaryContainer.withValues(alpha: 0.75),
    );
    Widget figure(String value, String label, {required double width}) =>
        SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Smaller rather than past the edge, when the figures get
              // little room.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text(value, maxLines: 1, style: valueStyle),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: labelStyle,
              ),
            ],
          ),
        );
    final scaled = MediaQuery.textScalerOf(context)
        .scale(72)
        .clamp(72.0, 110.0);
    return Card(
      key: const ValueKey('today-together-summary'),
      color: colors.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The figures grow with the text, but leave the name its room:
          // the row's padding, the avatar and its gaps, and 56 for the name.
          final room = (constraints.maxWidth - 28 - 30 - 10 - 8 - 56) / 2;
          final width = room < scaled ? room.clamp(40.0, scaled) : scaled;
          return _summaryRows(context, figure, width, semester);
        },
      ),
    );
  }

  Widget _summaryRows(
    BuildContext context,
    Widget Function(String value, String label, {required double width}) figure,
    double width,
    int semester,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = controller.snapshot;
    return Column(
      children: [
        for (final profile in controller.togetherProfiles)
          InkWell(
            key: ValueKey('summary-profile-${profile.id}'),
            onTap: () => controller.selectTab(_Pages.grades),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  ProfileAvatar(
                    name: controller.togetherSign(profile),
                    color: profile.color,
                    radius: 15,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      controller.profileMark(profile.id)?.name ??
                          profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                  figure(
                    switch (controller
                        .gradeAverageFor(profile.id)
                        .average(
                          data.grades.where(
                            (grade) =>
                                grade.source == profile.id &&
                                grade.semester == semester,
                          ),
                        )) {
                      final average? => _decimal(context, average),
                      null => '—',
                    },
                    context.tr('averageGrade'),
                    width: width,
                  ),
                  const SizedBox(width: 8),
                  figure(
                    switch (data.attendance
                        .where((item) => item.source == profile.id)
                        .toList()) {
                      final own when own.isNotEmpty => _percent(
                        context,
                        own.where((item) => item.kind.countsAsPresence).length /
                            own.length *
                            100,
                      ),
                      _ => '—',
                    },
                    context.tr('attendanceRate'),
                    width: width,
                  ),
                ],
              ),
            ),
          ),
        Divider(
          height: 1,
          indent: 14,
          endIndent: 14,
          color: colors.onPrimaryContainer.withValues(alpha: 0.15),
        ),
        InkWell(
          key: const ValueKey('summary-messages'),
          onTap: () => controller.selectTab(_Pages.messages),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                AppIcon(Icons.mail_rounded, size: 20, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${context.tr('messagesUnread')}: ${data.unreadMessages}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
                const _Chevron(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The last error, begun with the name of the profile it came from in the
/// view together.
String _errorText(BuildContext context, AppController controller) {
  final text = context.trError(controller.error!);
  final profile = controller.errorProfile;
  if (profile == null) return text;
  final name = controller.profileMark(profile.id)?.name ?? profile.displayName;
  return '$name: $text';
}
