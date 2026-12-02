part of '../app_shell.dart';

/// One tile on a glass Today: which it is, the lucky number it shows when it
/// is that one, and its size.
typedef _TileItem = ({TodayTile tile, LuckyNumber? number, TileSize size});

/// The tiles that show on a glass Today, in the user's order. The lucky
/// number is a tile for each of [lucky]; [only] keeps just those tiles.
List<_TileItem> _shownTiles(
  AppController controller, {
  required List<LuckyNumber> lucky,
  Set<TodayTile>? only,
}) => [
  for (final entry in controller.todayTiles.tiles)
    if (only == null || only.contains(entry.tile))
      if (entry.tile == TodayTile.lucky)
        for (final number in lucky)
          (tile: entry.tile, number: number, size: entry.size)
      else if (controller.showsTodayTile(entry.tile))
        (tile: entry.tile, number: null, size: entry.size),
];

/// The figures as tiles of the sizes the user chose, two small ones to a
/// row: the average, attendance, the unread messages and the lucky number.
/// Every tile has a row of its own with large text. A small one left alone
/// in its row keeps its half, the left one or the right one where it was
/// put, and the other half stays empty.
class _GlassWidgets extends StatelessWidget {
  const _GlassWidgets(this.controller, {required this.items});
  final AppController controller;
  final List<_TileItem> items;

  @override
  Widget build(BuildContext context) {
    final facts = _TileFacts(controller, DateTime.now());
    final oneColumn = _glassLargeText(context);
    final placed = controller.todayTiles;
    final rows = packTiles(
      [for (final item in items) (item, item.size)],
      oneColumn: oneColumn,
      right: (item) => placed.right.contains(item.tile),
    );
    return Column(
      key: const ValueKey('today-widgets'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        for (final row in rows)
          if (row.second case final second?)
            // The two of a row as tall as the taller.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _todayTile(context, facts, row.first)),
                  const SizedBox(width: 12),
                  Expanded(child: _todayTile(context, facts, second)),
                ],
              ),
            )
          else if (row.size == TileSize.small && !oneColumn)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (row.right) const Spacer(),
                if (row.right) const SizedBox(width: 12),
                Expanded(child: _todayTile(context, facts, row.first)),
                if (!row.right) const SizedBox(width: 12),
                if (!row.right) const Spacer(),
              ],
            )
          else
            _todayTile(context, facts, row.first),
      ], 12),
    );
  }
}

/// What the tiles show, worked out once for all of them.
class _TileFacts {
  _TileFacts(this.controller, this.now) {
    final data = controller.snapshot;
    settings = controller.gradeAverage;
    final semester = _preferredSemester(data.grades);
    grades = data.grades.where((grade) => grade.semester == semester).toList();
    average = settings.average(grades);
    final bySubject = <String, List<Grade>>{};
    for (final grade in grades) {
      (bySubject[grade.subject] ??= []).add(grade);
    }
    subjects = [
      for (final MapEntry(:key, :value) in bySubject.entries)
        if (settings.average(value) case final average?)
          (subject: key, average: average),
    ]..sort((a, b) => b.average.compareTo(a.average));
    attendance = data.attendance;
    present = attendance.where((item) => item.kind.countsAsPresence).length;
    toExcuse = _absencesToExcuse(data, now).length;
    unread = data.messages.where((item) => item.unread).toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    unreadCount = data.unreadMessages;
    senders = {for (final message in unread) message.sender}.toList();
  }

  final AppController controller;
  final DateTime now;
  late final GradeAverageSettings settings;
  late final List<Grade> grades;
  late final double? average;
  late final List<({String subject, double average})> subjects;
  late final List<AttendanceRecord> attendance;
  late final int present;
  late final int toExcuse;
  late final List<SchoolMessage> unread;
  late final int unreadCount;
  late final List<String> senders;

  double? get presence =>
      attendance.isEmpty ? null : present / attendance.length;

  /// The days with absences, the latest first: what was missed on each.
  List<({DateTime day, List<AttendanceRecord> records})> get absenceDays {
    final days = <DateTime, List<AttendanceRecord>>{};
    for (final record in attendance) {
      if (record.kind == AttendanceKind.absent ||
          record.kind == AttendanceKind.absentExcused) {
        final day = DateTime(
          record.date.year,
          record.date.month,
          record.date.day,
        );
        (days[day] ??= []).add(record);
      }
    }
    final list = [
      for (final MapEntry(:key, :value) in days.entries)
        (day: key, records: value),
    ]..sort((a, b) => b.day.compareTo(a.day));
    return list;
  }
}

