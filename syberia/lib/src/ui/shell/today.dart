part of '../app_shell.dart';

/// The shell's pages by name: the place of each in the shell, for the
/// links that open one.
abstract final class _Pages {
  static const today = 0;
  static const timetable = 1;
  static const grades = 2;
  static const events = 3;
  static const homework = 4;
  static const messages = 5;
  static const attendance = 6;
  static const announcements = 7;
  static const notices = 8;
}

class _Today extends StatefulWidget {
  const _Today(this.controller);
  final AppController controller;

  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> {
  Timer? _clock;
  bool _lookingAhead = false;
  bool _waitingForSync = false;
  DateTime? _lastLookAheadDay;
  DateTime _day = _dateOf(DateTime.now());

  static DateTime _dateOf(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    // The page itself only changes with the date; the lesson card keeps its
    // own minute clock, so the rest of the page is not redrawn meanwhile.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final day = _dateOf(DateTime.now());
      if (day != _day) setState(() => _day = day);
      _loadNextWeekIfNeeded();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadNextWeekIfNeeded();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _clock?.cancel();
    super.dispose();
  }

  /// Looks ahead once the sync that held it back is over.
  void _onControllerChanged() {
    if (_waitingForSync && !widget.controller.syncing && mounted) {
      _waitingForSync = false;
      _loadNextWeekIfNeeded();
    }
  }

  Future<void> _loadNextWeekIfNeeded() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lessons = widget.controller.snapshot.lessons;
    // A sync under way would replace the week fetched here with older data.
    if (widget.controller.syncing) {
      _waitingForSync = true;
      return;
    }
    if (_lookingAhead ||
        !widget.controller.autoSyncOnOpen ||
        lessons.any((lesson) => !lesson.cancelled && lesson.end.isAfter(now)) ||
        _lastLookAheadDay == today) {
      return;
    }
    _lookingAhead = true;
    _lastLookAheadDay = today;
    // Calendar days, not 24-hour steps: across a clock change a Duration
    // would land on the Sunday before and fetch the week that just ended.
    var monday = DateTime(
      today.year,
      today.month,
      today.day + 8 - today.weekday,
    );
    try {
      for (var attempt = 0; attempt < 4; attempt++) {
        await widget.controller.fetchTimetableWeek(monday);
        if (!mounted ||
            widget.controller.snapshot.lessons.any(
              (lesson) => !lesson.cancelled && lesson.end.isAfter(now),
            )) {
          break;
        }
        monday = DateTime(monday.year, monday.month, monday.day + 7);
      }
    } on Object {
      // The existing timetable stays visible while a later week is unavailable.
    } finally {
      _lookingAhead = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_DesktopScope.of(context)) {
      return _DesktopToday(widget.controller, now: DateTime.now());
    }
    if (_TodayEditScope.editingOf(context)) {
      return _TodayEditor(widget.controller);
    }
    final page = _page(context);
    final editing = _TodayEditScope.read(context);
    if (editing == null) return page;
    // Held anywhere, Today is arranged, as the Home Screen is. A screen
    // reader has it as an action of the page, named as in settings, not as
    // a hold without a name.
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(
          label: context.tr('todayCustomizeSettings'),
        ): () =>
            editing.value = true,
      },
      child: GestureDetector(
        excludeFromSemantics: true,
        onLongPress: () {
          HapticFeedback.mediumImpact();
          editing.value = true;
        },
        child: page,
      ),
    );
  }

  Widget _page(BuildContext context) {
    final controller = widget.controller;
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final blocks = <Widget>[
      for (final block in controller.todayLayout.visible)
        if (_todayBlock(context, block, now) case final child?)
          KeyedSubtree(
            key: ValueKey('today-block-${block.name}'),
            child: child,
          ),
    ];
    return _Refresh(
      controller: controller,
      child: _PageList(
        padding: const EdgeInsets.all(_Space.page),
        children: [
          if (controller.snapshot.moduleErrors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                context.trArgs('pluginSyncIssues', {
                  'modules': controller.snapshot.moduleErrors.keys
                      .map(
                        (key) =>
                            context.tr(key == 'timetable' ? 'timetable' : key),
                      )
                      .join(', '),
                }),
              ),
            ),
          if (controller.updateAvailable) ...[
            _UpdateBanner(controller),
            const SizedBox(height: _Space.card),
          ],
          Text(
            _capitalize(DateFormat.MMMMEEEEd(locale).format(now)),
            // Expressive: under the large title, as the mockup has it.
            style: ExpressiveStyle.of(context)
                ? Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )
                : Theme.of(context).textTheme.titleMedium,
          ),
          if (controller.snapshot.lastSync.millisecondsSinceEpoch != 0)
            _LastSync(controller, now: now),
          const SizedBox(height: _Space.card),
          // What a sync brings comes and goes smoothly.
          _AnimatedColumn(
            children: [
              // No connection is said calmly in the line above instead.
              if (controller.error != null &&
                  !(_calmError(controller.error!) != null &&
                      controller.snapshot.lastSync.millisecondsSinceEpoch != 0))
                Padding(
                  key: const ValueKey('today-error'),
                  padding: const EdgeInsets.only(bottom: _Space.card),
                  child: _InfoCard(
                    icon: Icons.error_outline_rounded,
                    text: _errorText(context, controller),
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              // A VPN may be why Librus did not answer: said only with one on.
              if (controller.error case final error? when Vpn.mayCause(error))
                _VpnHint(
                  key: const ValueKey('today-vpn'),
                  text: context.tr('vpnOnError'),
                  error: error,
                  padding: const EdgeInsets.only(bottom: _Space.card),
                ),
            ],
          ),
          _AnimatedColumn(spacing: _Space.section, children: blocks),
        ],
      ),
    );
  }

  /// One block of the Today screen, or null when it has nothing to show.
  Widget? _todayBlock(BuildContext context, TodayBlock block, DateTime now) =>
      _TodayBlocks(context, widget.controller, now).of(block);
}

