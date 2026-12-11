part of '../app_shell.dart';

String _decimal(BuildContext context, double value) => NumberFormat(
  '0.##',
  Localizations.localeOf(context).toLanguageTag(),
).format(value);

/// The room a bar of system buttons takes at the bottom of the screen. It
/// lies over the app and takes the touches there, so a sheet that reaches
/// the bottom keeps its last control above it. An iPhone's home indicator
/// and Android's gesture handle are in the way of nothing and count as no
/// room at all. While the keyboard is up, the bar is under it.
double _systemButtonsRoom(BuildContext context) {
  final inset = MediaQuery.paddingOf(context).bottom;
  return inset > 34 ? inset : 0;
}

/// Short subject names and subject colours, for the pages of the shell.
class _SubjectScope extends InheritedWidget {
  const _SubjectScope({
    this.studentTools = true,
    required this.names,
    required this.colors,
    required super.child,
  });

  final bool studentTools;
  static bool allowsStudentTools(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_SubjectScope>()
          ?.studentTools ??
      true;
  final Map<String, String> names;
  final SubjectColors colors;

  /// The short name for [subject], or the subject itself.
  static String of(BuildContext context, String subject) {
    final scope = context.dependOnInheritedWidgetOfExactType<_SubjectScope>();
    return displaySubject(subject, scope?.names ?? const {});
  }

  static SubjectColors colorsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SubjectScope>()?.colors ??
      SubjectColors.empty;

  @override
  bool updateShouldNotify(_SubjectScope oldWidget) =>
      names != oldWidget.names ||
      colors != oldWidget.colors ||
      studentTools != oldWidget.studentTools;
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  // A step below the cards' own titles, so the content leads.
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          // Expressive: Title Large, as the mockup's section titles.
          style: ExpressiveStyle.of(context)
              ? Theme.of(context).textTheme.titleLarge
              : Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
    ],
  );
}

/// Nothing to show, said the way the system does: the page's own symbol
/// and what is missing, rather than a generic "no data".
class _Empty extends StatelessWidget {
  const _Empty(
    this.text, {
    this.icon = Icons.inbox_rounded,
    this.color,
    super.key,
  });
  final String text;
  final IconData icon;

  /// The symbol's colour, when it says something good, like all done.
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expressive = ExpressiveStyle.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (expressive)
              // The page's symbol on one of Material's shapes.
              ShapeBadge(
                shape: ExpressiveShapes.cookie9,
                size: 88,
                color: theme.colorScheme.surfaceContainerHigh,
                child: AppIcon(
                  icon,
                  size: 40,
                  color: color ?? theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              AppIcon(
                icon,
                size: 44,
                color: color ?? theme.colorScheme.outline,
              ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Digits of one width, so times and counts that change do not shift the
/// text around them.
const _tabular = [FontFeature.tabularFigures()];

/// The quiet chevron at the end of a row that opens something.
class _Chevron extends StatelessWidget {
  const _Chevron();
  @override
  Widget build(BuildContext context) => AppIcon(
    Icons.chevron_right_rounded,
    size: 20,
    color: Theme.of(context).colorScheme.outline,
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.text,
    required this.color,
    this.trailing,
    super.key,
  });
  final IconData icon;
  final String text;
  final Color color;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: AppIcon(icon, color: color),
      title: Text(text, style: TextStyle(color: color)),
      trailing: trailing,
    ),
  );
}

/// Says that a VPN is on and Librus sometimes blocks VPNs, in [text], only
/// while one is. It asks when it appears and again whenever [error]
/// changes; nothing keeps asking in between.
class _VpnHint extends StatefulWidget {
  const _VpnHint({
    required this.text,
    this.error,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String text;
  final Object? error;

  /// Around the card, while it shows.
  final EdgeInsetsGeometry padding;

  @override
  State<_VpnHint> createState() => _VpnHintState();
}

class _VpnHintState extends State<_VpnHint> {
  bool _on = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  @override
  void didUpdateWidget(_VpnHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.error, widget.error)) unawaited(_ask());
  }

