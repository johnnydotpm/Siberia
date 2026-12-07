part of '../app_shell.dart';

// Today on a computer: the lesson now over the figures and the day's
// lessons beside them, then the lists in pairs with what is new down the
// right, every row of cards ending on one line. The blocks tell what they
// tell on a phone; only where they stand differs.

/// The tones of the desktop layout's own cards.
abstract final class _DesktopTones {
  static const timetable = (Color(0xFF32ADE6), Color(0xFF64D2FF));
}

class _DesktopToday extends StatelessWidget {
  const _DesktopToday(this.controller, {required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final blocks = _TodayBlocks(context, controller, now);
    final layout = controller.todayLayout;
    final data = controller.snapshot;
    final synced = data.lastSync.millisecondsSinceEpoch != 0;
    final loading = controller.syncing && !synced;
    final error = controller.error;
    final calm = error == null || controller.syncing ? null : _calmError(error);

    final lesson = layout.shows(TodayBlock.currentLesson);
    final lucky = data.luckyNumbers.where((number) => number.isFor(now));
    final tiles = !blocks.tiles
        ? const <_TileItem>[]
        : layout.shows(TodayBlock.summary)
        ? _shownTiles(
            controller,
            lucky: layout.shows(TodayBlock.luckyNumber)
                ? lucky.toList()
                : const <LuckyNumber>[],
          )
        : layout.shows(TodayBlock.luckyNumber)
        ? _shownTiles(
            controller,
            lucky: lucky.toList(),
            only: const {TodayTile.lucky},
          )
        : const <_TileItem>[];
    final cards = <Widget>[
      for (final block in layout.visible)
        if (block != TodayBlock.currentLesson &&
            block != TodayBlock.news &&
            !(blocks.tiles &&
                (block == TodayBlock.summary ||
                    block == TodayBlock.luckyNumber)))
          if (blocks.of(block) case final child?)
            KeyedSubtree(
              key: ValueKey('today-block-${block.name}'),
              child: child,
            ),
    ];
    final news = layout.shows(TodayBlock.news) ? blocks.news() : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(
          constraints.maxWidth - look.pagePadding.horizontal,
          look.maxContent,
        );
        // Too narrow for the column on the right: all in one, as it comes.
        final narrow = width < 860;
        Widget pairs(List<Widget> items, int columns) => _StretchColumn(
          gap: look.gap,
          children: [
            for (var start = 0; start < items.length; start += columns)
              _StretchRow(
                gap: look.gap,
                children: [
                  for (final item in items.skip(start).take(columns))
                    _Slot(child: item),
                ],
              ),
          ],
        );

        Widget? top;
        final tileRows = tiles.isEmpty
            ? null
            : loading
            ? const _DesktopTileSkeletons()
            : _DesktopTiles(controller, items: tiles);
        if (lesson) {
          final hero = loading
              ? const _DesktopHeroSkeleton(key: ValueKey('today-loading'))
              : _MinuteClock(
                  builder: (context, now) =>
                      _DesktopHero(controller: controller, now: now),
                );
          final day = loading
              ? const _DesktopCardSkeleton(rows: 6, dense: true)
              : _MinuteClock(
                  builder: (context, now) =>
                      _DesktopDayCard(controller: controller, now: now),
                );
          final left = _StretchColumn(
            stretch: 0,
            gap: look.gap,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 180),
                child: KeyedSubtree(
                  key: const ValueKey('today-block-currentLesson'),
                  child: hero,
                ),
              ),
              ?tileRows,
            ],
          );
          top = narrow
              ? _StretchColumn(gap: look.gap, children: [left, day])
              : _StretchRow(
                  gap: look.gap,
                  children: [
                    _Slot(flex: 2, child: left),
                    _Slot(width: look.railWidth, child: day),
                  ],
                );
        } else {
          top = tileRows;
        }

        final shownCards = loading
            ? [for (var i = 0; i < 4; i++) const _DesktopCardSkeleton(rows: 3)]
            : cards;
        final shownNews = loading && layout.shows(TodayBlock.news)
            ? const _DesktopCardSkeleton(rows: 7)
            : news;
        Widget? lower;
        if (shownNews != null && !narrow && shownCards.isNotEmpty) {
          lower = _StretchRow(
            gap: look.gap,
            children: [
              _Slot(flex: 2, child: pairs(shownCards, 2)),
              _Slot(width: look.railWidth, child: shownNews),
            ],
          );
        } else if (shownCards.isNotEmpty || shownNews != null) {
          lower = pairs([
            ?shownNews,
            ...shownCards,
          ], narrow ? 2 : (shownNews == null ? 3 : 2));
        }

        final children = <Widget>[
          _DesktopHeader(controller: controller, now: now),
          if (calm != null && synced)
            _DesktopOfflineBanner(controller: controller, calm: calm),
          if (error != null && !(calm != null && synced))
            _InfoCard(
              key: const ValueKey('today-error'),
              icon: Icons.error_outline_rounded,
              text: _errorText(context, controller),
              color: Theme.of(context).colorScheme.error,
            ),
          if (error case final error? when Vpn.mayCause(error))
            _VpnHint(
              key: const ValueKey('today-vpn'),
              text: context.tr('vpnOnError'),
              error: error,
            ),
          if (controller.updateAvailable) _UpdateBanner(controller),
          if (data.moduleErrors.isNotEmpty)
            Text(
              context.trArgs('pluginSyncIssues', {
                'modules': data.moduleErrors.keys
                    .map((key) => context.tr(key))
                    .join(', '),
              }),
              style: look.body.copyWith(color: look.text2),
            ),
          ?top,
          ?lower,
        ];
        return ListView(
          key: const ValueKey('desktop-today'),
          padding: look.pagePadding,
          children: [
            Center(
              child: SizedBox(
                width: width,
                child: Semantics(
                  container: true,
                  // Read as busy while the first sync fills the page.
                  liveRegion: loading,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: look.gap,
                    children: children,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The page's title, the date, the last sync with a button to sync again,
/// and writing a message.
class _DesktopHeader extends StatelessWidget {
  const _DesktopHeader({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final synced = controller.snapshot.lastSync.millisecondsSinceEpoch != 0;
    final (:text, :calm) = _lastSyncLine(context, controller, now);
    final status = calm != null ? look.due : look.text2;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Semantics(
            header: true,
            child: Text(_title(context, _Pages.today), style: look.pageTitle),
          ),
          Text(
            _capitalize(DateFormat.MMMMEEEEd(locale).format(now)),
            style: look.body.copyWith(color: look.text2),
          ),
          if (synced || controller.syncing)
            Row(
              key: const ValueKey('today-last-sync'),
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(
                  calm == null ? Icons.sync_rounded : Icons.cloud_off_rounded,
                  size: 16,
                  color: status,
                ),
                const SizedBox(width: 6),
                Text(text, style: look.note.copyWith(color: status)),
              ],
            ),
          _DesktopIconButton(
            key: const ValueKey('sync-button'),
            icon: Icons.sync_rounded,
            tooltip: context.tr('sync'),
            outlined: true,
            size: 32,
            onPressed: controller.syncing ? null : controller.sync,
          ),
          _DesktopCapsule(
            key: const ValueKey('compose'),
            icon: Icons.edit_square,
            label: context.tr('newMessage'),
            onPressed: () => _showComposeMessage(context, controller),
          ),
        ],
      ),
    );
  }
}

/// A filled capsule of the page's main action.
class _DesktopCapsule extends StatelessWidget {
  const _DesktopCapsule({
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 32,
    super.key,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final shape = StadiumBorder();
    return Material(
      color: look.capsule,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              icon == null ? 14 : 10,
              4,
              14,
              4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  AppIcon(icon, size: 18, color: look.primary),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: height < 32 ? 13 : 14,
                    fontWeight: FontWeight.w600,
                    color: look.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// No connection, or the diary not answering: the data shown is older, and
/// a sync can be tried again.
class _DesktopOfflineBanner extends StatelessWidget {
  const _DesktopOfflineBanner({required this.controller, required this.calm});

  final AppController controller;

  /// The key of the calm line: no connection, or no answer.
  final String calm;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final offline = calm == 'syncOffline';
    final when = _lastSyncWhen(
      context,
      controller.snapshot.lastSync,
      DateTime.now(),
    );
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        key: const ValueKey('today-offline'),
        color: look.card,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 12, 10),
          child: Row(
            children: [
              _DesktopBadge(
                icon: offline
                    ? Icons.wifi_off_rounded
                    : Icons.cloud_off_rounded,
                tone: _GlassTones.homework,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: context.tr(
                          offline ? 'desktopOffline' : 'desktopNoAnswer',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const TextSpan(text: ' '),
                      TextSpan(
                        text: context.trArgs('desktopShownFrom', {
                          'time': when,
                        }),
                        style: TextStyle(color: look.text2),
                      ),
                    ],
                  ),
                  style: look.body,
                ),
              ),
              const SizedBox(width: 14),
              _DesktopCapsule(
                key: const ValueKey('today-offline-retry'),
                label: context.tr('startupRetry'),
                height: 30,
                onPressed: controller.sync,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A section's icon on a small square of its colour.
class _DesktopBadge extends StatelessWidget {
  const _DesktopBadge({required this.icon, required this.tone});

  final IconData icon;
  final (Color, Color) tone;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _GlassTones.of(context, tone),
        borderRadius: BorderRadius.circular(look.badgeRadius),
      ),
      child: AppIcon(icon, size: 15, color: Colors.white),
    );
  }
}

/// A card of the desktop layout: its title on top, with its icon, a count
/// or a note, and "All", then [child]. Given more height than it needs, as
/// beside a taller card, it keeps its rows on top.
class _DesktopCard extends StatelessWidget {
  const _DesktopCard({
    required this.title,
    required this.icon,
    required this.tone,
    required this.child,
    this.count,
    this.note,
    this.onAll,
    super.key,
  });

  final String title;
  final IconData icon;
  final (Color, Color) tone;
  final Widget child;
  final int? count;
  final String? note;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final side = [if (count != null) '$count', ?note].join(' · ');
    return Material(
      color: look.card,
      borderRadius: BorderRadius.circular(look.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: look.cardHeader),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
                child: Row(
                  children: [
                    _DesktopBadge(icon: icon, tone: tone),
                    const SizedBox(width: 10),
                    // The note after the title, cut first when both do
                    // not fit.
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(
                            text: title,
                            children: [
                              if (side.isNotEmpty)
                                TextSpan(text: '   $side', style: look.note),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.cardTitle,
                        ),
                      ),
                    ),
                    if (onAll != null)
                      TextButton(
                        onPressed: onAll,
                        style: TextButton.styleFrom(
                          foregroundColor: look.primary,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          // On the theme's style, which brings its font.
                          textStyle: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        child: Text(context.tr('all')),
                      ),
                  ],
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// The lesson now, or the next, on a card of its subject's colour: what and
/// where on the left, the countdown and what comes after on the right, and
/// the day's lessons as a line of segments under them.
class _DesktopHero extends StatelessWidget {
  const _DesktopHero({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final content = _NowContent.of(context, controller, now);
    final holiday = content.holiday;
    if (holiday != null) {
      return _GlassHolidayCard(controller: controller, content: holiday);
    }
    final featured = content.featured;
    final radius = BorderRadius.circular(look.heroRadius);
    if (featured == null) {
      return Material(
        key: const ValueKey('today-now-card'),
        color: look.card,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Row(
            children: [
              AppIcon(Icons.free_breakfast_rounded, color: look.text2),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.tr('todayNoUpcoming'),
                  style: look.cardTitle.copyWith(fontSize: 20, height: 1.3),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final lesson = featured.lesson;
    final palette = _desktopPalette(context, lesson.subject);
    final muted = palette.foreground.withValues(alpha: 0.74);
    final after = content.after;
    final label = [
      content.label.toUpperCase(),
      if (content.when.isNotEmpty) content.when,
    ].join(' · ');
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: palette.accent,
            fontFeatures: _tabular,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: _WholeWords(
                _SubjectScope.of(context, lesson.subject),
                maxLines: 2,
                style: TextStyle(
                  fontSize: 28,
                  height: 34 / 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: palette.foreground,
                ),
              ),
            ),
            if (controller.profileMark(lesson.source) != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, top: 6),
                child: _ProfileMark(lesson.source),
              ),
            if (lesson.substitution)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, top: 5),
                child: AppIcon(
                  Icons.swap_horiz_rounded,
                  color: palette.foreground,
                ),
              ),
          ],
        ),
        if (content.details.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            content.details,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: look.body.copyWith(color: muted),
          ),
        ],
      ],
    );
    final when = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (content.left != null)
          Text(
            content.left!,
            key: const ValueKey('today-now-left'),
            style: TextStyle(
              fontSize: 22,
              height: 28 / 22,
              fontWeight: FontWeight.w800,
              color: palette.foreground,
              fontFeatures: _tabular,
            ),
          ),
        if (content.right != null)
          Text(content.right!, style: look.note.copyWith(color: muted)),
        if (after != null) ...[
          const SizedBox(height: 10),
          Material(
            color: palette.foreground.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: const ValueKey('today-now-next'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => controller.openTimetableDay(after.lesson.start),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 10, 4),
                  child: Row(
                    children: [
                      Text(
                        context.tr('todayNext'),
                        style: look.note.copyWith(color: muted),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _desktopPalette(
                            context,
                            after.lesson.subject,
                          ).accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // One line, cut at its end, so the subject is the last to go.
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: _SubjectScope.of(
                                  context,
                                  after.lesson.subject,
                                ),
                                style: TextStyle(
                                  color: palette.foreground,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text:
                                    ' · ${_NowContent.afterDetails(context, after)}',
                                style: const TextStyle(fontFeatures: _tabular),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.note.copyWith(color: muted),
                        ),
                      ),
                      AppIcon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    return Material(
      key: const ValueKey('today-now-card'),
      color: palette.background,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => controller.openTimetableDay(lesson.start),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.maxWidth >= 560;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (side)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: what),
                        const SizedBox(width: 32),
                        ConstrainedBox(
                          // Wide enough for what comes next, room and all.
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: when,
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [what, when],
                    ),
                  if (content.timeline.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: _DesktopDayStrip(
                        blocks: content.timeline,
                        current: content.current,
                        progress: content.progress,
                        now: now,
                        foreground: palette.foreground,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The colours of [subject], as its lessons have them everywhere.
({Color background, Color foreground, Color accent}) _desktopPalette(
  BuildContext context,
  String subject,
) => SubjectColors.colors(
  _SubjectScope.colorsOf(context).indexOf(subject),
  Theme.of(context).brightness,
);

/// The day's lessons as segments, each under its time and subject: those
/// over quieter, the one on filled as far as it has gone.
class _DesktopDayStrip extends StatelessWidget {
  const _DesktopDayStrip({
    required this.blocks,
    required this.current,
    required this.progress,
    required this.now,
    required this.foreground,
  });

  final List<_LessonBlock> blocks;
  final _LessonBlock? current;
  final double progress;
  final DateTime now;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final faded = foreground.withValues(alpha: 0.6);
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, block) in blocks.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            Expanded(
              flex: block.count,
              child: Builder(
                builder: (context) {
                  final over = block.lesson.end.isBefore(now);
                  final on = block == current;
                  final accent = _desktopPalette(
                    context,
                    block.lesson.subject,
                  ).accent;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SizedBox(
                          height: 6,
                          child: on
                              ? Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ColoredBox(
                                      color: foreground.withValues(alpha: 0.2),
                                    ),
                                    FractionallySizedBox(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      widthFactor: progress.clamp(0.0, 1.0),
                                      child: ColoredBox(color: foreground),
                                    ),
                                  ],
                                )
                              : ColoredBox(
                                  color: over
                                      ? foreground.withValues(alpha: 0.2)
                                      : accent,
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_time(block.lesson.start)} · '
                        '${_SubjectScope.of(context, block.lesson.subject)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: over ? faded : foreground,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The lessons of the day the lesson card is of, the one on marked in its
/// colour; a tap opens the day in the timetable.
class _DesktopDayCard extends StatelessWidget {
  const _DesktopDayCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final content = _NowContent.of(context, controller, now);
    final timeline = content.holiday == null
        ? content.timeline
        : const <_LessonBlock>[];
    final day = timeline.firstOrNull?.lesson.start ?? now;
    final days = calendarDaysBetween(now, day);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final title = days == 0
        ? context.tr('todayLessonsToday')
        : days == 1
        ? context.tr('todayLessonsTomorrow')
        : _capitalize(DateFormat.MMMMEEEEd(locale).format(day));
    return _DesktopCard(
      key: const ValueKey('today-day'),
      title: title,
      icon: Icons.calendar_view_week_rounded,
      tone: _DesktopTones.timetable,
      // "6 · until 13:20", short enough to stand by the title.
      note: timeline.isEmpty
          ? null
          : '${timeline.fold(0, (sum, block) => sum + block.count)} · '
                '${context.trArgs('todayBreakUntil', {'time': _time(timeline.last.lesson.end)})}',
      onAll: () => controller.openTimetableDay(day),
      child: timeline.isEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                context.tr(
                  content.holiday == null
                      ? 'todayNoLessons'
                      : 'todayNoUpcoming',
                ),
                style: look.body.copyWith(color: look.text2),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final block in timeline)
                  _DesktopLessonRow(
                    controller: controller,
                    block: block,
                    on: block == content.current,
                    over: days == 0 && block.lesson.end.isBefore(now),
                  ),
              ],
            ),
    );
  }
}

class _DesktopLessonRow extends StatelessWidget {
  const _DesktopLessonRow({
    required this.controller,
    required this.block,
    required this.on,
    required this.over,
  });

  final AppController controller;
  final _LessonBlock block;
  final bool on;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final lesson = block.lesson;
    final palette = _desktopPalette(context, lesson.subject);
    final text = on
        ? palette.foreground
        : over
        ? look.text3
        : look.text;
    final quiet = on ? palette.accent : look.text3;
    final radius = BorderRadius.circular(look.navRadius);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: on ? palette.background : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: ValueKey('today-day-${lesson.id}'),
          borderRadius: radius,
          onTap: () => controller.openTimetableDay(lesson.start),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: look.dayRow),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  // Wider with a larger text rather than broken in two.
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44),
                    child: Text(
                      _time(lesson.start),
                      maxLines: 1,
                      softWrap: false,
                      style: look.note.copyWith(
                        color: quiet,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: palette.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _SubjectScope.of(context, lesson.subject),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: look.body.copyWith(
                        color: text,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        decoration: lesson.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  // With a large text the subject keeps the room's place.
                  if (lesson.room.isNotEmpty &&
                      MediaQuery.textScalerOf(context).scale(10) <= 13) ...[
                    const SizedBox(width: 8),
                    Text(
                      _room(context, lesson.room),
                      maxLines: 1,
                      softWrap: false,
                      style: look.note.copyWith(color: quiet),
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

/// The figures in a row of four, each of the width of its size: a wide one
/// takes two places. Tiles two rows tall on a phone are one row tall here.
class _DesktopTiles extends StatelessWidget {
  const _DesktopTiles(this.controller, {required this.items});

  final AppController controller;
  final List<_TileItem> items;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final facts = _TileFacts(controller, DateTime.now());
    final rows = <List<_TileItem>>[[]];
    var used = 0;
    for (final item in items) {
      final size = item.size.columns == 2 ? TileSize.wide : TileSize.small;
      if (used + size.columns > 4) {
        rows.add([]);
        used = 0;
      }
      rows.last.add((tile: item.tile, number: item.number, size: size));
      used += size.columns;
    }
    return _StretchColumn(
      key: const ValueKey('today-widgets'),
      gap: look.gap,
      children: [
        for (final row in rows)
          _StretchRow(
            gap: look.gap,
            children: [
              for (final item in row)
                _Slot(
                  flex: item.size.columns,
                  child: _todayTile(context, facts, item),
                ),
              // A row not full keeps its tiles as wide as the others.
              if (row.fold(0, (sum, item) => sum + item.size.columns) < 4)
                _Slot(
                  flex: 4 - row.fold(0, (sum, item) => sum + item.size.columns),
                  child: const SizedBox.shrink(),
                ),
            ],
          ),
      ],
    );
  }
}

/// A grey bar standing for text while the first sync loads.
class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({this.width, this.height = 12, this.widthFactor});

  final double? width;
  final double height;
  final double? widthFactor;

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _DesktopLook.of(context).skeleton,
        borderRadius: BorderRadius.circular(math.min(8, height / 2)),
      ),
    );
    return widthFactor == null
        ? bar
        : FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: widthFactor,
            child: bar,
          );
  }
}

class _DesktopHeroSkeleton extends StatelessWidget {
  const _DesktopHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: look.card,
        borderRadius: BorderRadius.circular(look.heroRadius),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              _SkeletonBar(width: 180),
              _SkeletonBar(width: 220, height: 28),
              _SkeletonBar(width: 160),
            ],
          ),
          SizedBox(height: 16),
          _SkeletonBar(height: 6),
        ],
      ),
    );
  }
}

class _DesktopTileSkeletons extends StatelessWidget {
  const _DesktopTileSkeletons();

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    return _StretchRow(
      gap: look.gap,
      children: [
        for (var i = 0; i < 4; i++)
          _Slot(
            child: Container(
              height: _tileRowHeight,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: look.card,
                borderRadius: BorderRadius.circular(look.cardRadius),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  _SkeletonBar(widthFactor: 0.6),
                  _SkeletonBar(widthFactor: 0.4, height: 24),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A card while the first sync loads: its header and [rows] grey rows.
class _DesktopCardSkeleton extends StatelessWidget {
  const _DesktopCardSkeleton({required this.rows, this.dense = false});

  final int rows;

  /// Rows of the day's lessons, lower and plainer than a list's.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    return Container(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      decoration: BoxDecoration(
        color: look.card,
        borderRadius: BorderRadius.circular(look.cardRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: look.cardHeader,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _SkeletonBar(width: 22, height: 22),
                  SizedBox(width: 10),
                  _SkeletonBar(width: 120),
                ],
              ),
            ),
          ),
          for (var i = 0; i < rows; i++)
            dense
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    child: _SkeletonBar(height: 24),
                  )
                : SizedBox(
                    height: look.cardRow,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _SkeletonBar(width: 28, height: 28),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 6,
                              children: [
                                _SkeletonBar(widthFactor: 0.7),
                                _SkeletonBar(widthFactor: 0.4, height: 10),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
        ],
      ),
    );
  }
}

