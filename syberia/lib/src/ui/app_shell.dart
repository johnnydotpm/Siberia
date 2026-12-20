import 'dart:async';

import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/cupertino.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoIcons,
        CupertinoSlider,
        CupertinoSliverRefreshControl,
        CupertinoTextThemeData,
        CupertinoTheme,
        CupertinoThemeData;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, timeDilation;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        BoxParentData,
        ChildLayoutHelper,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        OpacityLayer,
        PipelineOwner,
        RenderAbstractViewport,
        RenderObjectVisitor,
        RenderBoxContainerDefaultsMixin,
        RenderProxyBox,
        RenderShiftedBox;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_build_info.dart';
import '../app_update.dart' show UpdateStage;
import '../data/app_repository.dart';
import '../data/diary_plugin.dart';
import '../data/plugin_text.dart';
import '../debug/diagnostics.dart';
import '../domain/calendar_days.dart';
import '../domain/excuse.dart';
import '../domain/grade_calculator.dart';
import '../domain/librus_error.dart';
import '../domain/models.dart';
import '../domain/profiles.dart';
import '../domain/parent.dart';
import '../domain/sync_news.dart';
import '../domain/today_news.dart';
import '../domain/today_now.dart';
import '../domain/together.dart' show localId, togetherId;
import '../home_widget.dart';
import '../network_vpn.dart';
import '../l10n/app_localizations.dart';
import '../school_notifications.dart';
import '../state/app_controller.dart';
import '../test_reminders.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_tokens.dart';
import 'brand/brand_mark.dart';
import 'brand/brand_wordmark.dart';
import 'brand_logo.dart';
import 'expressive/expressive.dart';
import 'glass/glass_controls_small.dart';
import 'glass/glass_items.dart';
import 'glass/glass_modals.dart';
import 'glass/glass_motion.dart';
import 'glass/glass_picker.dart';
import 'glass/native_glass_menu_button.dart';
import 'glass/glass_platform.dart';
import 'glass/glass_shell.dart';
import 'glass/glass_segmented.dart';
import 'glass/glass_switch.dart';
import 'glass/glass_text_menu.dart';
import 'glass/glass_toast.dart';
import 'glass/glass_toolbar.dart';
import 'home_widget_settings.dart';
import 'linked_text.dart';
import 'profile_avatar.dart';
import 'screen_transitions.dart';
import 'subject_colors.dart';

part 'shell/common.dart';
part 'shell/today.dart';
part 'shell/today_now.dart';
part 'shell/today_content.dart';
part 'shell/today_look.dart';
part 'shell/today_lists.dart';
part 'shell/today_material.dart';
part 'shell/today_blocks.dart';
part 'shell/today_summary.dart';
part 'shell/today_layout_sheet.dart';
part 'shell/today_glass.dart';
part 'shell/today_tiles.dart';
part 'shell/today_edit.dart';
part 'shell/timetable.dart';
part 'shell/timetable_views.dart';
part 'shell/grades.dart';
part 'shell/grade_calculator_sheet.dart';
part 'shell/events_homework.dart';
part 'shell/messages.dart';
part 'shell/message_page.dart';
part 'shell/message_compose.dart';
part 'shell/attendance.dart';
part 'shell/announcements_notices.dart';
part 'shell/settings.dart';
part 'shell/settings_previews.dart';
part 'shell/notification_settings.dart';
part 'shell/account.dart';
part 'shell/parent.dart';
part 'shell/onboarding.dart';
part 'shell/onboarding_intro.dart';
part 'shell/onboarding_motion.dart';
part 'shell/onboarding_sign_in.dart';
part 'shell/onboarding_finale.dart';
part 'shell/free_days.dart';
part 'shell/motion.dart';
part 'shell/sync_news.dart';
part 'shell/debug_menu.dart';
part 'shell/together.dart';
part 'shell/excuse.dart';
part 'shell/selection_bars.dart';
part 'shell/month_calendar.dart';
part 'shell/desktop_look.dart';
part 'shell/desktop_shell.dart';
part 'shell/desktop_layout.dart';
part 'shell/desktop_today.dart';