  Future<void> _ask() async {
    final asked = ++_asked;
    final on = await Vpn.isActive() == true;
    if (!mounted || asked != _asked || on == _on) return;
    setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: AlignmentDirectional.topStart,
      child: !_on
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: widget.padding,
              child: Card(
                key: const ValueKey('vpn-hint'),
                color: colors.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIcon(
                        Icons.vpn_lock_rounded,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.text,
                          style: TextStyle(color: colors.onSecondaryContainer),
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

/// The app's controller, for widgets deep in a page that act on it. Pages
/// rebuild when it changes, so this never needs to tell them.
class _ControllerScope extends InheritedWidget {
  const _ControllerScope({required this.controller, required super.child});
  final AppController controller;

  static AppController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ControllerScope>()
      ?.controller;

  @override
  bool updateShouldNotify(_ControllerScope oldWidget) =>
      controller != oldWidget.controller;
}

/// The one spacing scale of the pages, so that they line up with each
/// other.
abstract final class _Space {
  /// From the edge of the screen to a page's content.
  static const double page = 16;

  /// Between the cards of one list.
  static const double item = 8;

  /// Between cards that stand on their own.
  static const double card = 16;

  /// Above a section's heading.
  static const double section = 24;

  /// From a heading to what it heads.
  static const double heading = 8;

  /// From a card's edge to its content.
  static const double inset = 16;

  /// From a sheet's edge to its content.
  static const double sheet = 20;
}

/// [items] with the gap of a list between them.
List<Widget> _spaced(Iterable<Widget> items, [double gap = _Space.item]) => [
  for (final (index, item) in items.indexed) ...[
    if (index > 0) SizedBox(height: gap),
    item,
  ],
];

/// "{count} days" in the right form: Polish, Russian and Ukrainian have
/// three of them, English and German two. [key] names the three texts:
/// `${key}One`, `${key}Few` and `${key}Many`.
String _plural(BuildContext context, int count, String key) =>
    AppLocalizations.of(context).plural(count, key);

/// The label over a group of a list: a day, a month, a part of the
/// settings. [accent] draws it in the theme's colour, as the settings do.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {this.accent = false, this.top = 0, super.key});
  final String text;
  final bool accent;
  final double top;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(12, top, 12, _Space.heading),
      child: Text(
        text,
        // Expressive: a list's subheader, Title Small.
        style: ExpressiveStyle.of(context)
            ? theme.textTheme.titleSmall?.copyWith(color: color)
            : theme.textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
      ),
    );
  }
}

/// A button across the whole width: one height for all of them.
final _wideButton = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(48),
);

/// A sheet's title. Expressive: Headline Small, Emphasized.
TextStyle? _sheetTitleStyle(BuildContext context) => ExpressiveStyle.of(context)
    ? ExpressiveType.of(context).headlineSmall
    : Theme.of(context).textTheme.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w800);

/// A row's title in a list of cards. Expressive: Title Small, Emphasized.
TextStyle? _rowTitleStyle(BuildContext context) => ExpressiveStyle.of(context)
    ? ExpressiveType.of(context).titleSmall
    : Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w700);

/// The quiet line under or beside a row's title: a date, a teacher.
TextStyle? _metaStyle(BuildContext context) =>
    Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: ExpressiveStyle.of(context) ? null : FontWeight.w600,
    );