/// The latest grades on a computer: a row each, with its subject and what
/// it was for.
class _DesktopRecentGrades extends StatelessWidget {
  const _DesktopRecentGrades(
    this.grades, {
    required this.settings,
    required this.now,
  });

  final List<Grade> grades;
  final GradeAverageSettings settings;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final meta = _rowStyles(context).meta;
    return _TodayGroup(
      children: [
        for (final grade in grades)
          _TodayRow(
            key: ValueKey('recent-grade-${grade.id}'),
            leading: _GradeChip(grade, settings: settings, showNew: false),
            title: _SubjectScope.of(context, grade.subject),
            under: grade.category.isEmpty
                ? null
                : Text(
                    grade.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
            trailing: _gradeWhen(context, grade.date, now),
            onTap: () => _showGradeDetails(context, grade),
          ),
      ],
    );
  }
}

/// Unread messages on a computer: a row each, the sender and subject over
/// the start of the text.
class _DesktopMessages extends StatelessWidget {
  const _DesktopMessages(this.controller, this.items, {required this.now});

  final AppController controller;
  final List<SchoolMessage> items;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final meta = _rowStyles(context).meta;
    return _TodayGroup(
      children: [
        for (final item in items)
          _TodayRow(
            key: ValueKey('today-message-${item.id}'),
            leading: _SenderAvatar(item.sender, radius: 16),
            title: [
              if (item.sender.isNotEmpty) item.sender,
              item.subject,
            ].join(' · '),
            under: item.preview.trim().isEmpty
                ? null
                : Text(
                    item.preview.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: meta,
                  ),
            trailing: _messageTime(context, item.receivedAt, now),
            onTap: () => _showMessageDetail(
              context,
              controller,
              item,
              folder: context.tr('today'),
            ),
          ),
      ],
    );
  }
}