/// The least height of a small or wide tile: a row of the grid. A large
/// tile takes two rows and the gap between them, whatever it has to show.
const double _tileRowHeight = 104;

/// [item] as a tile of its size. [onTap] stands in for opening the page the
/// tile is of, as in edit mode.
Widget _todayTile(
  BuildContext context,
  _TileFacts facts,
  _TileItem item, {
  VoidCallback? onTap,
  Key? key,
}) => ConstrainedBox(
  constraints: BoxConstraints(
    minHeight: item.size == TileSize.large
        ? _tileRowHeight * 2 + 12
        : _tileRowHeight,
  ),
  child: _tileOf(context, facts, item, onTap: onTap, key: key),
);

Widget _tileOf(
  BuildContext context,
  _TileFacts facts,
  _TileItem item, {
  VoidCallback? onTap,
  Key? key,
}) {
  final controller = facts.controller;
  void open(int page) => controller.selectTab(page);
  switch (item.tile) {
    case TodayTile.grades:
      return _GradesTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-grades'),
        onTap: onTap ?? () => open(_Pages.grades),
      );
    case TodayTile.attendance:
      return _AttendanceTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-absences'),
        onTap: onTap ?? () => open(_Pages.attendance),
      );
    case TodayTile.messages:
      return _MessagesTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-messages'),
        onTap: onTap ?? () => open(_Pages.messages),
      );
    case TodayTile.lucky:
      return _LuckyTodayTile(
        item.number,
        size: item.size,
        key: key ?? ValueKey('today-lucky-number-${item.number?.source ?? ''}'),
        onTap: onTap,
      );
  }
}

/// The card under a wide or a large tile.
class _TileCard extends StatelessWidget {
  const _TileCard({required this.child, this.background, this.onTap});
  final Widget child;
  final Color? background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: background ?? _glassCardColor(context),
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: child,
      ),
    ),
  );
}

/// The small grey line naming what a tile shows.
Widget _tileLabel(BuildContext context, String text, {Color? color}) => Text(
  text,
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
    fontSize: 13,
    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

/// A tile's big figure.
Widget _tileValue(BuildContext context, String text, {double size = 28}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          fontSize: size,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: Theme.of(context).colorScheme.onSurface,
          fontFeatures: _tabular,
        ),
      ),
    );

Widget _tileCaption(BuildContext context, String text) => Text(
  text,
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  style: Theme.of(context).textTheme.bodySmall?.copyWith(
    fontSize: 12,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

/// The heading of a large tile: what it shows and its figure, a note at the
/// end of the row.
Widget _largeHeading(
  BuildContext context,
  String label,
  String value, {
  String? note,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.end,
  children: [
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tileLabel(context, label),
          const SizedBox(height: 4),
          _tileValue(context, value),
        ],
      ),
    ),
    if (note != null) ...[
      const SizedBox(width: 12),
      Flexible(child: _tileCaption(context, note)),
    ],
  ],
);

class _GradesTodayTile extends StatelessWidget {
  const _GradesTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final value = facts.average == null
        ? '–'
        : _decimal(context, facts.average!);
    final count = facts.grades.isEmpty
        ? null
        : _plural(context, facts.grades.length, 'grades');
    final label = context.tr('averageGrade');
    switch (size) {
      case TileSize.small:
        return _GlassTile(
          label: label,
          value: value,
          below: _GlassGradeSpread(facts.grades, settings: facts.settings),
          caption: count,
          onTap: onTap,
        );
      case TileSize.wide:
        final subjects = facts.subjects;
        // The two best and the weakest.
        final shown = subjects.length <= 3
            ? subjects
            : [subjects[0], subjects[1], subjects.last];
        return _TileCard(
          onTap: onTap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tileLabel(context, label),
                    const SizedBox(height: 6),
                    _tileValue(context, value),
                    const SizedBox(height: 6),
                    _GlassGradeSpread(facts.grades, settings: facts.settings),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 6,
                child: shown.isEmpty
                    ? _tileCaption(context, count ?? context.tr('tileNoGrades'))
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final (index, item) in shown.indexed) ...[
                            if (index > 0) const SizedBox(height: 7),
                            _SubjectLine(item.subject, item.average),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        );
      case TileSize.large:
        return _TileCard(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _largeHeading(context, label, value, note: count),
              const SizedBox(height: 10),
              if (facts.subjects.isEmpty)
                _tileCaption(context, context.tr('tileNoGrades'))
              else
                for (final (index, item) in facts.subjects.take(6).indexed) ...[
                  if (index > 0) const SizedBox(height: 9),
                  _SubjectLine(item.subject, item.average, bar: true),
                ],
            ],
          ),
        );
    }
  }
}