/// A row with a switch. In the Expressive design the switch is Material's on
/// every platform and a flip is felt; elsewhere it is the platform's own
/// where [adaptive], as before.
class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.value,
    required this.onChanged,
    this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
    this.adaptive = true,
    Key? key,
  }) : tileKey = key;

  /// Given to the switch row itself, so it is found by it in every design.
  final Key? tileKey;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? title;
  final Widget? subtitle;
  final Widget? secondary;
  final EdgeInsetsGeometry? contentPadding;
  final bool adaptive;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    if (GlassStyle.of(context)) {
      // iOS's switch at the end of the row, UIKit's on iOS 26; a tap on the
      // row flips it too, as in Settings.
      return ListTile(
        key: tileKey,
        title: title,
        subtitle: subtitle,
        leading: secondary,
        contentPadding: contentPadding,
        enabled: change != null,
        onTap: change == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                change(!value);
              },
        trailing: GlassSwitch(value: value, onChanged: change),
      );
    }
    if (ExpressiveStyle.of(context)) {
      return SwitchListTile(
        key: tileKey,
        value: value,
        onChanged: change == null
            ? null
            : (value) {
                HapticFeedback.selectionClick();
                change(value);
              },
        title: title,
        subtitle: subtitle,
        secondary: secondary,
        contentPadding: contentPadding,
      );
    }
    return adaptive
        ? SwitchListTile.adaptive(
            key: tileKey,
            value: value,
            onChanged: change,
            title: title,
            subtitle: subtitle,
            secondary: secondary,
            contentPadding: contentPadding,
          )
        : SwitchListTile(
            key: tileKey,
            value: value,
            onChanged: change,
            title: title,
            subtitle: subtitle,
            secondary: secondary,
            contentPadding: contentPadding,
          );
  }
}

/// A [SegmentedButton] for one value, or none with [emptySelectionAllowed];
/// Material 3 Expressive's connected button group in that design.
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.emptySelectionAllowed = false,
    this.showSelectedIcon = true,
    this.style,
    super.key,
  });

  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool emptySelectionAllowed;
  final bool showSelectedIcon;
  final ButtonStyle? style;

  /// The words of a segment's label, or nothing where it has none.
  static String _plain(Widget? label) => switch (label) {
    Text(:final String data) => data,
    Text(:final InlineSpan textSpan) => textSpan.toPlainText(),
    // A word made to fit, as Attendance's periods, is still a word.
    FittedBox(:final child) => _plain(child),
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    // In the glass design, iOS's segmented control: UIKit's on iOS 26, drawn
    // alike elsewhere. It shows words only, as UIKit's does.
    if (GlassStyle.of(context)) {
      final labels = [for (final segment in segments) _plain(segment.label)];
      if (labels.every((label) => label.isNotEmpty)) {
        final change = onSelectionChanged;
        return GlassSegmentedControl<T>(
          segments: [
            for (var i = 0; i < segments.length; i++)
              GlassSegment(segments[i].value, labels[i]),
          ],
          selected: selected.isEmpty ? null : selected.first,
          emptyAllowed: emptySelectionAllowed,
          onChanged: change == null
              ? null
              : (value) => change(value == null ? <T>{} : {value}),
        );
      }
    }
    return _material(context);
  }

  Widget _material(BuildContext context) => ExpressiveStyle.of(context)
      ? SegmentedGroup<T>(
          segments: segments,
          selected: selected,
          onSelectionChanged: onSelectionChanged,
          emptySelectionAllowed: emptySelectionAllowed,
        )
      : SegmentedButton<T>(
          segments: segments,
          selected: selected,
          onSelectionChanged: onSelectionChanged,
          emptySelectionAllowed: emptySelectionAllowed,
          showSelectedIcon: showSelectedIcon,
          style: style,
        );
}

/// The square in front of a row that stands for a kind of thing; people
/// get a round avatar instead.
class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.background,
    required this.foreground,
    this.icon,
    this.label,
    super.key,
  });
  final Color background;
  final Color foreground;
  final IconData? icon;
  final String? label;

  static const double size = 40;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: icon != null
        ? AppIcon(icon, size: 22, color: foreground)
        : Text(
            label ?? '',
            maxLines: 1,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: foreground, fontWeight: FontWeight.w800),
          ),
  );
}