/// "Updated at 17:05" under the date, or "No internet · data from 17:05";
/// a tap syncs again.
class _LastSync extends StatelessWidget {
  const _LastSync(this.controller, {required this.now});
  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glass = _TodayLook.of(context) == _TodayLook.glass;
    final color = theme.colorScheme.onSurfaceVariant;
    final (:text, :calm) = _lastSyncLine(context, controller, now);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: InkWell(
        key: const ValueKey('today-last-sync'),
        borderRadius: BorderRadius.circular(8),
        onTap: controller.syncing ? null : controller.sync,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: glass ? 4 : 0),
          // Material asks a touch target of 48 points.
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: glass ? 0 : 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(
                  calm == null ? Icons.sync_rounded : Icons.cloud_off_rounded,
                  size: 14,
                  color: color,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(color: color),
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

/// When data was last synced, as said under the date: "Updated at 17:05",
/// or the calm line of a sync that failed for want of a connection, whose
/// key is [calm].
({String text, String? calm}) _lastSyncLine(
  BuildContext context,
  AppController controller,
  DateTime now,
) {
  final last = controller.snapshot.lastSync;
  final error = controller.error;
  final calm = controller.syncing || error == null ? null : _calmError(error);
  final when = _lastSyncWhen(context, last, now);
  return (
    text: controller.syncing
        ? context.tr('todayUpdating')
        : calm != null
        ? context.trArgs(calm, {'time': when})
        : _sameDay(last, now)
        ? context.trArgs('todayUpdatedAt', {'time': when})
        : context.trArgs('todayUpdatedOn', {'date': when}),
    calm: calm,
  );
}

/// The time of [last] sync, with its date when it was not today.
String _lastSyncWhen(BuildContext context, DateTime last, DateTime now) =>
    _sameDay(last, now)
    ? _time(last)
    : '${_shortDate(context, last)}, ${_time(last)}';

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner(this.controller);
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stage = controller.updateStage;
    final downloading = stage == UpdateStage.downloading;
    final progress = controller.updateProgress;
    final self = controller.canSelfUpdate;
    final text = switch (stage) {
      UpdateStage.downloading when progress != null => context.trArgs(
        'updateDownloadingPercent',
        {'percent': '${(progress * 100).floor()}'},
      ),
      UpdateStage.downloading => context.tr('updateDownloading'),
      UpdateStage.failed => context.tr('updateDownloadFailed'),
      UpdateStage.idle => context.trArgs(
        self ? 'updateAvailableInstall' : 'updateAvailableText',
        {
          'current': AppBuildInfo.version,
          'latest': controller.latestVersion ?? '',
        },
      ),
    };
    return Card(
      key: const ValueKey('update-banner'),
      color: scheme.tertiaryContainer,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('update-banner-link'),
        onTap: downloading
            ? null
            : self
            ? controller.installUpdate
            : () => _openLink(context, '$_repositoryUrl/releases/latest'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: AppIcon(
                  Icons.system_update_alt_rounded,
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('updateAvailableTitle'),
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(text),
                    if (downloading)
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 4),
                        child: LinearProgressIndicator(
                          key: const ValueKey('update-progress'),
                          value: progress,
                          color: scheme.onTertiaryContainer,
                          backgroundColor: scheme.onTertiaryContainer
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
              // While it downloads, the cross stops it; else it hides the
              // banner until the next version.
              IconButton(
                key: const ValueKey('update-banner-close'),
                onPressed: downloading
                    ? controller.cancelUpdate
                    : controller.dismissUpdate,
                icon: const AppIcon(Icons.close_rounded),
                tooltip: downloading
                    ? MaterialLocalizations.of(context).cancelButtonLabel
                    : MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