/// A subject and its average, with a bar as long as the average is high.
class _SubjectLine extends StatelessWidget {
  const _SubjectLine(this.subject, this.average, {this.bar = false});
  final String subject;
  final double average;
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final figure = Text(
      _decimal(context, average),
      style: style?.copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: _tabular,
      ),
    );
    final name = Text(
      subject,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!bar) {
      return Row(
        children: [
          Expanded(child: name),
          const SizedBox(width: 8),
          figure,
        ],
      );
    }
    final color = SubjectColors.grade(average, theme.brightness).accent;
    return Row(
      children: [
        SizedBox(width: 96, child: name),
        const SizedBox(width: 10),
        Expanded(
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (average / 6).clamp(0.0, 1.0),
                minHeight: 6,
                color: color,
                backgroundColor: theme.colorScheme.onSurface.withValues(
                  alpha: 0.08,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 40,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: figure,
          ),
        ),
      ],
    );
  }
}

class _AttendanceTodayTile extends StatelessWidget {
  const _AttendanceTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final presence = facts.presence;
    final value = presence == null ? '–' : _percent(context, presence * 100);
    final note = facts.toExcuse == 0
        ? null
        : '${context.tr('todayToExcuse')}: ${facts.toExcuse}';
    switch (size) {
      case TileSize.small:
        return _GlassTile(
          label: context.tr('attendanceRate'),
          value: value,
          trailing: presence == null ? null : _GlassRing(presence),
          caption: note,
          onTap: onTap,
        );
      case TileSize.wide:
        final days = facts.absenceDays.take(2).toList();
        return _TileCard(
          onTap: onTap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tileLabel(context, context.tr('attendanceRate')),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(child: _tileValue(context, value)),
                        if (presence != null) ...[
                          const SizedBox(width: 8),
                          _GlassRing(presence),
                        ],
                      ],
                    ),
                    if (note != null) ...[
                      const SizedBox(height: 6),
                      _tileCaption(context, note),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('tileLastAbsences'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 7),
                    if (days.isEmpty)
                      _tileCaption(context, context.tr('tileNoAbsences'))
                    else
                      for (final (index, day) in days.indexed) ...[
                        if (index > 0) const SizedBox(height: 7),
                        Text(
                          '${_shortWeekday(context, day.day)} '
                          '${_shortDate(context, day.day)} · '
                          '${day.records.length == 1 ? day.records.first.subject : _lessonCount(context, day.records.length)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontSize: 13),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        );
      case TileSize.large:
        return _TileCard(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _largeHeading(
                context,
                context.tr('attendanceThisWeek'),
                value,
                note: note,
              ),
              const SizedBox(height: 12),
              _AttendanceWeek(facts),
            ],
          ),
        );
    }
  }
}

/// This week from Monday to Friday, a dot for each lesson in the colour of
/// how it was attended, and what the colours mean.
class _AttendanceWeek extends StatelessWidget {
  const _AttendanceWeek(this.facts);
  final _TileFacts facts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final present = dark ? const Color(0xFF30D158) : const Color(0xFF34C759);
    final absent = dark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30);
    final late = dark ? const Color(0xFFFF9F0A) : const Color(0xFFFF9500);
    final other = theme.colorScheme.onSurface.withValues(alpha: 0.25);
    Color colorOf(AttendanceKind kind) => switch (kind) {
      AttendanceKind.present => present,
      AttendanceKind.absent || AttendanceKind.absentExcused => absent,
      AttendanceKind.late || AttendanceKind.lateExcused => late,
      _ => other,
    };
    final now = facts.now;
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget dot(Color color, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    Widget legend(Color color, String key) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot(color, 8),
        const SizedBox(width: 5),
        Text(
          context.tr(key),
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < 5; index++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final day = DateTime(
                        monday.year,
                        monday.month,
                        monday.day + index,
                      );
                      final records =
                          facts.attendance
                              .where((record) => _sameDay(record.date, day))
                              .toList()
                            ..sort(
                              (a, b) =>
                                  a.lessonNumber.compareTo(b.lessonNumber),
                            );
                      return Column(
                        children: [
                          Text(
                            _shortWeekday(context, day).toUpperCase(),
                            style: muted,
                          ),
                          const SizedBox(height: 5),
                          if (records.isEmpty)
                            Text('–', style: muted)
                          else
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 4,
                              runSpacing: 5,
                              children: [
                                for (final record in records)
                                  dot(colorOf(record.kind), 14),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            legend(present, 'tilePresent'),
            legend(absent, 'tileAbsent'),
            legend(late, 'tileLate'),
          ],
        ),
      ],
    );
  }
}

