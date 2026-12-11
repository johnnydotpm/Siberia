part of '../app_shell.dart';

Future<void> _showTimetableSettings(
  BuildContext context,
  AppController controller,
) => showAppSheet<void>(
  context: context,
  compact: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('timetable-settings-sheet'),
        padding: const EdgeInsets.fromLTRB(_Space.sheet, 0, _Space.sheet, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('timetableStyle'),
              style: _sheetTitleStyle(context),
            ),
            const SizedBox(height: 12),
            _Segmented<TimetableView>(
              key: const ValueKey('settings-timetable-style'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: TimetableView.timeline,
                  label: Text(context.tr('timetableStyleClassic')),
                  icon: const AppIcon(Icons.view_timeline_rounded),
                ),
                ButtonSegment(
                  value: TimetableView.list,
                  label: Text(context.tr('timetableStyleCompact')),
                  icon: const AppIcon(Icons.view_agenda_rounded),
                ),
              ],
              selected: {controller.timetableView},
              onSelectionChanged: (selection) {
                HapticFeedback.selectionClick();
                controller.setTimetableView(selection.first);
              },
            ),
            const SizedBox(height: 12),
            _SwitchTile(
              key: const ValueKey('settings-merge-lessons'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('mergeTimetableLessons')),
              subtitle: Text(context.tr('mergeTimetableLessonsDescription')),
              value: controller.mergeTimetableLessons,
              onChanged: controller.setMergeTimetableLessons,
            ),
            _SwitchTile(
              key: const ValueKey('settings-show-breaks'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('showTimetableBreaks')),
              value: controller.showTimetableBreaks,
              onChanged: controller.setShowTimetableBreaks,
            ),
          ],
        ),
      ),
    ),
  ),
);

class _Timetable extends StatefulWidget {
  const _Timetable(this.controller, {this.reselected});
  final AppController controller;

  /// Fires when the tab is tapped while open: back to today.
  final _Reselect? reselected;
  @override
  State<_Timetable> createState() => _TimetableState();
}