class AppShell extends StatefulWidget {
  const AppShell({required this.controller, super.key});
  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _pageCount = 10;

  /// The last widget built for each page that has been open. Handing a
  /// hidden page the same widget again lets Flutter skip it, so a change in
  /// the app rebuilds only the page on screen. Pages not opened yet are not
  /// built at all.
  final _pages = <int, Widget>{};
  (bool, bool, bool)? _pagesLayout;
  List<Lesson>? _colorLessons;
  Set<String> _colorSubjects = const {};
  SubjectColors _colors = SubjectColors.empty;

  /// The vertical list last scrolled on each page, to take back to the top.
  final _lists = <int, BuildContext>{};

  /// In the Expressive design: whether each page has scrolled its large
  /// title away, so the top bar shows it. [_titleScroll] ticks on a change.
  final _titleAway = <int, bool>{};
  final _titleScroll = ValueNotifier(0);

  /// The page whose tab was tapped while open, for the page to act on.
  final _reselected = _Reselect();

  /// What the Messages page has picked, shown in the bars while it picks.
  final _selection = _SelectionBars();

  /// The folder of messages open; the glass bar is titled after it.
  final _messagesFolder = ValueNotifier(_MessageFolder.inbox);

  /// Whether Today is being arranged.
  final _todayEditing = ValueNotifier(false);

  /// Everything the shell is drawn from.
  late final _changes = Listenable.merge([
    widget.controller,
    _selection,
    _messagesFolder,
    _todayEditing,
  ]);

  AppController get controller => widget.controller;

  @override
  void dispose() {
    _reselected.dispose();
    _titleScroll.dispose();
    _selection.dispose();
    _messagesFolder.dispose();
    _todayEditing.dispose();
    super.dispose();
  }