class _MessagesTodayTile extends StatelessWidget {
  const _MessagesTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final senders = facts.senders;
    final label = context.tr('messagesUnread');
    final value = '${facts.unreadCount}';
    switch (size) {
      case TileSize.small:
        return _GlassTile(
          label: label,
          value: value,
          trailing: senders.isEmpty ? null : _GlassAvatars(senders.take(3)),
          caption: senders.isEmpty
              ? context.tr('messagesAllRead')
              : senders.length == 1
              ? context.trArgs('todayUnreadFrom', {'sender': senders.first})
              : context.trArgs('todayUnreadFromMore', {
                  'sender': senders.first,
                  'more': '${senders.length - 1}',
                }),
          onTap: onTap,
        );
      case TileSize.wide:
        final shown = facts.unread.take(2).toList();
        return _TileCard(
          onTap: onTap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // As wide as its label, which is one long word in some
              // languages and must not break inside it.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, maxWidth: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tileLabel(context, label),
                    const SizedBox(height: 6),
                    _tileValue(context, value),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: shown.isEmpty
                    ? _tileCaption(context, context.tr('messagesAllRead'))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (index, message) in shown.indexed) ...[
                            if (index > 0) const SizedBox(height: 8),
                            _tileCaption(context, _from(context, message)),
                            _subject(context, message),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        );
      case TileSize.large:
        final shown = facts.unread.take(3).toList();
        return _TileCard(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _tileLabel(context, label)),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      fontFeatures: _tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (shown.isEmpty)
                _tileCaption(context, context.tr('messagesAllRead'))
              else
                for (final (index, message) in shown.indexed) ...[
                  if (index > 0) const SizedBox(height: 10),
                  Row(
                    children: [
                      _SenderAvatar(message.sender, radius: 16),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _subject(context, message),
                            _tileCaption(context, _from(context, message)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
            ],
          ),
        );
    }
  }

  String _from(BuildContext context, SchoolMessage message) =>
      '${message.sender} · ${_messageTime(context, message.receivedAt, facts.now)}';

  Widget _subject(BuildContext context, SchoolMessage message) => Text(
    message.subject,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
  );
}

/// Today's lucky number, warm. With no number today, as in edit mode, a
/// dash.
class _LuckyTodayTile extends StatelessWidget {
  const _LuckyTodayTile(
    this.number, {
    required this.size,
    this.onTap,
    super.key,
  });
  final LuckyNumber? number;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = SubjectColors.tone(46, Theme.of(context).brightness);
    // Lighter than the tone, as the mockup's warm tile.
    final background = Color.alphaBlend(
      tone.background.withValues(alpha: 0.6),
      _glassCardColor(context),
    );
    final value = number == null ? '–' : '${number!.number}';
    if (size == TileSize.small) {
      return _GlassTile(
        label: context.tr('luckyNumbers'),
        mark: number?.source,
        value: value,
        trailing: AppIcon(Icons.casino_outlined, size: 28, color: tone.accent),
        caption: context.tr(
          number == null ? 'tileLuckyNone' : 'luckyNumberToday',
        ),
        background: background,
        foreground: tone.foreground,
        onTap: onTap,
      );
    }
    final theme = Theme.of(context);
    return _TileCard(
      background: background,
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontSize: 52,
                  height: 60 / 52,
                  fontWeight: FontWeight.w800,
                  color: tone.foreground,
                  fontFeatures: _tabular,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MarkedTitle(
                  Text(
                    context.tr('luckyNumbers'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: tone.foreground,
                    ),
                  ),
                  number?.source,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    number == null ? 'tileLuckyNone' : 'luckyNumberWide',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    height: 18 / 13,
                    color: tone.foreground,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
