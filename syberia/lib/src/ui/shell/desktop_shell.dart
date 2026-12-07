part of '../app_shell.dart';

/// The sidebar of the desktop layout: the pages in two groups, settings at
/// the bottom and the open profile under them. Folded, it keeps only the
/// icons.
class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.controller,
    required this.folded,
    required this.forced,
  });

  final AppController controller;

  /// Whether only the icons show: as the user left it, or [forced].
  final bool folded;

  /// Whether the window is too narrow for the whole sidebar, which then
  /// stays folded and offers no toggle.
  final bool forced;

  /// The pages of each group, in the order they are listed.
  static const _study = [
    _Pages.today,
    _Pages.timetable,
    _Pages.grades,
    _Pages.homework,
    _Pages.events,
    _Pages.attendance,
  ];
  static const _contact = [
    _Pages.messages,
    _Pages.announcements,
    _Pages.notices,
  ];

  /// The window width under which the sidebar is folded whatever was chosen.
  static const foldBelow = 1100.0;

  static const _settings = 9;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final unread = controller.snapshot.unreadMessages;
    Widget entry(int page) => _DesktopNavRow(
      key: ValueKey('drawer-entry-$page'),
      icon: page == _settings ? Icons.settings_outlined : _tabLooks[page].icon,
      selectedIcon: page == _settings
          ? Icons.settings_rounded
          : _tabLooks[page].selectedIcon,
      label: _title(context, page),
      count: page == _Pages.messages ? unread : 0,
      selected: controller.tabIndex == page,
      folded: folded,
      onTap: () => controller.selectTab(page),
    );
    Widget group(String title, List<int> pages) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!folded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Text(
                context.tr(title).toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: look.groupTitle,
              ),
            ),
          for (final (index, page) in pages.indexed) ...[
            if (index > 0) const SizedBox(height: 2),
            entry(page),
          ],
        ],
      ),
    );
    final toggle = _DesktopIconButton(
      key: const ValueKey('sidebar-toggle'),
      icon: folded ? Icons.menu_rounded : Icons.menu_open_rounded,
      tooltip: context.tr(folded ? 'sidebarExpand' : 'sidebarCollapse'),
      onPressed: () => controller.setSidebarFolded(!folded),
    );
    return Container(
      key: const ValueKey('desktop-sidebar'),
      width: folded ? look.sidebarCollapsedWidth : look.sidebarWidth,
      decoration: BoxDecoration(
        color: look.side,
        border: BorderDirectional(end: BorderSide(color: look.sideLine)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 36,
              child: Row(
                mainAxisAlignment: folded
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  _DebugMenuGesture(
                    controller: controller,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: folded ? 0 : 10,
                      ),
                      child: folded
                          ? const _DesktopMark()
                          : const BrandWordmark(fontSize: 18),
                    ),
                  ),
                  if (!folded) ...[const Spacer(), if (!forced) toggle],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.zero,
                physics: const _MenuScrollPhysics(),
                children: [
                  group('navGroupStudy', _study),
                  group('navGroupContact', _contact),
                ],
              ),
            ),
            entry(_settings),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: look.sideLine)),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DesktopProfileButton(
                      controller: controller,
                      folded: folded,
                    ),
                    if (folded && !forced) ...[
                      const SizedBox(height: 6),
                      Center(child: toggle),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The wordmark folded to its initials.
class _DesktopMark extends StatelessWidget {
  const _DesktopMark();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'S'),
          TextSpan(
            text: 'G',
            style: TextStyle(
              color: dark ? const Color(0xFF6CC3E6) : const Color(0xFF176B8F),
            ),
          ),
        ],
      ),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontFamily: 'Unbounded',
        fontSize: 18,
        height: 1,
        fontWeight: FontWeight.w700,
        color: dark ? Colors.white : const Color(0xFF10222C),
      ),
    );
  }
}

/// A page in the sidebar: its icon, filled while it is open, its name and
/// the count of what is new. Folded, the name goes to a tooltip and a dot
/// stands for the count.
class _DesktopNavRow extends StatelessWidget {
  const _DesktopNavRow({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.folded,
    required this.onTap,
    this.count = 0,
    super.key,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool folded;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final foreground = selected ? look.primary : look.text;
    final radius = BorderRadius.circular(look.navRadius);
    // A larger text makes the row taller rather than cutting the name.
    final height = math.max(
      look.navRow,
      MediaQuery.textScalerOf(context).scale(20) + 16,
    );
    final row = Material(
      color: selected ? look.navOn : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: folded
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    AppIcon(
                      selected ? selectedIcon : icon,
                      size: 20,
                      color: foreground,
                    ),
                    if (!folded) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.body.copyWith(
                            color: foreground,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (count > 0)
                        Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          height: 18,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: look.badge,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            badgeText(count),
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: look.onBadge,
                              fontFeatures: _tabular,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (folded && count > 0)
                PositionedDirectional(
                  top: 6,
                  end: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: look.badge,
                      shape: BoxShape.circle,
                      border: Border.all(color: look.side, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final named = Semantics(
      selected: selected,
      button: true,
      label: count > 0 ? '$label, ${badgeText(count)}' : label,
      excludeSemantics: true,
      child: row,
    );
    return folded ? Tooltip(message: label, child: named) : named;
  }
}

/// The open profile at the foot of the sidebar; a tap opens the profiles.
class _DesktopProfileButton extends StatelessWidget {
  const _DesktopProfileButton({required this.controller, required this.folded});

  final AppController controller;
  final bool folded;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final name = _openProfileName(context, controller);
    final detail = _openProfileDetail(context, controller);
    final radius = BorderRadius.circular(look.navRadius);
    final button = InkWell(
      key: const ValueKey('drawer-profile'),
      borderRadius: radius,
      onTap: () => _showProfiles(context, controller),
      child: Padding(
        // Folded, the sign alone fills the sidebar's width.
        padding: EdgeInsets.symmetric(vertical: 6, horizontal: folded ? 0 : 6),
        child: Row(
          mainAxisAlignment: folded
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            _OpenProfileSign(
              controller,
              radius: 16,
              news: controller.otherProfilesHaveNews,
            ),
            if (!folded) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: look.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: look.text2,
                        ),
                      ),
                  ],
                ),
              ),
              AppIcon(Icons.unfold_more_rounded, size: 18, color: look.text2),
            ],
          ],
        ),
      ),
    );
    return folded
        ? Tooltip(message: [name, detail].join(' · '), child: button)
        : button;
  }
}

/// A small quiet button of the desktop layout, as the sidebar's toggle.
class _DesktopIconButton extends StatelessWidget {
  const _DesktopIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.outlined = false,
    this.size = 28,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool outlined;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = _DesktopLook.of(context);
    final radius = BorderRadius.circular(8);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        excludeSemantics: true,
        child: Opacity(
          opacity: onPressed == null ? 0.45 : 1,
          child: Material(
            type: MaterialType.transparency,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: outlined ? BorderSide(color: look.line) : BorderSide.none,
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: SizedBox.square(
                dimension: size,
                child: Center(
                  child: AppIcon(icon, size: 20, color: look.text2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