  /// The open tab tapped again: its page back to the top, as in system
  /// apps; the timetable back to today.
  void _reselect(int page, {required bool glass}) {
    _reselected.fire(page);
    // The glass shell scrolls its own pages.
    if (glass) return;
    final list = _lists[page];
    if (list == null || !list.mounted) return;
    final position = Scrollable.maybeOf(list)?.position;
    if (position == null) return;
    if (_reduceMotion(context)) {
      position.jumpTo(0);
    } else {
      position.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _onScroll(ScrollNotification notification) {
    // The page's own list, not one nested in it or a horizontal strip.
    if (notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical &&
        notification.context != null) {
      _lists[controller.tabIndex] = notification.context!;
      final away = notification.metrics.pixels > ExpressiveLargeTitle.extent;
      if (_titleAway[controller.tabIndex] != away) {
        _titleAway[controller.tabIndex] = away;
        _titleScroll.value++;
      }
    }
    return false;
  }

  Widget _page(int index) => switch (index) {
    _Pages.today => _Today(controller),
    _Pages.timetable => _Timetable(controller, reselected: _reselected),
    _Pages.grades => _Grades(controller),
    _Pages.events => _Events(controller),
    _Pages.homework => _Homework(controller),
    _Pages.messages => _Messages(controller),
    _Pages.attendance => _Attendance(controller),
    _Pages.announcements => _Announcements(controller),
    _Pages.notices => _Notices(controller),
    _ => _Settings(controller),
  };

  /// Subject colours change only when the set of subjects does, so pages
  /// that use them are not rebuilt by every sync.
  SubjectColors _subjectColors() {
    final lessons = controller.snapshot.lessons;
    if (identical(lessons, _colorLessons)) return _colors;
    _colorLessons = lessons;
    final subjects = {for (final lesson in lessons) lesson.subject};
    if (!setEquals(subjects, _colorSubjects)) {
      _colorSubjects = subjects;
      _colors = SubjectColors.assign(subjects);
    }
    return _colors;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        // The first setup comes before anything else; the demo, started
        // from its logo, leaves it for the time being.
        if (!controller.onboardingDone && !controller.isDemo) {
          _pages.clear();
          return _Onboarding(controller: controller);
        }
        if (!controller.isDemo && !controller.snapshot.profile.connected) {
          _pages.clear();
          return _LoginRequired(controller: controller);
        }
        final wide = constraints.maxWidth >= 900;
        // In the glass design the bars, compact sheets and menus are glass:
        // UIKit's own on iOS 26, drawn by Flutter elsewhere.
        final glass = GlassStyle.of(context);
        // On a computer, the glass design's colours on a layout of its own.
        final desktop = wide && glass && _onComputer;
        final expressive = ExpressiveStyle.of(context);
        // While messages are picked, the bars are about them: the count up
        // top with a way out, the actions in place of the tabs. A wide
        // screen has no such bars, and the page shows them itself.
        final picking = !wide && controller.tabIndex == _messagesTab
            ? _selection.value
            : null;
        String titleOf(int index) => index != _messagesTab
            ? _title(context, index)
            : picking != null
            ? _selectionTitle(context, picking.count)
            // In glass the bar is titled after the folder, as in Mail.
            : _folderName(context, _messagesFolder.value);
        Widget wrap(int index, Widget page) => glass
            ? GlassPageScope(
                // The timetable keeps its day strip under the bar, so it has
                // no title that could scroll away.
                largeTitle: index == 1 ? null : titleOf(index),
                barActions: !wide,
                child: page,
              )
            : expressive
            ? ExpressivePageScope(
                largeTitle: index == 1 ? null : _title(context, index),
                child: page,
              )
            : page;
        // Pages kept from another layout would have the wrong wrapper.
        if (_pagesLayout != (glass, wide, expressive)) {
          _pagesLayout = (glass, wide, expressive);
          _pages.clear();
        }
        final current = controller.tabIndex;
        // Today is arranged on a phone, and only while it shows; a wide
        // screen arranges it in a sheet.
        final canEdit = !wide;
        final editing =
            canEdit && current == _Pages.today && _todayEditing.value;
        if (_todayEditing.value && !editing) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _todayEditing.value = false,
          );
        }
        final pages = [
          for (var index = 0; index < _pageCount; index++)
            index == current
                ? _pages[index] = wrap(index, _page(index))
                : _pages[index] ?? const SizedBox.shrink(),
        ];
        final body = _SubjectScope(
          studentTools: controller.canUseStudentTools,
          names: controller.subjectShortNames,
          colors: _subjectColors(),
          child: _FreeDaysScope(
            days: controller.snapshot.freeDays,
            child: _ControllerScope(
              controller: controller,
              child: _TodayEditScope(
                editing: canEdit ? _todayEditing : null,
                child: _SelectionScope(
                  selection: _selection,
                  hosted: !wide,
                  folder: _messagesFolder,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NotificationListener<ScrollNotification>(
                        onNotification: _onScroll,
                        // Pages fade through one another, as Material's
                        // navigation bar asks; glass switches at once, as
                        // iOS does.
                        child: _TabSwitch(
                          index: current,
                          animate: !glass,
                          children: pages,
                        ),
                      ),
                      // On a computer, in the corner, clear of the page's
                      // title and actions.
                      if (desktop)
                        PositionedDirectional(
                          bottom: 24,
                          end: 28,
                          child: _SyncNewsBanner(controller),
                        )
                      else
                        // Under the top bar, over the page.
                        Positioned(
                          top: 0,
                          left: _Space.page,
                          right: _Space.page,
                          child: Builder(
                            builder: (context) => Padding(
                              padding: EdgeInsets.only(
                                top: MediaQuery.paddingOf(context).top + 8,
                              ),
                              child: Center(child: _SyncNewsBanner(controller)),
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
        if (desktop) {
          final forced = constraints.maxWidth < _DesktopSidebar.foldBelow;
          return Scaffold(
            body: Row(
              children: [
                _DesktopSidebar(
                  controller: controller,
                  folded: forced || controller.sidebarFolded,
                  forced: forced,
                ),
                Expanded(child: _DesktopScope(child: body)),
              ],
            ),
          );
        }
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                SafeArea(
                  child: glass
                      ? Padding(
                          padding: const EdgeInsets.all(8),
                          child: GlassPanel(
                            radius: 28,
                            child: _SideNavigation(
                              controller: controller,
                              permanent: true,
                              glass: true,
                            ),
                          ),
                        )
                      : _SideNavigation(
                          controller: controller,
                          permanent: true,
                        ),
                ),
                if (!glass) const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
          );
        }
        final bottomTabs = controller.bottomTabs;
        final selected = bottomTabs.indexOf(controller.tabIndex);
        if (glass) {
          return GlassShell(
            pageIndex: controller.tabIndex,
            title: titleOf(controller.tabIndex),
            largeTitle: controller.tabIndex != 1,
            tabs: [
              for (final tab in bottomTabs)
                GlassTab(
                  label: context.tr(_tabLooks[tab].label),
                  symbol: _tabLooks[tab].symbol,
                  selectedSymbol: _tabLooks[tab].selectedSymbol,
                  badge: tab == 5 ? controller.snapshot.unreadMessages : 0,
                ),
            ],
            selectedTab: selected < 0 ? null : selected,
            onTabSelected: (index) => controller.selectTab(bottomTabs[index]),
            onTabReselected: (index) =>
                _reselect(bottomTabs[index], glass: true),
            menuLabel: MaterialLocalizations.of(context).openAppDrawerTooltip,
            leading: picking == null
                ? null
                : [
                    GlassBarButton(
                      id: 'selection-close',
                      symbol: GlassSymbol.close,
                      label: context.tr('messagesEndSelection'),
                      onPressed: picking.onClose,
                    ),
                  ],
            actionBar: picking == null
                ? null
                : _glassSelectionActions(context, picking),
            actions: editing
                ? [
                    GlassBarButton(
                      id: 'today-done',
                      symbol: GlassSymbol.checkmark,
                      label: context.tr('timeDone'),
                      prominent: true,
                      onPressed: () => _todayEditing.value = false,
                    ),
                  ]
                : picking != null
                ? [
                    GlassBarButton(
                      id: 'selection-all',
                      symbol: GlassSymbol.selectAll,
                      label: _selectAllLabel(context, picking),
                      onPressed: picking.selectAll,
                    ),
                  ]
                : [
                    if (controller.tabIndex == 5)
                      GlassBarButton(
                        id: 'compose',
                        symbol: GlassSymbol.compose,
                        label: context.tr('newMessage'),
                        prominent: true,
                        separated: true,
                        onPressed: () =>
                            _showComposeMessage(context, controller),
                      ),
                    GlassBarButton(
                      id: 'sync',
                      symbol: GlassSymbol.sync,
                      label: context.tr('sync'),
                      loading: controller.syncing,
                      onPressed: controller.syncing ? null : controller.sync,
                    ),
                    _profileBarButton(context, controller),
                  ],
            drawer: _SideNavigation(controller: controller, glass: true),
            body: body,
          );
        }
        void selectBottomTab(int index) {
          HapticFeedback.selectionClick();
          final page = bottomTabs[index];
          if (page == controller.tabIndex) {
            _reselect(page, glass: false);
          } else {
            controller.selectTab(page);
          }
        }

        return Scaffold(
          drawer: Drawer(
            child: SafeArea(child: _SideNavigation(controller: controller)),
          ),
          // The bars fade from one to the next: a page's to another's,
          // and to the picking ones.
          appBar: _SwitchedBar(
            picking == null
                ? AppBar(
                    // A bar of its own for each page: one scrolled under does
                    // not leave the next page's bar filled.
                    key: ValueKey('app-bar-${controller.tabIndex}'),
                    // In the Expressive design the page opens with its own large
                    // title; the bar shows it once that has scrolled away.
                    title: expressive && controller.tabIndex != 1
                        ? ValueListenableBuilder(
                            valueListenable: _titleScroll,
                            builder: (context, _, child) => AnimatedOpacity(
                              opacity: _titleAway[controller.tabIndex] ?? false
                                  ? 1
                                  : 0,
                              duration: const Duration(milliseconds: 150),
                              child: child,
                            ),
                            child: Text(_title(context, controller.tabIndex)),
                          )
                        : Text(_title(context, controller.tabIndex)),
                    actions: editing
                        ? [
                            // Done, as glass has it: Classic's is a full-screen
                            // dialog's text button, Expressive's a filled one.
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: expressive
                                  ? FilledButton(
                                      key: const ValueKey('today-done'),
                                      onPressed: () =>
                                          _todayEditing.value = false,
                                      child: Text(context.tr('timeDone')),
                                    )
                                  : TextButton(
                                      key: const ValueKey('today-done'),
                                      onPressed: () =>
                                          _todayEditing.value = false,
                                      child: Text(context.tr('timeDone')),
                                    ),
                            ),
                          ]
                        : [
                            // Writing is the messages' own action, in the bar as in
                            // glass. Expressive keeps it beside the page's title.
                            if (!expressive &&
                                controller.tabIndex == _messagesTab)
                              IconButton(
                                key: const ValueKey('messages-compose'),
                                onPressed: () =>
                                    _showComposeMessage(context, controller),
                                icon: const AppIcon(Icons.edit_rounded),
                                tooltip: context.tr('newMessage'),
                              ),
                            // One sign of a sync: the button turns into its spinner.
                            IconButton(
                              key: const ValueKey('sync-button'),
                              onPressed: controller.syncing
                                  ? null
                                  : controller.sync,
                              icon: controller.syncing
                                  ? expressive
                                        // Expressive's own: shapes that morph as they turn.
                                        ? const SizedBox.square(
                                            dimension: 28,
                                            child: FittedBox(
                                              child: LoadingIndicator(),
                                            ),
                                          )
                                        : const SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                  : const AppIcon(Icons.sync_rounded),
                              tooltip: context.tr('sync'),
                            ),
                            IconButton(
                              key: const ValueKey('profile-button'),
                              tooltip: context.tr('profiles'),
                              onPressed: () =>
                                  _showProfiles(context, controller),
                              icon: _OpenProfileSign(
                                controller,
                                radius: 15,
                                news: controller.otherProfilesHaveNews,
                              ),
                            ),
                          ],
                  )
                : expressive
                ? KeyedSubtree(
                    key: const ValueKey('selection-bar'),
                    child: _expressiveSelectionBar(
                      context,
                      picking,
                      title: ValueListenableBuilder(
                        valueListenable: _titleScroll,
                        builder: (context, _, child) => AnimatedOpacity(
                          opacity: _titleAway[controller.tabIndex] ?? false
                              ? 1
                              : 0,
                          duration: const Duration(milliseconds: 150),
                          child: child,
                        ),
                        child: Text(titleOf(controller.tabIndex)),
                      ),
                    ),
                  )
                : KeyedSubtree(
                    key: const ValueKey('selection-bar'),
                    child: _ClassicSelectionBar(picking),
                  ),
          ),
          body: body,
          // Expressive's bar slides away under its floating actions; the
          // classic one gives way to the actions in its place.
          bottomNavigationBar: _SwitchedBottom(
            collapse: expressive,
            child: picking != null
                ? expressive
                      ? const SizedBox.shrink(key: ValueKey('no-bar'))
                      : KeyedSubtree(
                          key: const ValueKey('selection-actions'),
                          child: _ClassicSelectionActions(picking),
                        )
                : controller.design == AppDesign.expressive
                ? ExpressiveNavigationBar(
                    key: const ValueKey('navigation-bar'),
                    selectedIndex: selected,
                    onSelected: selectBottomTab,
                    destinations: [
                      for (final tab in bottomTabs)
                        (
                          icon: _tabLooks[tab].icon,
                          label: context.tr(_tabLooks[tab].label),
                          badge: tab == 5
                              ? controller.snapshot.unreadMessages
                              : 0,
                          badgeText: badgeText(
                            tab == 5 ? controller.snapshot.unreadMessages : 0,
                          ),
                        ),
                    ],
                  )
                // A page opened from the menu has no tab, so none looks
                // selected. NavigationBar always selects one, so the first is
                // drawn plain.
                : NavigationBarTheme(
                    key: const ValueKey('navigation-bar'),
                    data: selected >= 0
                        ? NavigationBarTheme.of(context)
                        : NavigationBarTheme.of(context).copyWith(
                            indicatorColor: Colors.transparent,
                            iconTheme: WidgetStatePropertyAll(
                              IconThemeData(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                    child: NavigationBar(
                      selectedIndex: selected < 0 ? 0 : selected,
                      onDestinationSelected: selectBottomTab,
                      destinations: [
                        for (final tab in bottomTabs)
                          _destination(
                            _tabLooks[tab].icon,
                            // Off the bar, Today stands selected only for show.
                            tab == 0 && selected < 0
                                ? _tabLooks[tab].icon
                                : _tabLooks[tab].selectedIcon,
                            context.tr(_tabLooks[tab].label),
                            badge: tab == 5
                                ? controller.snapshot.unreadMessages
                                : 0,
                          ),
                      ],
                    ),
                  ),
          ),
          // Expressive's actions float where its navigation bar was.
          floatingActionButton: picking != null && expressive
              ? _ExpressiveSelectionToolbar(picking)
              : null,
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
        );
      },
    ),
  );
}

/// How each page shows on the bottom bar: its name, Material icons for the
/// classic bar and symbols for the glass one.
const List<
  ({
    String label,
    IconData icon,
    IconData selectedIcon,
    GlassSymbol symbol,
    GlassSymbol? selectedSymbol,
  })
>
_tabLooks = [
  (
    label: 'today',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    symbol: GlassSymbol.house,
    selectedSymbol: GlassSymbol.houseFill,
  ),
  (
    label: 'timetable',
    icon: Icons.calendar_view_week_outlined,
    selectedIcon: Icons.calendar_view_week_rounded,
    symbol: GlassSymbol.calendar,
    selectedSymbol: null,
  ),
  (
    label: 'grades',
    icon: Icons.school_outlined,
    selectedIcon: Icons.school_rounded,
    symbol: GlassSymbol.graduationCap,
    selectedSymbol: GlassSymbol.graduationCapFill,
  ),
  (
    label: 'calendar',
    icon: Icons.event_note_outlined,
    selectedIcon: Icons.event_note_rounded,
    symbol: GlassSymbol.list,
    selectedSymbol: GlassSymbol.listFill,
  ),
  (
    label: 'homework',
    icon: Icons.assignment_outlined,
    selectedIcon: Icons.assignment_rounded,
    symbol: GlassSymbol.book,
    selectedSymbol: GlassSymbol.bookFill,
  ),
  (
    label: 'messages',
    icon: Icons.mail_outline_rounded,
    selectedIcon: Icons.mail_rounded,
    symbol: GlassSymbol.envelope,
    selectedSymbol: GlassSymbol.envelopeFill,
  ),
  (
    label: 'attendance',
    icon: Icons.fact_check_outlined,
    selectedIcon: Icons.fact_check_rounded,
    symbol: GlassSymbol.checkmark,
    selectedSymbol: GlassSymbol.checkmarkFill,
  ),
  (
    label: 'announcements',
    icon: Icons.campaign_outlined,
    selectedIcon: Icons.campaign_rounded,
    symbol: GlassSymbol.megaphone,
    selectedSymbol: GlassSymbol.megaphoneFill,
  ),
  (
    label: 'notices',
    icon: Icons.chat_bubble_outline_rounded,
    selectedIcon: Icons.chat_bubble_rounded,
    symbol: GlassSymbol.textBubble,
    selectedSymbol: GlassSymbol.textBubbleFill,
  ),
];

/// Tells a page that its tab was tapped while it was open.
class _Reselect extends ChangeNotifier {
  int? page;

  void fire(int value) {
    page = value;
    notifyListeners();
  }
}

NavigationDestination _destination(
  IconData icon,
  IconData selected,
  String label, {
  int badge = 0,
}) {
  // The count stays on the selected tab too, as in the glass bar and the
  // side navigation.
  Widget badged(IconData data) => Badge(
    isLabelVisible: badge > 0,
    label: Text(
      badgeText(badge),
      style: const TextStyle(fontFeatures: _tabular),
    ),
    child: AppIcon(data),
  );
  return NavigationDestination(
    icon: badged(icon),
    selectedIcon: badged(selected),
    label: label,
  );
}

String _title(BuildContext context, int index) => context.tr(
  const [
    'today',
    'timetable',
    'grades',
    'calendar',
    'homework',
    'messages',
    'attendance',
    'announcements',
    'notices',
    'settings',
  ][index],
);

/// Keep a menu that fits stationary, even when inherited scroll physics
/// allow dragging short lists. Overflowing menus retain platform scrolling.
class _MenuScrollPhysics extends ScrollPhysics {
  const _MenuScrollPhysics({super.parent});

  @override
  _MenuScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _MenuScrollPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) =>
      position.maxScrollExtent > position.minScrollExtent &&
      super.shouldAcceptUserOffset(position);
}

/// A row of the side menu in the glass design, as in an iPhone's sidebars:
/// an outlined symbol in the text's colour, filled and in the accent colour
/// once its page is open, as in Notes and Music;
/// the open page on a rounded fill; a press that dims the row instead of
/// spreading ink; and an unread count in grey, as Mail shows it.
class _GlassMenuRow extends StatefulWidget {
  const _GlassMenuRow({
    super.key,
    required this.height,
    required this.selected,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.onTap,
    this.iconScale = 1,
    this.mirrored = false,
    this.count,
  });

  final double height;
  final bool selected;
  final IconData icon;
  final IconData selectedIcon;
  final double iconScale;
  final bool mirrored;
  final String label;
  final String? count;
  final VoidCallback onTap;

  @override
  State<_GlassMenuRow> createState() => _GlassMenuRowState();
}

class _GlassMenuRowState extends State<_GlassMenuRow> {
  bool _pressed = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final selected = widget.selected;
    final fill = selected
        ? colors.onSurface.withValues(alpha: dark ? 0.14 : 0.08)
        : _pressed
        ? colors.onSurface.withValues(alpha: dark ? 0.10 : 0.06)
        : colors.onSurface.withValues(alpha: 0);
    Widget icon = Icon(
      selected ? widget.selectedIcon : widget.icon,
      size: 22 * widget.iconScale,
      color: selected ? colors.primary : colors.onSurface,
    );
    if (widget.mirrored) {
      icon = Transform.flip(flipX: true, child: icon);
    }
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: AnimatedContainer(
            duration: Duration(milliseconds: _pressed ? 60 : 220),
            curve: Curves.easeOut,
            height: widget.height,
            padding: const EdgeInsetsDirectional.only(start: 14, end: 16),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                SizedBox(width: 28, child: Center(child: icon)),
                const SizedBox(width: 14),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 17,
                        letterSpacing: -0.43,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
                if (widget.count case final count?)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Text(
                      count,
                      style: TextStyle(
                        fontSize: 17,
                        letterSpacing: -0.43,
                        fontFeatures: _tabular,
                        color: colors.onSurfaceVariant,
                      ),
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

class _SideNavigation extends StatelessWidget {
  const _SideNavigation({
    required this.controller,
    this.permanent = false,
    this.glass = false,
  });
  final AppController controller;
  final bool permanent;

  /// Whether the menu sits on a glass panel, which must stay visible.
  final bool glass;
  @override
  Widget build(BuildContext context) {
    final entries = <(IconData, String)>[
      (Icons.home_rounded, 'today'),
      (Icons.calendar_view_week_rounded, 'timetable'),
      (Icons.school_rounded, 'grades'),
      (Icons.event_note_rounded, 'calendar'),
      (Icons.assignment_rounded, 'homework'),
      (Icons.mail_rounded, 'messages'),
      (Icons.fact_check_rounded, 'attendance'),
      (Icons.campaign_rounded, 'announcements'),
      (Icons.chat_bubble_rounded, 'notices'),
      (Icons.settings_rounded, 'settings'),
    ];
    return SizedBox(
      width: permanent ? 268 : null,
      child: Material(
        color: glass
            ? Colors.transparent
            : Theme.of(context).colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DebugMenuGesture(
              controller: controller,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(22, 22, 16, 20),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: BrandWordmark(fontSize: 24),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final line = MediaQuery.textScalerOf(context).scale(16);
                  // In the menu that slides in, the rows share its height,
                  // so the last ends above the profile: never shorter than 48
                  // points, as in an iPhone's own sidebars, nor taller than
                  // 72, which fills the largest phone. A hair less than the
                  // share, so rounding never makes the list a little too
                  // tall to keep still.
                  final row = permanent
                      ? null
                      : math.max(
                          math.max(48.0, line * 1.5 + 16),
                          math.min(
                            72.0,
                            constraints.maxHeight / entries.length - 4.01,
                          ),
                        );
                  // A sidebar that stays keeps Material's rows, a little
                  // shorter where they do not all fit.
                  final roomy =
                      entries.length * (math.max(56.0, line * 1.5 + 24) + 4) <=
                      constraints.maxHeight;
                  return ListView.builder(
                    // Scrolls only when the entries do not fit even then, as on
                    // a very short screen or with large text.
                    primary: false,
                    physics: const _MenuScrollPhysics(),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      if (glass) {
                        final unread = controller.snapshot.unreadMessages;
                        return _GlassMenuRow(
                          key: ValueKey('drawer-entry-$index'),
                          height: row ?? 48,
                          selected: controller.tabIndex == index,
                          icon: index < _tabLooks.length
                              ? _tabLooks[index].symbol.icon
                              : CupertinoIcons.gear_alt,
                          selectedIcon: index < _tabLooks.length
                              ? (_tabLooks[index].selectedSymbol ??
                                        _tabLooks[index].symbol)
                                    .icon
                              : CupertinoIcons.gear_alt_fill,
                          iconScale: index < _tabLooks.length
                              ? _tabLooks[index].symbol.scale
                              : 1,
                          mirrored:
                              index < _tabLooks.length &&
                              _tabLooks[index].symbol.mirrored,
                          label: context.tr(entry.$2),
                          count: index == 5 && unread > 0
                              ? badgeText(unread)
                              : null,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            controller.selectTab(index);
                            if (!permanent) Navigator.pop(context);
                          },
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        child: ListTile(
                          key: ValueKey('drawer-entry-$index'),
                          minTileHeight: row,
                          visualDensity: row != null
                              ? VisualDensity.standard
                              : roomy
                              ? null
                              : const VisualDensity(vertical: -2),
                          selected: controller.tabIndex == index,
                          leading: AppIcon(entry.$1),
                          // One line, smaller where it would not fit, as in
                          // an iPhone's sidebars: a row that wrapped would
                          // grow and push the last out of the menu.
                          title: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(context.tr(entry.$2), maxLines: 1),
                          ),
                          trailing:
                              index == 5 &&
                                  controller.snapshot.unreadMessages > 0
                              ? Badge(
                                  label: Text(
                                    badgeText(
                                      controller.snapshot.unreadMessages,
                                    ),
                                    style: const TextStyle(
                                      fontFeatures: _tabular,
                                    ),
                                  ),
                                )
                              : null,
                          onTap: () {
                            controller.selectTab(index);
                            if (!permanent) Navigator.pop(context);
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: ListTile(
                key: const ValueKey('drawer-profile'),
                // iOS rows dim when pressed; no ink spreads from the finger.
                splashColor: glass ? Colors.transparent : null,
                shape: glass
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      )
                    : null,
                leading: _OpenProfileSign(
                  controller,
                  news: controller.otherProfilesHaveNews,
                ),
                title: Text(
                  _openProfileName(context, controller),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _openProfileDetail(context, controller),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  // The sheet outlives the menu, so it opens from the
                  // navigator's context.
                  final navigator = Navigator.of(context);
                  if (!permanent) navigator.pop();
                  _showProfiles(navigator.context, controller);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