class _TimetableState extends State<_Timetable>
    with SingleTickerProviderStateMixin {
  DateTime? selectedDay;
  bool loading = false;
  Timer? _clock;

  /// The pages are days, counted from [_anchor] at page [_anchorPage]:
  /// weekdays, and weekend days with lessons, as in the strip.
  static const _anchorPage = 100000;
  DateTime _anchor = DateTime(2000);
  Set<DateTime> _weekendDays = const {};
  PageController? _pages;

  /// Changes with the anchor, for pages counted afresh.
  int _generation = 0;

  /// While the pages move to a day picked in the strip, the days they pass
  /// are not picked on the way.
  bool _moving = false;

  /// Controllers of days counted afresh, let go once no pages use them:
  /// the days of a week swiped away still slide out on theirs.
  final _retired = <PageController>[];

  /// A week swiped to in the strip turns the days with it: the day on
  /// screen slides away as the new one comes in from the side of its week.
  late final _turn = AnimationController(
    vsync: this,
    value: 1,
    duration: _Motion.page,
  );

  /// Which way the days turn: 1 to a later week, -1 to an earlier one.
  int _turnStep = 1;

  /// The days on screen, with the key of their place, and those sliding
  /// away in a turn.
  int _shownKey = 0;
  Widget? _shown;
  ({int key, Widget days})? _leaving;

  /// The days drawn already, and what they were drawn from. A swipe that
  /// passes the middle picks another day, and the days on screen are handed
  /// back as they were, so that frame, under the finger, stays light.
  final _dayPages = <DateTime, Widget>{};
  Object? _dayPagesFrom;
  var _tick = 0;

  /// Weeks, by their Monday, on their way, and those that came back with
  /// no lessons, as in the holidays. A week with lessons is known by them,
  /// so one a sync leaves out is loaded again.
  final _loadingWeeks = <DateTime>{};
  final _emptyWeeks = <DateTime>{};

  /// The sync the empty weeks were found before: a later one may have
  /// brought lessons for them, so they are asked for again.
  DateTime? _emptyWeeksOf;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      // The lesson on now moves on: the days are drawn again.
      if (mounted) setState(() => _tick++);
    });
    widget.reselected?.addListener(_onReselected);
  }

  @override
  void didUpdateWidget(_Timetable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reselected != widget.reselected) {
      oldWidget.reselected?.removeListener(_onReselected);
      widget.reselected?.addListener(_onReselected);
    }
  }

  @override
  void dispose() {
    widget.reselected?.removeListener(_onReselected);
    _clock?.cancel();
    _turn.dispose();
    _pages?.dispose();
    for (final pages in _retired) {
      pages.dispose();
    }
    super.dispose();
  }

  void _onReselected() {
    if (widget.reselected?.page == 1 && mounted) _goToToday();
  }

  /// The day the timetable opens at: today, or the next day with lessons.
  DateTime _home() => _nearestDayWithLessons(
    clock.now(),
    widget.controller.snapshot.lessons.map((lesson) => _day(lesson.start)),
  );

  /// A pull on a day: a sync, then the week on screen if the sync did not
  /// bring it, as a week in the past.
  Future<void> _refresh() async {
    await widget.controller.sync();
    final day = selectedDay;
    if (mounted && day != null) await _loadWeekOf(day);
  }

  /// Back to [_home], as the Calendar's "Today" does.
  void _goToToday() {
    final home = _home();
    if (home == selectedDay) return;
    HapticFeedback.selectionClick();
    _goTo(home);
  }

  DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

  DateTime _mondayOf(DateTime day) =>
      DateTime(day.year, day.month, day.day - day.weekday + 1);

  DateTime _nearestDayWithLessons(
    DateTime requested,
    Iterable<DateTime> lessonDays,
  ) {
    final normalized = _day(requested);
    final candidates =
        lessonDays.map(_day).where((day) => !day.isBefore(normalized)).toList()
          ..sort();
    return candidates.isEmpty ? normalized : candidates.first;
  }

  bool _schoolDay(DateTime day) =>
      day.weekday <= 5 || _weekendDays.contains(day);

  /// The next day of the strip after [day], or before it.
  DateTime _step(DateTime day, int step) {
    var next = day;
    do {
      next = DateTime(next.year, next.month, next.day + step);
    } while (!_schoolDay(next));
    return next;
  }

  /// The day at [page], counted from [from], or else from [_anchor].
  DateTime _dayAt(int page, {DateTime? from}) {
    final steps = page - _anchorPage;
    var day = from ?? _anchor;
    for (var index = 0; index < steps.abs(); index++) {
      day = _step(day, steps.sign);
    }
    return day;
  }

  int _pageOf(DateTime day) {
    var page = _anchorPage;
    if (day.isAfter(_anchor)) {
      var next = _step(_anchor, 1);
      while (!next.isAfter(day)) {
        page++;
        next = _step(next, 1);
      }
    } else {
      var next = _step(_anchor, -1);
      while (!next.isBefore(day)) {
        page--;
        next = _step(next, -1);
      }
    }
    return page;
  }

  /// Counts the pages from [day] afresh, which shows it at once.
  void _anchorAt(DateTime day) {
    final old = _pages;
    _anchor = day;
    _pages = PageController(initialPage: _anchorPage);
    _generation++;
    if (old != null) {
      _retired.add(old);
      WidgetsBinding.instance.addPostFrameCallback((_) => _letGo());
    }
  }

  /// Disposes the controllers of days no longer on screen.
  void _letGo() => _retired.removeWhere((pages) {
    if (pages.hasClients) return false;
    pages.dispose();
    return true;
  });

  /// Picks [day]; the strip shows its week.
  void _select(DateTime day) => selectedDay = day;

  /// A week swiped to in the strip, [step] weeks on: the same day of it, or
  /// its Friday when that day is a weekend one with no lessons there. The
  /// days turn with the strip, from the side the week lies on.
  void _swipeWeek(int step) {
    final from = selectedDay!;
    var day = DateTime(from.year, from.month, from.day + 7 * step);
    if (!_schoolDay(day)) {
      day = DateTime(day.year, day.month, day.day + 5 - day.weekday);
    }
    final shown = _shown;
    final turn = shown != null && !_reduceMotion(context);
    setState(() {
      if (turn) {
        _leaving = (key: _shownKey, days: shown);
        _shownKey++;
        _turnStep = step;
      }
      _select(day);
      _anchorAt(day);
    });
    if (turn) {
      _turn.forward(from: 0).then((_) {
        if (!mounted) return;
        setState(() => _leaving = null);
        WidgetsBinding.instance.addPostFrameCallback((_) => _letGo());
      });
    }
    _loadWeekOf(day);
  }

  /// [days] in a turn: the leaving ones slide away and take no touches,
  /// the coming ones slide in after them, as one band.
  Widget _turning(Widget days, {required bool leaving}) {
    final step = _turnStep.toDouble();
    return SlideTransition(
      position: _turn.drive(
        Tween(
          begin: leaving ? Offset.zero : Offset(step, 0),
          end: leaving ? Offset(-step, 0) : Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      textDirection: Directionality.of(context),
      child: IgnorePointer(ignoring: leaving, child: days),
    );
  }

  /// A day swiped to.
  void _pageChanged(int page) {
    if (_moving) return;
    final day = _dayAt(page);
    setState(() => _select(day));
    _loadWeekOf(day);
  }

  /// Loads the week of [day] when nothing of it is here yet, as when the
  /// days are swiped back past Monday.
  Future<void> _loadWeekOf(DateTime day) async {
    final monday = _mondayOf(day);
    final weekEnd = DateTime(monday.year, monday.month, monday.day + 7);
    if (_loadingWeeks.contains(monday) || _emptyWeeks.contains(monday)) {
      return;
    }
    final known = widget.controller.snapshot.lessons.any(
      (lesson) =>
          !lesson.start.isBefore(monday) && lesson.start.isBefore(weekEnd),
    );
    if (known) return;
    setState(() => _loadingWeeks.add(monday));
    try {
      final lessons = await widget.controller.fetchTimetableWeek(monday);
      if (lessons.isEmpty) _emptyWeeks.add(monday);
    } on Object {
      if (mounted && _mondayOf(selectedDay!) == monday) {
        _Notifier.of(context).show(context.tr('timetableLoadFailed'));
      }
    } finally {
      if (mounted) setState(() => _loadingWeeks.remove(monday));
    }
  }

  Future<void> _pickDay() async {
    final now = clock.now();
    final lessonDays = widget.controller.snapshot.lessons
        .map((lesson) => _day(lesson.start))
        .toSet();
    final picked = await showAppDialog<DateTime>(
      context: context,
      builder: (context) => _TimetableCalendarDialog(
        initialDate: selectedDay ?? now,
        firstDate: DateTime(now.year - 3),
        lastDate: DateTime(now.year + 3, 12, 31),
        lessonDays: lessonDays,
      ),
    );
    if (picked == null || !mounted) return;
    final week = _mondayOf(_day(picked));
    setState(() {
      _select(_day(picked));
      _anchorAt(_day(picked));
      loading = true;
      _loadingWeeks.add(week);
    });
    try {
      var probe = picked;
      for (var attempt = 0; attempt < 4; attempt++) {
        final fetched = await widget.controller.fetchTimetableWeek(probe);
        final available = fetched
            .map((lesson) => _day(lesson.start))
            .where((day) => !day.isBefore(_day(picked)))
            .toList();
        if (available.isNotEmpty) break;
        probe = DateTime(probe.year, probe.month, probe.day + 7);
      }
      if (mounted) {
        final availableDays = widget.controller.snapshot.lessons.map(
          (lesson) => _day(lesson.start),
        );
        final day = _nearestDayWithLessons(picked, availableDays);
        if (day != selectedDay) {
          setState(() {
            _select(day);
            _anchorAt(day);
          });
        }
      }
    } on Object {
      if (mounted) {
        _Notifier.of(context).show(context.tr('timetableLoadFailed'));
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          _loadingWeeks.remove(week);
        });
      }
    }
  }

  /// A day picked in the strip opens as it is, free or not, as a swipe
  /// would show it.
  void _selectFromStrip(DateTime day) {
    HapticFeedback.selectionClick();
    _goTo(_day(day));
  }

  /// Slides the pages to [day], or shows it at once when it is far.
  Future<void> _goTo(DateTime day) async {
    final pages = _pages;
    setState(() => _select(day));
    if (pages == null || !pages.hasClients) return;
    final from = pages.page?.round() ?? _anchorPage;
    final to = _pageOf(day);
    if (to == from) return;
    if ((to - from).abs() > 5 || _reduceMotion(context)) {
      setState(() => _anchorAt(day));
      return;
    }
    _moving = true;
    try {
      await pages.animateToPage(
        to,
        duration: _Motion.page,
        curve: Curves.easeOutCubic,
      );
    } finally {
      _moving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<Lesson>>{};
    for (final item in widget.controller.snapshot.lessons) {
      final day = DateTime(item.start.year, item.start.month, item.start.day);
      groups.putIfAbsent(day, () => []).add(item);
    }
    final now = clock.now();
    final synced = widget.controller.snapshot.lastSync;
    if (synced != _emptyWeeksOf) {
      _emptyWeeksOf = synced;
      _emptyWeeks.clear();
    }
    // A day asked for from elsewhere is shown at once.
    if (widget.controller.takeTimetableDay() case final day?
        when day != selectedDay) {
      _select(day);
      if (_pages != null) _anchorAt(day);
    }
    selectedDay ??= _nearestDayWithLessons(now, groups.keys);
    final weekendDays = {
      for (final day in groups.keys)
        if (day.weekday > 5) day,
    };
    // Days come in as weeks load; with a weekend day among them, the pages
    // are counted afresh from the day on screen.
    if (_pages == null || !setEquals(weekendDays, _weekendDays)) {
      _weekendDays = weekendDays;
      _anchorAt(selectedDay!);
    }
    final monday = _mondayOf(selectedDay!);
    // Everything the days are drawn from; when any of it changes, they are
    // drawn afresh.
    final controller = widget.controller;
    final from = (
      controller.snapshot.lessons,
      controller.snapshot.events,
      controller.snapshot.freeDays,
      controller.timetableView,
      controller.mergeTimetableLessons,
      controller.showTimetableBreaks,
      _loadingWeeks.join(),
      _tick,
      _home(),
    );
    if (from != _dayPagesFrom) {
      _dayPagesFrom = from;
      _dayPages.clear();
    }
    final eventDays = {
      for (final event in widget.controller.snapshot.events) _day(event.date),
    };
    final today = _day(now);
    final insets = _chromeInsets(context);
    // A week of the strip: its weekdays, and its weekend days with lessons.
    // Half the gap between days at each end, so in a change of week the
    // weeks pass one another with the same gap.
    Widget weekOf(DateTime monday) {
      final days = List.generate(
        5,
        (index) => DateTime(monday.year, monday.month, monday.day + index),
      );
      final weekEnd = DateTime(monday.year, monday.month, monday.day + 7);
      for (final day in groups.keys.where(
        (day) =>
            day.weekday > 5 && !day.isBefore(monday) && day.isBefore(weekEnd),
      )) {
        if (!days.any((item) => _sameDay(item, day))) days.add(day);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Row(
          children: [
            for (final (index, day) in days.indexed) ...[
              // Expressive: a connected button group, 2 points apart.
              if (index > 0)
                SizedBox(
                  width: ExpressiveStyle.of(context) ? Space.connected : 6,
                ),
              Expanded(
                child: _DayChip(
                  first: index == 0,
                  last: index == days.length - 1,
                  key: ValueKey(
                    'timetable-day-${DateFormat('yyyy-MM-dd').format(day)}',
                  ),
                  day: day,
                  today: _sameDay(day, today),
                  hasLessons: groups.containsKey(day),
                  hasEvents: eventDays.contains(day),
                  onTap: () => _selectFromStrip(day),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // Days swipe like pages, as in the Calendar of an iPhone. Counted from
    // the anchor they were drawn with, so days sliding away in a turn stay
    // the days they were.
    final generation = _generation;
    final anchor = _anchor;
    final shown = PageView.builder(
      key: ValueKey(generation),
      controller: _pages,
      // The days either side are drawn while nothing moves, not as a swipe
      // begins.
      allowImplicitScrolling: true,
      onPageChanged: (page) {
        if (generation == _generation) _pageChanged(page);
      },
      itemBuilder: (context, page) {
        final day = _dayAt(page, from: anchor);
        return _dayPages[day] ??= _dayPage(context, day, groups, now);
      },
    );
    _shown = shown;
    // A pull on a day refreshes. Material's indicator comes at the top, under
    // the bar, as on the other pages; as on iOS, the gap the pull opens under
    // the day's date shows the spinner.
    return _Refresh(
      controller: widget.controller,
      onRefresh: _refresh,
      nested: true,
      child: Column(
        children: [
          SizedBox(height: insets.top),
          Padding(
            // With the strip's own 3, the last day ends 16 from the edge,
            // as the cards below do; the calendar's symbol starts at 16.
            padding: const EdgeInsets.fromLTRB(4, 8, 13, 0),
            child: Row(
              children: [
                IconButton(
                  onPressed: loading ? null : _pickDay,
                  icon: loading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const AppIcon(Icons.calendar_month_rounded),
                  tooltip: context.tr('chooseDate'),
                ),
                Expanded(
                  child: ClipRect(
                    // Read by the chips, so a week going away lets go of its
                    // day too and one day shows picked.
                    child: _StripSelection(
                      day: selectedDay!,
                      child: _WeekStrip(
                        monday: monday,
                        week: weekOf,
                        onTurned: _swipeWeek,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_leaving case final leaving?)
                    KeyedSubtree(
                      key: ValueKey(leaving.key),
                      child: _turning(leaving.days, leaving: true),
                    ),
                  KeyedSubtree(
                    key: ValueKey(_shownKey),
                    child: _turning(shown, leaving: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One day: its date, and its lessons under it.
  Widget _dayPage(
    BuildContext context,
    DateTime day,
    Map<DateTime, List<Lesson>> groups,
    DateTime now,
  ) {
    final controller = widget.controller;
    final lessons = groups[day] ?? const <Lesson>[];
    final dayEvents = controller.snapshot.events
        .where(
          (event) => event.kind == EventKind.exam && _sameDay(event.date, day),
        )
        .toList(growable: false);
    final daysOff = _freeDaysOn(controller.snapshot.freeDays, day);
    final mergeLessons = controller.mergeTimetableLessons;
    final showBreaks = controller.showTimetableBreaks;
    final placed = _placeTests(
      _lessonBlocks(lessons, merge: mergeLessons),
      dayEvents,
    );
    final view = controller.timetableView;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final title = _capitalize(
      (day.year == now.year
              ? DateFormat.MMMMEEEEd(locale)
              : DateFormat.yMMMMEEEEd(locale))
          .format(day),
    );
    final insets = _chromeInsets(context);
    final waiting = lessons.isEmpty && _loadingWeeks.contains(_mondayOf(day));
    return _TimetableDay(
      key: ValueKey(day),
      title: title,
      // Away from today, the way back.
      onToday: day == _home() ? null : _goToToday,
      // Today opens at the lesson on now, or the next one.
      focus: _sameDay(day, now),
      padding: lessons.isEmpty
          ? EdgeInsets.fromLTRB(16, 0, 16, 24 + insets.bottom)
          : EdgeInsets.fromLTRB(12, 4, 16, 24 + insets.bottom),
      builder: (context, focusKey) => lessons.isEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (waiting)
                  const _LessonsSkeleton(key: ValueKey('timetable-loading'))
                else ...[
                  // A holiday says so, instead of "No data".
                  for (final dayOff in daysOff) ...[
                    _FreeDayCard(dayOff),
                    const SizedBox(height: 8),
                  ],
                  for (final event in dayEvents) ...[
                    _EventTile(event),
                    const SizedBox(height: 8),
                  ],
                  if (dayEvents.isEmpty && daysOff.isEmpty)
                    _Empty(
                      context.tr('emptyDay'),
                      icon: Icons.free_breakfast_rounded,
                    ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Some lessons off for the class.
                for (final dayOff in daysOff)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: _FreeDayCard(dayOff),
                  ),
                // Entries that belong to no lesson of the day.
                for (final event in placed.unplaced)
                  Padding(
                    key: ValueKey('timetable-day-event-${event.id}'),
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: _EventTile(event),
                  ),
                _DayTests(
                  byLesson: placed.byLesson,
                  child: view == TimetableView.timeline
                      ? _TimetableTimeline(
                          lessons,
                          mergeLessons: mergeLessons,
                          showBreaks: showBreaks,
                          focusKey: focusKey,
                        )
                      : _TimetableList(
                          lessons,
                          mergeLessons: mergeLessons,
                          showBreaks: showBreaks,
                          focusKey: focusKey,
                        ),
                ),
              ],
            ),
    );
  }
}

/// A page of the timetable: the date, and the day under it, which scrolls
/// only when it does not fit. With [focus], it opens at the lesson on now
/// or the next one, with a little of the one before above it.
class _TimetableDay extends StatefulWidget {
  const _TimetableDay({
    required this.title,
    required this.padding,
    required this.builder,
    this.focus = false,
    this.onToday,
    super.key,
  });

  final String title;

  /// Shows "Today" beside the date, to go back to it.
  final VoidCallback? onToday;
  final EdgeInsets padding;
  final bool focus;

  /// The day's content; the lesson to open at takes the key.
  final Widget Function(BuildContext context, GlobalKey focusKey) builder;

  @override
  State<_TimetableDay> createState() => _TimetableDayState();
}

class _TimetableDayState extends State<_TimetableDay> {
  final _scroll = ScrollController();
  final _focusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() {
    final box = _focusKey.currentContext?.findRenderObject();
    if (!mounted || box == null || !_scroll.hasClients) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final position = _scroll.position;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    // Seen whole already.
    if (position.pixels <= top && position.pixels >= bottom) return;
    position.jumpTo(
      (top - 48).clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          14,
          widget.onToday == null ? 16 : 8,
          10,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (widget.onToday != null)
              TextButton(
                key: const ValueKey('timetable-today'),
                onPressed: widget.onToday,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                // Bolder, in the page's own typeface.
                child: Text(
                  context.tr('today'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        // Pulled down, the timetable refreshes; so it moves even when the
        // day fits. As on iOS, the spinner shows in the gap under the date.
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ?_refreshSliver(context),
            SliverPadding(
              padding: widget.padding,
              sliver: SliverToBoxAdapter(
                child: widget.builder(context, _focusKey),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The tests of the day in the timetable, by the lesson they are written in.
class _DayTests extends InheritedWidget {
  const _DayTests({required this.byLesson, required super.child});

  final Map<String, List<SchoolEvent>> byLesson;

  static List<SchoolEvent> of(BuildContext context, _LessonBlock block) =>
      context
          .dependOnInheritedWidgetOfExactType<_DayTests>()
          ?.byLesson[block.lesson.id] ??
      const [];

  @override
  bool updateShouldNotify(_DayTests oldWidget) =>
      oldWidget.byLesson != byLesson;
}

/// Puts each test of a day on its lesson: the lesson with its number and
/// subject, else the first lesson of its subject, else the lesson with its
/// number. Entries that fit no lesson, like a school trip, come back apart.
({Map<String, List<SchoolEvent>> byLesson, List<SchoolEvent> unplaced})
_placeTests(List<_LessonBlock> blocks, Iterable<SchoolEvent> tests) {
  String normal(String value) => value.trim().toLowerCase();
  final byLesson = <String, List<SchoolEvent>>{};
  final unplaced = <SchoolEvent>[];
  for (final test in tests) {
    // In the view together, only a lesson of the test's own profile.
    final own = blocks.where((block) => block.lesson.source == test.source);
    bool sameNumber(_LessonBlock block) =>
        test.lessonNumber != null &&
        block.lessons.any((lesson) => lesson.lessonNumber == test.lessonNumber);
    bool sameSubject(_LessonBlock block) =>
        normal(block.lesson.subject) == normal(test.subject);
    final block =
        own
            .where((block) => sameNumber(block) && sameSubject(block))
            .firstOrNull ??
        own.where(sameSubject).firstOrNull ??
        own.where(sameNumber).firstOrNull;
    if (block == null) {
      unplaced.add(test);
    } else {
      byLesson.putIfAbsent(block.lesson.id, () => []).add(test);
    }
  }
  return (byLesson: byLesson, unplaced: unplaced);
}

/// "Kartkówka" on a lesson card in the colour and with the icon of its kind,
/// as in the calendar; "+1" when there is more than one test.
class _TestPill extends StatelessWidget {
  const _TestPill(this.tests, {this.hue, this.compact = false});
  final List<SchoolEvent> tests;

  /// The hue index of the card below, if it has one: a test of a near hue
  /// gets an outline so it does not melt into the card.
  final int? hue;

  /// Only the icon, in a narrow card.
  final bool compact;

  static const _maxWidth = 130.0;

  /// The icon alone, with its padding and outline.
  static const compactWidth = 12.0 + 10 + 2;
  static const _labelStyle = TextStyle(
    fontSize: 11.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );

  /// "Kartkówka", or "Kartkówka +1" for two tests.
  static String labelOf(BuildContext context, List<SchoolEvent> tests) {
    final first = tests.first;
    return [
      first.typeLabel.isNotEmpty ? first.typeLabel : context.tr('lessonTest'),
      if (tests.length > 1) '+${tests.length - 1}',
    ].join(' ');
  }

  /// How wide the whole label stands: icon, text and padding.
  static double fullWidth(BuildContext context, List<SchoolEvent> tests) =>
      math.min(
        _maxWidth,
        12 +
            4 +
            16 +
            2 +
            _textWidth(context, labelOf(context, tests), _labelStyle),
      );

  @override
  Widget build(BuildContext context) {
    final first = tests.first;
    final type = _eventType(first).type;
    final colors = type.colors(Theme.of(context).brightness);
    final label = labelOf(context, tests);
    final near =
        hue != null &&
        type.hue != null &&
        _hueDistance(hue! * 360 / SubjectColors.hueCount, type.hue!) < 45;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: compact ? 40 : _maxWidth),
        child: DecoratedBox(
          key: ValueKey('timetable-test-${first.id}'),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(
              ExpressiveStyle.of(context) ? 8 : 11,
            ),
            border: near
                ? Border.all(color: colors.foreground.withValues(alpha: 0.35))
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 5 : 8,
              vertical: 3,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 15),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(type.icon, size: 12, color: colors.foreground),
                  if (!compact) ...[
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _labelStyle.copyWith(color: colors.foreground),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far apart two hues are around the colour wheel, in degrees.
double _hueDistance(double a, double b) {
  final distance = (a - b).abs() % 360;
  return distance > 180 ? 360 - distance : distance;
}

/// A lesson as the timetable shows it: a double lesson is one block.
class _LessonBlock {
  const _LessonBlock(this.lesson, this.lessons);

  /// The first lesson, ending when the last one ends.
  final Lesson lesson;
  final List<Lesson> lessons;

  int get count => lessons.length;

  /// "3." or "3–4." for a double lesson.
  String? get number {
    final first = lessons.first.lessonNumber;
    final last = lessons.last.lessonNumber;
    if (first == null) return null;
    return last == null || last == first ? '$first' : '$first–$last';
  }
}

/// Joins the same lesson in a row (same subject, teacher and room, at most a
/// short break apart) into one block.
List<_LessonBlock> _lessonBlocks(
  Iterable<Lesson> lessons, {
  bool merge = true,
}) {
  final sorted = [...lessons]..sort((a, b) => a.start.compareTo(b.start));
  final groups = <List<Lesson>>[];
  // In the view together the lessons of two schools come between each
  // other; a lesson goes on only one of its own profile's.
  final lastOf = <String?, List<Lesson>>{};
  for (final lesson in sorted) {
    final last = lastOf[lesson.source]?.last;
    if (merge &&
        last != null &&
        !last.cancelled &&
        !lesson.cancelled &&
        last.subject == lesson.subject &&
        last.teacher == lesson.teacher &&
        last.room == lesson.room &&
        _sameDay(last.start, lesson.start) &&
        !lesson.start.isBefore(last.end) &&
        lesson.start.difference(last.end).inMinutes <= 15) {
      lastOf[lesson.source]!.add(lesson);
    } else {
      final group = [lesson];
      groups.add(group);
      lastOf[lesson.source] = group;
    }
  }
  return [
    for (final group in groups)
      _LessonBlock(group.first.copyWith(end: group.last.end), group),
  ];
}

/// "s. 207 · Teacher Alpha", or "2 lessons · s. 207 · …" for a double lesson.
/// An absent teacher is said to be.
String _blockDetails(BuildContext context, _LessonBlock block) {
  final lesson = block.lesson;
  final absent = _FreeDaysScope.absenceFor(context, lesson) != null;
  return [
    if (block.count > 1) _lessonCount(context, block.count),
    if (lesson.room.isNotEmpty) _room(context, lesson.room),
    if (absent && lesson.teacher.isNotEmpty)
      '${lesson.teacher} – ${context.tr('teacherAbsent')}'
    else
      lesson.teacher,
  ].where((value) => value.isNotEmpty).join(' · ');
}

/// "s. 101" in Polish, "каб. 101" in Russian.
String _room(BuildContext context, String room) =>
    '${context.tr('roomShort')} $room';

String _lessonCount(BuildContext context, int count) {
  if (count == 1) return context.tr('lessonsOne').replaceAll('%d', '1');
  final few =
      (2 <= count % 10 && count % 10 <= 4) &&
      !(12 <= count % 100 && count % 100 <= 14);
  return context
      .tr(few ? 'widgetLessonsFew' : 'widgetLessonsMany')
      .replaceAll('%d', '$count');
}

String _time(DateTime value) => DateFormat('HH:mm').format(value);

/// The lesson block running at [now], if any.
_LessonBlock? _currentBlock(List<_LessonBlock> blocks, DateTime now) {
  for (final block in blocks) {
    if (!block.lesson.cancelled &&
        !now.isBefore(block.lesson.start) &&
        now.isBefore(block.lesson.end)) {
      return block;
    }
  }
  return null;
}

/// A weekday in the strip above the timetable.
/// The day picked in the timetable, for the chips of the strip, those of a
/// week sliding away included.
class _StripSelection extends InheritedWidget {
  const _StripSelection({required this.day, required super.child});

  final DateTime day;

  static DateTime of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StripSelection>()!.day;

  @override
  bool updateShouldNotify(_StripSelection oldWidget) => day != oldWidget.day;
}

/// The strip's weeks, turned by a swipe as pages are: the week follows the
/// finger with the next or the last one after it, and let go past the
/// middle, or flung, the strip goes on to that week and [onTurned] picks
/// a day in it. A week picked otherwise slides in as one band with the last.
class _WeekStrip extends StatefulWidget {
  const _WeekStrip({
    required this.monday,
    required this.week,
    required this.onTurned,
  });

  /// The week of the day picked.
  final DateTime monday;

  /// A week's days, from its Monday.
  final Widget Function(DateTime monday) week;

  /// A week swiped to: 1 the next, -1 the last.
  final ValueChanged<int> onTurned;

  @override
  State<_WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<_WeekStrip>
    with SingleTickerProviderStateMixin {
  /// Where the strip is, in weeks from the first one it showed.
  late final DateTime _origin = widget.monday;
  late final _place = AnimationController.unbounded(vsync: this);

  /// The week the strip is at or on its way to; none while a finger has it.
  int? _heading = 0;

  double _width = 1;

  /// The weeks drawn, by their place, handed back as they were while the
  /// strip moves.
  final _weeks = <int, Widget>{};

  /// The spring the days below settle on, as pages do.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 0.5,
    stiffness: 100,
    ratio: 1.1,
  );

  int _indexOf(DateTime monday) =>
      (DateTime.utc(monday.year, monday.month, monday.day)
                  .difference(
                    DateTime.utc(_origin.year, _origin.month, _origin.day),
                  )
                  .inDays /
              7)
          .round();

  DateTime _mondayAt(int index) =>
      DateTime(_origin.year, _origin.month, _origin.day + 7 * index);

  /// 1 when a later week lies to the right, -1 when to the left.
  double get _direction =>
      Directionality.of(context) == ui.TextDirection.rtl ? -1 : 1;

  @override
  void didUpdateWidget(_WeekStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.monday == oldWidget.monday || _heading == null) return;
    final to = _indexOf(widget.monday);
    if (to == _heading) return;
    _heading = to;
    if (_reduceMotion(context) || (to - _place.value).abs() > 1) {
      _place.value = to.toDouble();
    } else {
      _place.animateTo(
        to.toDouble(),
        duration: _Motion.page,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  void _start(DragStartDetails details) {
    _heading = null;
    _place.stop();
  }

  void _update(DragUpdateDetails details) {
    final at = _indexOf(widget.monday);
    _place.value = (_place.value - _direction * details.primaryDelta! / _width)
        .clamp(at - 1.0, at + 1.0);
  }

  void _end(DragEndDetails details) {
    final at = _indexOf(widget.monday);
    // In weeks a second, toward later ones.
    final velocity = -_direction * (details.primaryVelocity ?? 0) / _width;
    final place = _place.value;
    var to = at;
    if ((place - at).abs() <= 1) {
      // As a page view: past the middle, or flung on toward the next week.
      final aim = velocity == 0 ? place : place + velocity.sign / 2;
      to = aim.round().clamp(at - 1, at + 1);
    }
    _settle(to, velocity);
    if (to != at) widget.onTurned(to - at);
  }

  void _cancel() => _settle(_indexOf(widget.monday), 0);

  /// Lets the strip go on to the week [to], at the finger's speed.
  void _settle(int to, double velocity) {
    _heading = to;
    if (_reduceMotion(context)) {
      _place.value = to.toDouble();
      return;
    }
    _place
        .animateWith(
          SpringSimulation(_spring, _place.value, to.toDouble(), velocity),
        )
        .then((_) {
          // Exactly in place, where the spring leaves it a hair short.
          if (mounted && _heading == to) _place.value = to.toDouble();
        });
  }

  @override
  Widget build(BuildContext context) {
    _weeks.clear();
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _start,
          onHorizontalDragUpdate: _update,
          onHorizontalDragEnd: _end,
          onHorizontalDragCancel: _cancel,
          child: AnimatedBuilder(
            animation: _place,
            builder: (context, _) {
              final place = _place.value;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (
                    var index = place.floor();
                    index <= place.ceil();
                    index++
                  )
                    Transform.translate(
                      key: ValueKey(index),
                      offset: Offset(_direction * (index - place) * _width, 0),
                      child: SizedBox(
                        width: _width,
                        child: _weeks[index] ??= widget.week(_mondayAt(index)),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    super.key,
    required this.day,
    required this.today,
    required this.hasLessons,
    required this.hasEvents,
    required this.onTap,
    this.first = false,
    this.last = false,
  });

  final DateTime day;
  final bool today;
  final bool hasLessons;
  final bool hasEvents;
  final VoidCallback onTap;

  /// Its place in the strip, for the Expressive design's connected group:
  /// the ends are rounded fully on the outside.
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final selected = _sameDay(day, _StripSelection.of(context));
    return TweenAnimationBuilder<double>(
      // The highlight moves from day to day, as in the Calendar.
      tween: Tween(end: selected ? 1 : 0),
      duration: _motion(context, const Duration(milliseconds: 200)),
      curve: Curves.easeOut,
      builder: (context, picked, _) => _chip(context, picked, selected),
    );
  }

  /// The chip, [picked] of the way from plain to selected.
  Widget _chip(BuildContext context, double picked, bool selected) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final plain = hasLessons
        ? colors.onSurface
        : colors.onSurface.withValues(alpha: 0.38);
    final expressive = ExpressiveStyle.of(context);
    final foreground = expressive
        ? Color.lerp(
            hasLessons
                ? colors.onSurfaceVariant
                : colors.onSurfaceVariant.withValues(
                    alpha: StateLayer.disabledContent,
                  ),
            colors.onPrimary,
            picked,
          )!
        : Color.lerp(plain, colors.onPrimary, picked)!;
    final border = today ? colors.primary : colors.outlineVariant;
    // Expressive: outer corners fully round, inner ones 8; the chosen day
    // rounds fully, as in a connected button group.
    const full = Radius.circular(29);
    final inner = Radius.lerp(
      const Radius.circular(Corners.small),
      full,
      picked,
    )!;
    final radius = expressive
        ? BorderRadiusDirectional.horizontal(
            start: first ? full : inner,
            end: last ? full : inner,
          )
        : BorderRadius.circular(14);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: expressive
            ? Color.lerp(colors.surfaceContainer, colors.primary, picked)
            : colors.primary.withValues(alpha: picked),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: picked == 1 || (expressive && !today)
              ? BorderSide.none
              : BorderSide(
                  color: border.withValues(alpha: border.a * (1 - picked)),
                  width: today ? 1.5 : 1,
                ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 58,
            // The strip stays one row high: large text grows to 1.3 times
            // here, as Material's own bars let their labels grow.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _shortWeekday(context, day),
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${day.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: !hasEvents
                          ? Colors.transparent
                          : Color.lerp(
                              colors.primary,
                              colors.onPrimary,
                              picked,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimetableCalendarDialog extends StatefulWidget {
  const _TimetableCalendarDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.lessonDays,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final Set<DateTime> lessonDays;

  @override
  State<_TimetableCalendarDialog> createState() =>
      _TimetableCalendarDialogState();
}

class _TimetableCalendarDialogState extends State<_TimetableCalendarDialog> {
  late DateTime month;

  @override
  void initState() {
    super.initState();
    month = DateTime(widget.initialDate.year, widget.initialDate.month);
  }

  bool _hasLessons(DateTime day) =>
      widget.lessonDays.contains(DateTime(day.year, day.month, day.day));

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return AppDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('chooseDate'),
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const AppIcon(Icons.close_rounded),
                    tooltip: localizations.closeButtonTooltip,
                  ),
                ],
              ),
              // The app's one calendar; days marked as in the strip.
              _MonthCalendar(
                month: month,
                selected: widget.initialDate,
                first: widget.firstDate,
                last: widget.lastDate,
                onMonthChanged: (value) => setState(() => month = value),
                onDaySelected: (day) => Navigator.pop(context, day),
                dayOf: (day) {
                  final hasLessons = _hasLessons(day);
                  return _CalendarDay(
                    key: ValueKey('timetable-day-${day.toIso8601String()}'),
                    enabled:
                        !day.isBefore(widget.firstDate) &&
                        !day.isAfter(widget.lastDate),
                    crossed: !hasLessons,
                    dot: hasLessons ? colors.primary : null,
                    dotKey: ValueKey(
                      'timetable-lessons-${day.toIso8601String()}',
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}