/// Asks before something that cannot be undone. True once confirmed.
Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  Key? actionKey,
}) async {
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AppDialog(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(
                      MaterialLocalizations.of(dialogContext).cancelButtonLabel,
                    ),
                  ),
                  FilledButton(
                    key: actionKey,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(action),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}

class _Refresh extends StatelessWidget {
  const _Refresh({
    required this.controller,
    required this.child,
    this.onRefresh,
    this.nested = false,
  });
  final AppController controller;
  final Widget child;

  /// What a pull does, when not a sync of everything.
  final Future<void> Function()? onRefresh;

  /// Whether the list pulled is deeper down, as a day inside the timetable's
  /// pages: Material's indicator still comes at the top of the page, under
  /// the bar.
  final bool nested;

  @override
  Widget build(BuildContext context) {
    Future<void> refresh() {
      // A tap felt the moment the pull takes, as in the system apps.
      HapticFeedback.mediumImpact();
      return (onRefresh ?? controller.sync)();
    }

    // As on iOS, the pull opens a gap above the content with the spinner in
    // it, held open until the refresh is done; the page's scroll views make
    // it with [_refreshSliver]. That is wherever the app looks like iOS: in
    // the glass design everywhere, in any design on an iPhone.
    if (_pullsLikeIos(context)) {
      return _RefreshScope(onRefresh: refresh, child: child);
    }
    return RefreshIndicator(
      onRefresh: refresh,
      notificationPredicate: nested
          ? (notification) => notification.metrics.axis == Axis.vertical
          : defaultScrollNotificationPredicate,
      // Under a glass top bar the indicator would otherwise appear behind it.
      edgeOffset: _chromeInsets(context).top,
      child: child,
    );
  }
}

/// Whether a pull to refresh works as on iOS here.
bool _pullsLikeIos(BuildContext context) =>
    switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };

/// What a pull on the page refreshes, for its scroll views.
class _RefreshScope extends InheritedWidget {
  const _RefreshScope({required this.onRefresh, required super.child});

  final Future<void> Function() onRefresh;

  static _RefreshScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RefreshScope>();

  @override
  bool updateShouldNotify(_RefreshScope oldWidget) =>
      oldWidget.onRefresh != onRefresh;
}

/// The first sliver of a scroll view that refreshes when pulled, as on iOS:
/// the gap the pull opens shows the spinner and stays open until the refresh
/// is done. Null where the page does not refresh that way.
///
/// [hidden] is how much of the view's top lies under the bars. The spinner
/// moves down by as much, into the part of the gap that can be seen.
Widget? _refreshSliver(BuildContext context, {double hidden = 0}) {
  final scope = _RefreshScope.maybeOf(context);
  if (scope == null) return null;
  return CupertinoSliverRefreshControl(
    onRefresh: scope.onRefresh,
    builder: (context, mode, pulled, trigger, extent) => Transform.translate(
      offset: Offset(0, hidden),
      child: CupertinoSliverRefreshControl.buildRefreshIndicator(
        context,
        mode,
        pulled,
        trigger,
        extent,
      ),
    ),
  );
}

/// The space the floating glass bars take from a page. Outside the glass
/// chrome the bars are not floating, and there is nothing to make room for.
EdgeInsets _chromeInsets(BuildContext context) =>
    GlassPageScope.maybeOf(context) == null
    ? EdgeInsets.zero
    : MediaQuery.paddingOf(context);

String? _moduleIssue(BuildContext context) {
  final controller = _ControllerScope.maybeOf(context);
  if (controller == null || controller.together) return null;
  const keys = {
    1: 'timetable',
    2: 'grades',
    3: 'events',
    4: 'homework',
    5: 'messages',
    6: 'attendance',
    7: 'announcements',
    8: 'notices',
  };
  final key = keys[controller.tabIndex];
  if (key == null || !controller.snapshot.moduleErrors.containsKey(key)) {
    return null;
  }
  return context.trArgs('pluginSyncIssues', {'modules': context.tr(key)});
}

/// A page's own list. Inside the glass chrome it starts below the top bar,
/// ends above the tab bar and opens with the page's large title.
class _PageList extends StatelessWidget {
  const _PageList({required this.padding, required this.children, this.title});
  final EdgeInsets padding;
  final List<Widget> children;

  /// In place of the glass large title, a page's own, as the Messages'
  /// folder with its menu.
  final Widget? title;

