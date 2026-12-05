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
