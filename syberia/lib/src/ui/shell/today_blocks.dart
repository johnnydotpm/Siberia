part of '../app_shell.dart';

/// The blocks of the Today screen, each null when it has nothing to show.
class _TodayBlocks {
  _TodayBlocks(this.context, this.controller, this.now);

  final BuildContext context;
  final AppController controller;
  final DateTime now;

  AppSnapshot get data => controller.snapshot;
  DateTime get today => DateTime(now.year, now.month, now.day);

  /// The glass design, with its own look of Today.
  bool get glass => GlassStyle.of(context);

  /// A block under its title; in the glass design the title has [icon] on
  /// a square of [tone].
  Widget section(
    String title,
    int tab,
    Widget child, {
    required IconData icon,
    required (Color, Color) tone,
    Key? key,
  }) => Column(
    key: key,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (glass)
        _GlassHeading(
          title,
          icon: icon,
          tone: tone,
          onAll: () => controller.selectTab(tab),
        )
      else
        _Heading(title, onAll: () => controller.selectTab(tab)),
      SizedBox(height: glass ? 8 : _Space.heading),
      child,
    ],
  );

  Widget spaced(Iterable<(String, Widget)> items) => _AnimatedColumn(
    spacing: _Space.item,
    children: [
      for (final (id, item) in items)
        KeyedSubtree(key: ValueKey(id), child: item),
    ],
  );

  Widget? of(TodayBlock block) => switch (block) {
    TodayBlock.currentLesson => currentLesson(),
    TodayBlock.freeDays => freeDays(),
    TodayBlock.luckyNumber => luckyNumber(),
    TodayBlock.summary => summary(),
    TodayBlock.news => news(),
    TodayBlock.grades => grades(),
    TodayBlock.homework => homework(),
    TodayBlock.events => events(),
    TodayBlock.messages => messages(),
    TodayBlock.toExcuse => toExcuse(),
    TodayBlock.notices => notices(),
    TodayBlock.meetings => meetings(),
  };

  Widget? currentLesson() {
    return KeyedSubtree(
      key: const ValueKey('today-current-lesson'),
      child: _MinuteClock(
        builder: (context, now) => glass
            ? _GlassNowCard(controller: controller, now: now)
            : _NowCard(controller: controller, now: now),
      ),
    );
  }

  Widget? freeDays() {
    final next = _nextFreeDays(data.freeDays, now);
    if (next == null) return null;
    // The glass lesson card tells of the days off under way itself.
    if (glass &&
        controller.todayLayout.visible.contains(TodayBlock.currentLesson) &&
        _glassHoliday(data.freeDays, now) != null &&
        !_todayNow(controller, now).hadToday) {
      return null;
    }
    return KeyedSubtree(
      key: const ValueKey('today-free-days'),
      child: _FreeDayCard(next, now: now),
    );
  }

  Widget? luckyNumber() {
    final numbers = data.luckyNumbers
        .where((number) => number.isFor(now))
        .toList();
    if (numbers.isEmpty) return null;
    // In the glass design it is one of the tiles: among the figures while
    // they show, else a grid of its own.
    if (glassTiles) {
      if (controller.todayLayout.shows(TodayBlock.summary)) return null;
      return _GlassWidgets(
        controller,
        items: _shownTiles(
          controller,
          lucky: numbers,
          only: const {TodayTile.lucky},
        ),
      );
    }
    return Card(
      key: const ValueKey('today-lucky-numbers'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final number in numbers)
            ListTile(
              leading: const AppIcon(Icons.casino_outlined),
              title: _MarkedTitle(
                Text(
                  context.tr('luckyNumbers'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                number.source,
              ),
              trailing: SizedBox(
                width: 64,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    '${number.number}',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Whether the figures show as the glass design's tiles, the lucky number
  /// among them.
  bool get glassTiles => glass && !controller.together;

  Widget? summary() {
    if (glassTiles) {
      final items = _shownTiles(
        controller,
        lucky: controller.todayLayout.shows(TodayBlock.luckyNumber)
            ? data.luckyNumbers.where((number) => number.isFor(now)).toList()
            : const <LuckyNumber>[],
      );
      if (items.isEmpty) return null;
      return _GlassWidgets(controller, items: items);
    }
    return _Summary(controller);
  }

  Widget? news() {
    final items = newsItems();
    if (items.isEmpty) return null;
    final since = controller.todayNews!.since;
    final theme = Theme.of(context);
    final sinceText = context.trArgs('todayNewsSince', {
      'time': _newsWhen(context, since, now, withTime: true),
    });
    final seen = TextButton(
      key: const ValueKey('today-news-seen'),
      onPressed: controller.markTodayNewsSeen,
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: glass ? 15 : null,
          fontWeight: glass ? FontWeight.w600 : FontWeight.w700,
        ),
      ),
      child: Text(context.tr('todayNewsSeen')),
    );
    if (glass) {
      return Column(
        key: const ValueKey('today-news'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GlassHeading(
            context.tr('todayNews'),
            icon: Icons.new_releases_rounded,
            tone: _GlassTones.news,
            count: items.length,
            note: sinceText,
          ),
          const SizedBox(height: 8),
          _GlassGroup(
            footer: seen,
            children: [
              for (final item in items.take(6))
                _GlassRow(
                  key: ValueKey(
                    'today-news-${item.entry.kind.name}-${item.entry.id}',
                  ),
                  leading: item.leading,
                  over: item.detail,
                  title: item.title,
                  trailing: _newsWhen(context, item.entry.at, now),
                  onTap: item.onTap,
                ),
            ],
          ),
        ],
      );
    }
    return Column(
      key: const ValueKey('today-news'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: _Heading('${context.tr('todayNews')} · ${items.length}'),
            ),
            Flexible(
              child: Text(
                sinceText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _metaStyle(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: _Space.heading),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (index, item) in items.take(6).indexed) ...[
                if (index > 0) const Divider(height: 1, indent: 68),
                ListTile(
                  key: ValueKey(
                    'today-news-${item.entry.kind.name}-'
                    '${item.entry.id}',
                  ),
                  leading: item.leading,
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _rowTitleStyle(context),
                  ),
                  subtitle: Text(
                    item.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _metaStyle(context),
                  ),
                  trailing: Text(
                    _newsWhen(context, item.entry.at, now),
                    style: _metaStyle(context),
                  ),
                  onTap: item.onTap,
                ),
              ],
              const Divider(height: 1),
              seen,
            ],
          ),
        ),
      ],
    );
  }

  /// What syncs brought since all was last seen and is still there,
  /// newest first: without what a block of its own shows, as the grades
  /// while the recent grades are on Today, and without messages read since.
  List<_NewsItem> newsItems() {
    final news = controller.todayNews;
    if (news == null || news.entries.isEmpty) return const [];
    final shown = controller.todayLayout.visible.toSet();
    final own = {
      if (shown.contains(TodayBlock.grades)) NewsKind.grade,
      if (shown.contains(TodayBlock.messages)) NewsKind.message,
      if (shown.contains(TodayBlock.homework)) NewsKind.homework,
      if (shown.contains(TodayBlock.events)) NewsKind.event,
      if (controller.isParent && shown.contains(TodayBlock.notices))
        NewsKind.notice,
    };
    final grades = {for (final item in data.grades) item.id: item};
    final messages = {for (final item in data.messages) item.id: item};
    final events = {for (final item in data.events) item.id: item};
    final announcements = {
      for (final item in data.announcements) item.id: item,
    };
    final notices = {for (final item in data.notices) item.id: item};
    final colors = Theme.of(context).brightness;
    Widget tile(IconData icon, double hue) {
      final tone = SubjectColors.tone(hue, colors);
      return _IconTile(
        icon: icon,
        background: tone.background,
        foreground: tone.foreground,
      );
    }

    String detail(String kind, String what) =>
        what.isEmpty ? context.tr(kind) : '${context.tr(kind)} · $what';
    final items = <_NewsItem>[];
    for (final entry in news.entries) {
      if (own.contains(entry.kind)) continue;
      final item = switch (entry.kind) {
        NewsKind.grade => switch (grades[entry.id]) {
          final grade? => _NewsItem(
            entry,
            title: [
              if (grade.category.isNotEmpty)
                grade.category
              else if (grade.description.isNotEmpty)
                grade.description
              else
                _SubjectScope.of(context, grade.subject),
            ].first,
            detail: detail(
              'newsGrade',
              _SubjectScope.of(context, grade.subject),
            ),
            leading: SizedBox.square(
              dimension: _IconTile.size,
              child: Center(
                child: _GradeChip(
                  grade,
                  settings: controller.gradeAverage,
                  size: _IconTile.size,
                  showNew: false,
                ),
              ),
            ),
            onTap: () => _showGradeDetails(context, grade),
          ),
          null => null,
        },
        NewsKind.message => switch (messages[entry.id]) {
          final message? when message.unread => _NewsItem(
            entry,
            title: message.subject,
            detail: detail('newsMessage', message.sender),
            leading: _SenderAvatar(message.sender),
            onTap: () => _showMessageDetail(
              context,
              controller,
              message,
              folder: context.tr('today'),
            ),
          ),
          _ => null,
        },
        NewsKind.homework => switch (events[entry.id]) {
          final event? => _NewsItem(
            entry,
            title: event.title,
            detail: detail(
              'newsHomework',
              _SubjectScope.of(context, event.subject),
            ),
            leading: tile(Icons.assignment_rounded, 32),
            onTap: () => _showHomeworkDetails(context, event),
          ),
          null => null,
        },
        NewsKind.event => switch (events[entry.id]) {
          final event? => _NewsItem(
            entry,
            title: event.title.isEmpty ? event.typeLabel : event.title,
            detail: detail(
              'newsEvent',
              '${_shortWeekday(context, event.date)} '
                  '${_shortDate(context, event.date)}',
            ),
            leading: tile(Icons.event_rounded, 352),
            onTap: () => controller.selectTab(_Pages.events),
          ),
          null => null,
        },
        NewsKind.announcement => switch (announcements[entry.id]) {
          final announcement? => _NewsItem(
            entry,
            title: announcement.title,
            detail: detail('newsAnnouncement', announcement.author),
            leading: tile(Icons.campaign_rounded, 214),
            onTap: () => controller.selectTab(_Pages.announcements),
          ),
          null => null,
        },
        NewsKind.notice => switch (notices[entry.id]) {
          final notice? => _NewsItem(
            entry,
            title: notice.category.isEmpty ? notice.text : notice.category,
            detail: detail('newsNotice', notice.teacher),
            leading: tile(Icons.chat_bubble_rounded, 262),
            onTap: () => controller.selectTab(_Pages.notices),
          ),
          null => null,
        },
      };
      if (item != null) items.add(item);
    }
    return items;
  }

  Widget? grades() {
    // Newest first: Librus gives them so, a plugin may not. Grades of one
    // day keep their order.
    final recent =
        (data.grades.indexed.toList()..sort((a, b) {
              final byDate = b.$2.date.compareTo(a.$2.date);
              return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
            }))
            .take(6)
            .map((entry) => entry.$2)
            .toList(growable: false);
    if (recent.isEmpty) return null;
    return section(
      context.tr('todayRecentGrades'),
      _Pages.grades,
      _RecentGrades(recent, settings: controller.gradeAverage),
      icon: Icons.school_rounded,
      tone: _GlassTones.grades,
      key: const ValueKey('today-recent-grades'),
    );
  }

  Widget? homework() {
    if (glass) {
      // Ticked work stays, struck through, until its day: a tap on Today
      // can take it back.
      final upcoming =
          data.events
              .where(
                (item) =>
                    item.kind == EventKind.homework &&
                    !item.date.isBefore(today),
              )
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
      if (!upcoming.any((item) => !controller.isHomeworkDone(item))) {
        return null;
      }
      return section(
        context.tr('homework'),
        _Pages.homework,
        _GlassHomework(controller, upcoming.take(3).toList(), now: now),
        icon: Icons.assignment_rounded,
        tone: _GlassTones.homework,
        key: const ValueKey('today-homework'),
      );
    }
    final homework =
        data.events
            .where(
              (item) =>
                  item.kind == EventKind.homework &&
                  !item.date.isBefore(today) &&
                  // Done is off the list of what is to do.
                  !controller.isHomeworkDone(item),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (homework.isEmpty) return null;
    return section(
      context.tr('homework'),
      _Pages.homework,
      spaced(
        homework
            .take(3)
            .map((item) => (item.id, _HomeworkCard(item, now: now))),
      ),
      icon: Icons.assignment_rounded,
      tone: _GlassTones.homework,
      key: const ValueKey('today-homework'),
    );
  }

  Widget? events() {
    final events =
        data.events
            .where(
              (item) =>
                  item.kind != EventKind.homework && !item.date.isBefore(today),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (events.isEmpty) return null;
    return section(
      context.tr('todayExams'),
      _Pages.events,
      glass
          ? _GlassEvents(events.take(3).toList())
          : spaced(events.take(3).map((item) => (item.id, _EventTile(item)))),
      icon: Icons.event_rounded,
      tone: _GlassTones.events,
      key: const ValueKey('today-events'),
    );
  }

  Widget? messages() {
    final unread = data.messages.where((item) => item.unread).toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    if (unread.isEmpty) return null;
    return section(
      context.tr('todayUnreadMessages'),
      _Pages.messages,
      spaced(
        unread
            .take(2)
            .map(
              (item) => (
                item.id,
                // Each on a card of its own, as Today's other entries.
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: _MessageRow(
                    controller,
                    item,
                    now: now,
                    onCard: true,
                    folder: context.tr('today'),
                  ),
                ),
              ),
            ),
      ),
      icon: Icons.mail_rounded,
      tone: _GlassTones.messages,
      key: const ValueKey('today-messages'),
    );
  }

  /// A parent's absences still to excuse, by day, and the days of notes
  /// sent: waiting, or accepted by the school in the last two weeks.
  /// Null when there is neither.
  ({
    List<AttendanceRecord> waiting,
    List<(DateTime, int, bool)> statuses,
    Map<DateTime, List<AttendanceRecord>> byDay,
    List<DateTime> days,
  })?
  excuseOverview() {
    final absences = _absencesToExcuse(data, now);
    final waiting = [
      for (final record in absences)
        if (controller.excuseSentAt(record) == null) record,
    ];
    // Days of notes still waiting, and of notes the school accepted.
    final pending = <DateTime, int>{};
    for (final record in absences) {
      if (controller.excuseSentAt(record) == null) continue;
      final day = DateTime(
        record.date.year,
        record.date.month,
        record.date.day,
      );
      pending[day] = (pending[day] ?? 0) + 1;
    }
    final since = DateTime(now.year, now.month, now.day - 14);
    final accepted = <DateTime, int>{};
    final views = <String?>[
      if (controller.together)
        for (final profile in controller.togetherProfiles) profile.id
      else
        controller.activeProfile?.id,
    ];
    for (final id in views) {
      for (final request in controller.absenceHistoryOf(id)) {
        if (request.planned ||
            request.recordIds.isEmpty ||
            request.at.isBefore(since)) {
          continue;
        }
        final records = [
          for (final record in data.attendance)
            if ((record.source ?? id) == id &&
                request.recordIds.contains(localId(record.id, record.source)))
              record,
        ];
        if (records.length != request.recordIds.length ||
            records.any(
              (record) => record.kind != AttendanceKind.absentExcused,
            )) {
          continue;
        }
        for (final record in records) {
          final day = DateTime(
            record.date.year,
            record.date.month,
            record.date.day,
          );
          accepted[day] = (accepted[day] ?? 0) + 1;
        }
      }
    }
    if (absences.isEmpty && accepted.isEmpty) return null;
    final statuses = [
      for (final day in pending.keys) (day, pending[day]!, false),
      for (final day in accepted.keys) (day, accepted[day]!, true),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final byDay = <DateTime, List<AttendanceRecord>>{};
    for (final record in waiting) {
      final day = DateTime(
        record.date.year,
        record.date.month,
        record.date.day,
      );
      byDay.putIfAbsent(day, () => []).add(record);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return (waiting: waiting, statuses: statuses, byDay: byDay, days: days);
  }

  Widget? toExcuse() {
    if (!controller.isParent) return null;
    final overview = excuseOverview();
    if (overview == null) return null;
    final (:waiting, :statuses, :byDay, :days) = overview;
    return section(
      context.tr('todayToExcuse'),
      _Pages.attendance,
      Card(
        child: Padding(
          padding: const EdgeInsets.all(_Space.inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (waiting.isNotEmpty)
                Text(
                  '${_lessonCount(context, waiting.length)} · '
                  '${_plural(context, days.length, 'days')}',
                  key: const ValueKey('today-to-excuse-count'),
                  style: _rowTitleStyle(context),
                ),
              for (final day in days.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_shortWeekday(context, day)} '
                          '${_shortDate(context, day)} · '
                          '${_lessonCount(context, byDay[day]!.length)}',
                          style: _metaStyle(context),
                        ),
                      ),
                      for (final source in {
                        for (final record in byDay[day]!) record.source,
                      })
                        if (source != null)
                          Flexible(child: _ProfileMark(source)),
                    ],
                  ),
                ),
              if (statuses.isNotEmpty)
                Padding(
                  key: const ValueKey('today-excuse-sent'),
                  padding: EdgeInsets.only(top: waiting.isEmpty ? 0 : 8),
                  child: Column(
                    children: [
                      for (final (day, lessons, done) in statuses.take(3))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${_shortWeekday(context, day)} '
                                  '${_shortDate(context, day)} · '
                                  '${_lessonCount(context, lessons)}',
                                  style: _metaStyle(context),
                                ),
                              ),
                              Text(
                                context.tr(
                                  done
                                      ? 'excuseStatusAccepted'
                                      : 'excuseStatusWaiting',
                                ),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: done
                                          ? Theme.of(context)
                                                .colorScheme
                                                .tertiary
                                          : Theme.of(context)
                                                .colorScheme
                                                .primary,
                                    ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (waiting.isNotEmpty)
                    FilledButton.tonalIcon(
                      key: const ValueKey('today-excuse-button'),
                      icon: const AppIcon(Icons.edit_note_rounded),
                      label: Text(context.tr('excuseButton')),
                      onPressed: () => _showExcuseSheet(context, controller),
                    ),
                  if (statuses.isNotEmpty)
                    OutlinedButton(
                      key: const ValueKey('today-excuse-history'),
                      onPressed: () =>
                          _showAbsenceRequests(context, controller),
                      child: Text(context.tr('excuseStatusSent')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      icon: Icons.edit_note_rounded,
      tone: _GlassTones.excuse,
      key: const ValueKey('today-to-excuse'),
    );
  }

  Widget? notices() {
    if (!controller.isParent) return null;
    // Calendar days: across a change of the clocks 14 times 24 hours would
    // not land on midnight.
    final since = DateTime(today.year, today.month, today.day - 14);
    final recent =
        data.notices.where((item) => !item.date.isBefore(since)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    if (recent.isEmpty) return null;
    return section(
      context.tr('todayNotices'),
      _Pages.notices,
      spaced(recent.take(2).map((item) => (item.id, _NoticeCard(item)))),
      icon: Icons.chat_bubble_rounded,
      tone: _GlassTones.notices,
      key: const ValueKey('today-notices'),
    );
  }

  Widget? meetings() {
    if (!controller.isParent) return null;
    final until = DateTime(today.year, today.month, today.day + 30);
    final meetings =
        data.events
            .where(
              (item) =>
                  !item.date.isBefore(today) &&
                  !item.date.isAfter(until) &&
                  _eventType(item).type == _EventType.meeting,
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (meetings.isEmpty) return null;
    return section(
      context.tr('todayMeetings'),
      _Pages.events,
      spaced(meetings.take(1).map((item) => (item.id, _EventTile(item)))),
      icon: Icons.groups_rounded,
      tone: _GlassTones.meetings,
      key: const ValueKey('today-meetings'),
    );
  }
}

/// One thing a sync brought, as Today lists it.
class _NewsItem {
  const _NewsItem(
    this.entry, {
    required this.title,
    required this.detail,
    required this.leading,
    required this.onTap,
  });

  final NewsEntry entry;
  final String title;

  /// Its kind, and its subject or who it is from.
  final String detail;
  final Widget leading;
  final VoidCallback onTap;
}

/// When something new came: the time today, and the day before that.
String _newsWhen(
  BuildContext context,
  DateTime at,
  DateTime now, {
  bool withTime = false,
}) {
  if (calendarDaysBetween(at, now) <= 0) return _time(at);
  final day = _gradeWhen(context, at, now);
  return withTime ? '$day ${_time(at)}' : day;
}