  @override
  Widget build(BuildContext context) {
    final issue = _moduleIssue(context);
    final contents = <Widget>[
      if (issue != null)
        Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(issue)),
      ...children,
    ];
    final scope = GlassPageScope.maybeOf(context);
    if (scope == null) {
      final expressiveTitle = ExpressivePageScope.maybeOf(context)?.largeTitle;
      return CustomScrollView(
        // A search field's keyboard goes once the list is moved.
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          ?_refreshSliver(context),
          SliverPadding(
            padding: padding,
            sliver: SliverList.list(
              children: [
                if (expressiveTitle != null)
                  ExpressiveLargeTitle(expressiveTitle),
                ...contents,
              ],
            ),
          ),
        ],
      );
    }
    final insets = MediaQuery.paddingOf(context);
    final title = scope.largeTitle;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        ?_refreshSliver(context, hidden: insets.top),
        SliverPadding(
          padding: padding.copyWith(
            // The title brings its own spacing below the bar.
            top: (title == null ? padding.top : 0) + insets.top,
            bottom: padding.bottom + insets.bottom,
          ),
          sliver: SliverList.list(
            children: [
              if (title != null)
                Padding(
                  // Titles keep the system margin whatever the page's own
                  // padding.
                  padding: EdgeInsets.symmetric(
                    horizontal: math.max(
                      0.0,
                      GlassLargeTitle.margin - padding.left,
                    ),
                  ),
                  child: this.title ?? GlassLargeTitle(title),
                ),
              ...contents,
            ],
          ),
        ),
      ],
    );
  }
}

/// A page with nothing to list. Inside the glass chrome the large title stays
/// in place above the placeholder. Pulled, it refreshes as the pages with
/// something on them do.
class _PageEmpty extends StatelessWidget {
  const _PageEmpty(this.text, {this.icon = Icons.inbox_rounded});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final page = _layout(context);
    final controller = _ControllerScope.maybeOf(context);
    if (controller == null) return page;
    final hidden = GlassPageScope.maybeOf(context) == null
        ? 0.0
        : MediaQuery.paddingOf(context).top;
    return _Refresh(
      controller: controller,
      // Below the scope the refresh gives.
      child: Builder(
        builder: (context) => LayoutBuilder(
          builder: (context, constraints) => CustomScrollView(
            slivers: [
              ?_refreshSliver(context, hidden: hidden),
              // The page as it was, a screen high, so it moves only to be
              // pulled.
              SliverToBoxAdapter(
                child: SizedBox(height: constraints.maxHeight, child: page),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context) {
    final message = _moduleIssue(context) ?? text;
    final scope = GlassPageScope.maybeOf(context);
    if (scope == null) {
      final title = ExpressivePageScope.maybeOf(context)?.largeTitle;
      if (title == null) return _Empty(message, icon: icon);
      return Padding(
        padding: const EdgeInsets.all(_Space.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExpressiveLargeTitle(title),
            Expanded(child: _Empty(message, icon: icon)),
          ],
        ),
      );
    }
    final insets = MediaQuery.paddingOf(context);
    final title = scope.largeTitle;
    return Padding(
      padding: EdgeInsets.only(top: insets.top, bottom: insets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: GlassLargeTitle.margin,
              ),
              child: GlassLargeTitle(title),
            ),
          Expanded(child: _Empty(message, icon: icon)),
        ],
      ),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _date(DateTime value) => DateFormat('dd.MM.yyyy').format(value);

/// A date in a list: the day and month, and the year only when it is not
/// this one.
String _shortDate(BuildContext context, DateTime value) => DateFormat(
  value.year == clock.now().year ? 'dd.MM' : 'dd.MM.yyyy',
  Localizations.localeOf(context).toLanguageTag(),
).format(value);

String _percent(BuildContext context, double value) =>
    NumberFormat.decimalPercentPattern(
      locale: Localizations.localeOf(context).toLanguageTag(),
      decimalDigits: 1,
    ).format(value / 100);

String _shortWeekday(BuildContext context, DateTime value) => _capitalize(
  DateFormat.E(Localizations.localeOf(context).toLanguageTag())
      .format(value)
      .replaceAll('.', ''),
);

/// The heading of a month in a list: "Wrzesień", and "Wrzesień 2025" for
/// another year than [now]'s.
String _monthHeading(BuildContext context, DateTime month, DateTime now) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return _capitalize(
    (month.year == now.year
            ? DateFormat.LLLL(locale)
            : DateFormat.yMMMM(locale))
        .format(month),
  );
}

String _capitalize(String value) => value.isEmpty
    ? value
    : '${value.characters.first.toUpperCase()}${value.substring(value.characters.first.length)}';

/// What a swipe along a row does, shown under it as it slides.
class _SwipeAction extends StatelessWidget {
  const _SwipeAction({required this.icon, required this.label, this.color});
  final IconData icon;
  final String label;

  /// A solid colour of its own under white, as Mail's blue; else the
  /// theme's container.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = color == null ? colors.onPrimaryContainer : Colors.white;
    return Container(
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color ?? colors.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, color: foreground),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// One action of a row's long-press menu.
typedef _ItemAction = ({
  Key key,
  IconData icon,
  String label,
  VoidCallback run,
});

/// What a long press on a row offers, as a menu sheet: the row's name and
/// its actions. Felt as the press takes, as in iOS.
Future<void> _showItemActions(
  BuildContext context, {
  required String title,
  required List<_ItemAction> actions,
}) {
  HapticFeedback.mediumImpact();
  return showAppSheet<void>(
    context: context,
    compact: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        key: const ValueKey('item-actions'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              _Space.sheet,
              0,
              _Space.sheet,
              8,
            ),
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _rowTitleStyle(sheet),
            ),
          ),
          for (final action in actions)
            ListTile(
              key: action.key,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: _Space.sheet,
              ),
              leading: AppIcon(action.icon),
              title: Text(action.label),
              onTap: () {
                Navigator.pop(sheet);
                action.run();
              },
            ),
          SizedBox(height: 8 + _systemButtonsRoom(sheet)),
        ],
      ),
    ),
  );
}

/// Text that wraps between words rather than inside one. When a single word
/// is wider than the space, as long German words are with large text, the
/// font shrinks until that word fits, but not below 70%: past that a break
/// inside the word reads better than tiny text.
class _WholeWords extends StatelessWidget {
  const _WholeWords(
    this.text, {
    this.style,
    this.textAlign,
    this.maxLines,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      style: _fitWords(context, text, style, constraints.maxWidth),
    ),
  );
}

TextStyle? _fitWords(
  BuildContext context,
  String text,
  TextStyle? style,
  double width,
) {
  if (!width.isFinite) return style;
  final scaler = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  final words = text.split(RegExp(r'\s+'));
  double widest(TextStyle style) {
    var result = 0.0;
    for (final word in words) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      result = math.max(result, painter.width);
      painter.dispose();
    }
    return result;
  }

  final base = DefaultTextStyle.of(context).style.merge(style);
  final smallest = (base.fontSize ?? 14) * 0.7;
  var fitted = base;
  // Large text can scale non-linearly, so check again after each step.
  for (var step = 0; step < 4; step++) {
    final needed = widest(fitted);
    final size = fitted.fontSize ?? 14;
    if (needed <= width || size <= smallest) break;
    fitted = fitted.copyWith(
      fontSize: math.max(smallest, size * width / needed * 0.98),
    );
  }
  return identical(fitted, base) ? style : fitted;
}

/// Lower case without Polish accents, one letter for one, so positions
/// stay the same as in the original. Searches compare in it: "lukasz"
/// finds "Łukasz".
String _plainPolish(String value) {
  const from = 'ąćęłńóśźż';
  const to = 'acelnoszz';
  final lower = value.toLowerCase();
  final out = StringBuffer();
  for (final unit in lower.split('')) {
    final index = from.indexOf(unit);
    out.write(index < 0 ? unit : to[index]);
  }
  return out.toString();
}

/// [child] wider than the room it is given by [amount] on each side, as a
/// row whose tint reaches nearer the screen's edges than the page's margin.
class _Bleed extends SingleChildRenderObjectWidget {
  const _Bleed(this.amount, {required super.child});

  final double amount;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(amount);

  @override
  void updateRenderObject(BuildContext context, _RenderBleed renderObject) =>
      renderObject.amount = amount;
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._amount) : super(null);

  double _amount;
  set amount(double value) {
    if (value == _amount) return;
    _amount = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final width = constraints.maxWidth + 2 * _amount;
    child.layout(
      constraints.copyWith(minWidth: width, maxWidth: width),
      parentUsesSize: true,
    );
    size = constraints.constrain(Size(constraints.maxWidth, child.size.height));
    (child.parentData! as BoxParentData).offset = Offset(-_amount, 0);
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(width + 2 * _amount) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(width + 2 * _amount) ?? 0;
}

/// Says something short at the bottom of the screen: on glass over the tab
/// bar in the glass design, in a snack bar elsewhere. Taken before a wait,
/// as a messenger is, it keeps what it needs of the context.
class _Notifier {
  _Notifier._(this._messenger, this._overlay);

  factory _Notifier.of(BuildContext context) => _Notifier._(
    ScaffoldMessenger.maybeOf(context),
    GlassStyle.of(context) ? Overlay.maybeOf(context, rootOverlay: true) : null,
  );

  final ScaffoldMessengerState? _messenger;

  /// Where the glass word goes, in the glass design.
  final OverlayState? _overlay;

  /// Shows [text], with a button [action] that does [onAction], and does
  /// [onTap] when the word itself is tapped. With [replace], a snack bar on
  /// screen goes first; a glass word always takes the last one's place.
  /// Completes once the word has gone.
  Future<void> show(
    String text, {
    Key? key,
    String? action,
    VoidCallback? onAction,
    VoidCallback? onTap,
    bool replace = false,
  }) {
    final overlay = _overlay;
    if (overlay != null && overlay.mounted) {
      return showGlassToast(
        overlay,
        text: text,
        key: key,
        actionLabel: action,
        onAction: onAction,
        onTap: onTap,
      );
    }
    final messenger = _messenger;
    if (messenger == null || !messenger.mounted) return Future.value();
    if (replace) messenger.hideCurrentSnackBar();
    return messenger
        .showSnackBar(
          SnackBar(
            key: key,
            content: onTap == null
                ? Text(text)
                : InkWell(onTap: onTap, child: Text(text)),
            action: action == null
                ? null
                : SnackBarAction(label: action, onPressed: onAction ?? () {}),
          ),
        )
        .closed
        .then((_) {});
  }
}

/// A switch on its own: iOS's in the glass design, UIKit's on iOS 26, and
/// the platform's own elsewhere. [key] goes to the switch itself.
Widget _appSwitch(
  BuildContext context, {
  Key? key,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) => GlassStyle.of(context)
    ? GlassSwitch(key: key, value: value, onChanged: onChanged)
    : Switch.adaptive(key: key, value: value, onChanged: onChanged);

/// Asks for a time: Material's clock elsewhere; in the glass design iOS's
/// wheels in a sheet, UIKit's own on iOS 26 and drawn alike on glass
/// elsewhere. [title] says what the time is for.
Future<TimeOfDay?> _pickTime(
  BuildContext context,
  TimeOfDay initial, {
  required String title,
}) async {
  if (!GlassStyle.of(context)) {
    return showTimePicker(context: context, initialTime: initial);
  }
  final theme = Theme.of(context);
  final native = await GlassPlatform.pickTime(
    minutes: initial.hour * 60 + initial.minute,
    title: title,
    cancel: MaterialLocalizations.of(context).cancelButtonLabel,
    done: context.tr('timeDone'),
    locale: Localizations.localeOf(context).toLanguageTag(),
    tint: theme.colorScheme.primary,
    dark: theme.brightness == Brightness.dark,
  );
  if (native.asked) {
    final minutes = native.minutes;
    return minutes == null
        ? null
        : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  }
  if (!context.mounted) return null;
  return _glassTimeSheet(context, initial, title: title);
}

/// iOS's wheels for a time on a sheet of glass, with Cancel and Done above
/// them.
Future<TimeOfDay?> _glassTimeSheet(
  BuildContext context,
  TimeOfDay initial, {
  required String title,
}) {
  var picked = initial;
  return showAppSheet<TimeOfDay>(
    context: context,
    compact: true,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      final colors = theme.colorScheme;
      return SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  TextButton(
                    key: const ValueKey('time-cancel'),
                    onPressed: () => Navigator.pop(sheet),
                    child: Text(
                      MaterialLocalizations.of(sheet).cancelButtonLabel,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('time-done'),
                    onPressed: () => Navigator.pop(sheet, picked),
                    style: TextButton.styleFrom(
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(sheet.tr('timeDone')),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 216,
              child: CupertinoTheme(
                data: CupertinoThemeData(
                  brightness: theme.brightness,
                  primaryColor: colors.primary,
                  // In the app's typeface: the system's of iOS is not on
                  // other phones.
                  textTheme: CupertinoTextThemeData(
                    dateTimePickerTextStyle: TextStyle(
                      fontFamily: theme.textTheme.bodyLarge?.fontFamily,
                      fontSize: 21,
                      letterSpacing: -0.6,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                child: CupertinoDatePicker(
                  key: const ValueKey('time-wheels'),
                  mode: CupertinoDatePickerMode.time,
                  initialDateTime: DateTime(
                    2000,
                    1,
                    1,
                    initial.hour,
                    initial.minute,
                  ),
                  use24hFormat: MediaQuery.alwaysUse24HourFormatOf(sheet),
                  onDateTimeChanged: (value) =>
                      picked = TimeOfDay.fromDateTime(value),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// A choice among a few, under [label]: Material's drop-down field
/// elsewhere; in the glass design [GlassPickerRow], iOS's pop-up button.
class _PickerField<T> extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });

  final String label;
  final T value;

  /// Each choice and what it reads.
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    if (GlassStyle.of(context)) {
      return GlassPickerRow<T>(
        label: label,
        value: value,
        options: options,
        onChanged: change,
      );
    }
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final (value, label) in options)
          DropdownMenuItem(value: value, child: Text(label)),
      ],
      onChanged: change == null ? null : (value) => change(value as T),
    );
  }
}

/// One button of an [_appAlert]: what it reads and the answer it gives.
class _AlertAction<T> {
  const _AlertAction(
    this.label,
    this.value, {
    this.answer,
    this.key,
    this.primary = false,
  });

  final String label;
  final T? value;

  /// The answer, made when the button is pressed, in place of [value].
  final T? Function()? answer;
  final Key? key;

  T? get _given => answer == null ? value : answer!();

  /// The button that goes ahead, filled.
  final bool primary;
}

/// A dialog with [title] over [content] and [actions] under them: Material's
/// alert elsewhere; in the glass design on a glass panel, which comes up out
/// of the page, UIKit's glass on iOS 26. With no actions, the glass one has
/// a button to close it, as iOS's always do; a tap beside it closes it too.
Future<T?> _appAlert<T>(
  BuildContext context, {
  Key? key,
  Widget? icon,
  required String title,
  required Widget content,
  List<_AlertAction<T>> actions = const [],
  bool scrollable = false,
}) {
  Widget button(BuildContext dialog, _AlertAction<T> action) => action.primary
      ? FilledButton(
          key: action.key,
          onPressed: () => Navigator.pop(dialog, action._given),
          child: Text(action.label),
        )
      : TextButton(
          key: action.key,
          onPressed: () => Navigator.pop(dialog, action._given),
          child: Text(action.label),
        );
  if (!GlassStyle.of(context)) {
    return showDialog<T>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: key,
        icon: icon,
        title: Text(title),
        scrollable: scrollable,
        content: content,
        actions: actions.isEmpty
            ? null
            : [for (final action in actions) button(dialog, action)],
      ),
    );
  }
  return showAppDialog<T>(
    context: context,
    builder: (dialog) {
      final theme = Theme.of(dialog);
      return AppDialog(
        key: key,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: content,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (actions.isEmpty)
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: Text(
                        MaterialLocalizations.of(dialog).closeButtonLabel,
                      ),
                    ),
                  for (final action in actions) button(dialog, action),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The menu over text selected in a [SelectableText]: iOS's own edit menu in
/// the glass design where the system shows it, glass elsewhere in it, and
/// the platform's toolbar in the other designs.
Widget _textMenu(BuildContext context, EditableTextState state) =>
    glassTextMenu(context, state);
