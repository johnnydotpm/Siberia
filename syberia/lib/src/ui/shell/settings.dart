part of '../app_shell.dart';

const _repositoryUrl = 'https://github.com/johnnydotpm/Siberia';

Future<void> _openLink(BuildContext context, String link) async {
  final opened = await launchUrl(
    Uri.parse(link),
    mode: LaunchMode.externalApplication,
  );
  if (!opened && context.mounted) {
    _Notifier.of(context).show(link);
  }
}

class _Settings extends StatelessWidget {
  const _Settings(this.controller);
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final bridge = controller.homeWidget ?? const HomeWidgetBridge();
    final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final settings = controller.gradeAverage;
    final notifications = controller.notificationSettings;
    final enabledCategories = SchoolNotificationCategory.values
        .where(notifications.allows)
        .length;
    return _PageList(
      padding: const EdgeInsets.all(_Space.page),
      children: [
        _SettingsProfile(controller),
        if (controller.activeProfile != null)
          _SettingsSection(
            title: context.tr('profileRole'),
            children: [
              ListTile(
                key: const ValueKey('settings-parent'),
                leading: const _SettingsIcon(Icons.family_restroom_rounded),
                title: Text(context.tr('parentSettings')),
                onTap: () => _showParentSettings(context, controller),
              ),
            ],
          ),
        if (controller.isParent)
          _SettingsSection(
            title: context.tr('settingsChildren'),
            children: [_ChildRows(controller)],
          ),
        if (controller.isParent)
          _SettingsSection(
            title: context.tr('excuseSettings'),
            children: [
              if (controller.activeProfile?.supportsAbsenceRequests == true)
                ListTile(
                  key: const ValueKey('settings-absence-requests'),
                  title: Text(context.tr('absenceRequests')),
                  leading: const _SettingsIcon(Icons.fact_check_outlined),
                  onTap: () => _showAbsenceRequests(context, controller),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: TextFormField(
                  contextMenuBuilder: _textMenu,
                  key: const ValueKey('settings-excuse-signature'),
                  initialValue: controller.excuseSignature,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: context.tr('excuseSignature'),
                    hintText: context.tr('excuseSignatureHint'),
                  ),
                  onChanged: controller.setExcuseSignature,
                ),
              ),
              if (controller.activeProfile case final profile?)
                _ExcuseWording(controller, profile),
            ],
          ),
        _SettingsSection(
          title: context.tr('settingsAppearance'),
          children: [
            _PreviewChoice<AppColorMode>(
              title: context.tr('colorMode'),
              icon: Icons.brightness_6_rounded,
              selected: controller.colorMode,
              onSelected: controller.setColorMode,
              options: [
                for (final mode in AppColorMode.values)
                  (
                    value: mode,
                    label: context.tr('colorMode_${mode.name}'),
                    key: ValueKey('settings-theme-${mode.name}'),
                    preview: _ThemePreview(mode),
                  ),
              ],
            ),
            _DesignChoice(controller, keyPrefix: 'settings'),
            // Only the glass Flutter draws follows these: UIKit's follows
            // the system's own settings.
            if (GlassStyle.of(context) &&
                GlassPlatform.backend == GlassBackend.rendered) ...[
              _GlassDensityTile(controller),
              _SwitchTile(
                key: const ValueKey('settings-glass-solid'),
                secondary: const _SettingsIcon(Icons.layers_outlined),
                title: Text(context.tr('glassSolid')),
                subtitle: Text(context.tr('glassSolidDescription')),
                value: controller.glassSolid,
                onChanged: controller.setGlassSolid,
              ),
            ],
            // Only where the phone has wallpaper colours: Android 12 and newer.
            if (controller.design == AppDesign.expressive &&
                controller.wallpaperColors != null)
              _SwitchTile(
                key: const ValueKey('settings-wallpaper-colors'),
                secondary: const _SettingsIcon(Icons.palette_rounded),
                title: Text(context.tr('wallpaperColors')),
                subtitle: Text(context.tr('wallpaperColorsDescription')),
                value: controller.useWallpaperColors,
                onChanged: controller.setUseWallpaperColors,
              ),
            ListTile(
              key: const ValueKey('settings-language'),
              leading: const _SettingsIcon(Icons.language_rounded),
              title: Text(context.tr('language')),
              subtitle: Text(_languageName(context, controller.locale)),
              trailing: const _Chevron(),
              onTap: () => _showLanguageSheet(context, controller),
            ),
          ],
        ),
        _SettingsSection(
          title: context.tr('settingsSyncNotifications'),
          children: [
            _SwitchTile(
              secondary: const _SettingsIcon(Icons.sync_rounded),
              title: Text(context.tr('autoSyncOnOpen')),
              subtitle: Text(context.tr('autoSyncOnOpenDescription')),
              value: controller.autoSyncOnOpen,
              onChanged: controller.setAutoSyncOnOpen,
            ),
            ListTile(
              key: const ValueKey('settings-notifications'),
              leading: const _SettingsIcon(Icons.notifications_active_rounded),
              title: Text(context.tr('notifications')),
              subtitle: Text(
                notifications.enabled
                    ? context.trArgs('notificationsOn', {
                        'enabled': '$enabledCategories',
                        'total': '${SchoolNotificationCategory.values.length}',
                      })
                    : context.tr('notificationsOff'),
              ),
              trailing: const _Chevron(),
              onTap: () => _showNotificationSettings(context, controller),
            ),
          ],
        ),
        _SettingsSection(
          title: context.tr('settingsScreens'),
          children: [
            ListTile(
              key: const ValueKey('settings-today-screen'),
              leading: const _SettingsIcon(Icons.dashboard_customize_rounded),
              title: Text(context.tr('todayCustomizeSettings')),
              trailing: const _Chevron(),
              onTap: () {
                // On a phone Today itself is arranged; a wide screen
                // arranges it in a sheet.
                final editing = _TodayEditScope.read(context);
                if (editing == null) {
                  _showTodayLayoutSheet(context, controller);
                  return;
                }
                controller.selectTab(_Pages.today);
                editing.value = true;
              },
            ),
            ListTile(
              key: const ValueKey('settings-bottom-tabs'),
              leading: const _SettingsIcon(Icons.space_dashboard_rounded),
              title: Text(context.tr('settingsBottomTabs')),
              subtitle: Text(
                [
                  for (final tab in controller.bottomTabs)
                    context.tr(_tabLooks[tab].label),
                ].join(' · '),
              ),
              trailing: const _Chevron(),
              onTap: () => _showBottomTabsSheet(context, controller),
            ),
            ListTile(
              key: const ValueKey('settings-timetable'),
              leading: const _SettingsIcon(Icons.calendar_view_week_rounded),
              title: Text(context.tr('timetable')),
              subtitle: Text(context.tr('timetableStyle')),
              trailing: const _Chevron(),
              onTap: () => _showTimetableSettings(context, controller),
            ),
            ListTile(
              key: const ValueKey('settings-short-names'),
              leading: const _SettingsIcon(Icons.short_text_rounded),
              title: Text(context.tr('shortSubjectNames')),
              subtitle: Text(
                [
                  context.tr('shortSubjectNamesDescription'),
                  if (controller.together) context.tr('togetherSettingsNote'),
                ].join('\n'),
              ),
              trailing: const _Chevron(),
              onTap: () => showAppSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (_) => SubjectShortNamesSheet(controller: controller),
              ),
            ),
            _PreviewChoice<AttendanceChartStyle>(
              title: context.tr('attendanceChartStyle'),
              icon: Icons.donut_large_rounded,
              selected: controller.attendanceChartStyle,
              onSelected: controller.setAttendanceChartStyle,
              options: [
                for (final style in AttendanceChartStyle.values)
                  (
                    value: style,
                    label: context.tr('chartStyle_${style.name}'),
                    key: ValueKey('settings-chart-${style.name}'),
                    preview: _ChartPreview(style),
                  ),
              ],
            ),
          ],
        ),
        _SettingsSection(
          title: context.tr('grades'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Each profile keeps its own; a change here is all of
                  // theirs.
                  if (controller.together) ...[
                    Text(
                      context.tr('togetherSettingsNote'),
                      key: const ValueKey('settings-together-note'),
                      style: _metaStyle(context),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final (sign, key, value) in [
                    ('+', 'grade-plus', settings.plus),
                    ('-', 'grade-minus', settings.minus),
                  ]) ...[
                    if (sign == '-') const SizedBox(height: 16),
                    Row(
                      children: [
                        _SettingsIcon(
                          sign == '+'
                              ? Icons.add_rounded
                              : Icons.remove_rounded,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            '${context.tr(sign == '+' ? 'gradePlusValue' : 'gradeMinusValue')} · 3$sign',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: _Segmented<double>(
                        key: ValueKey(key),
                        showSelectedIcon: false,
                        segments: [
                          for (final modifier
                              in GradeAverageSettings.modifierOptions)
                            ButtonSegment(
                              value: modifier,
                              label: Text(
                                _decimal(
                                  context,
                                  sign == '+' ? 3 + modifier : 3 - modifier,
                                ),
                              ),
                            ),
                        ],
                        selected: {value},
                        onSelectionChanged: (selection) =>
                            controller.setGradeAverageSettings(
                              sign == '+'
                                  ? settings.copyWith(plus: selection.first)
                                  : settings.copyWith(minus: selection.first),
                            ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _SwitchTile(
              key: const ValueKey('grade-weighted'),
              secondary: const _SettingsIcon(Icons.balance_rounded),
              title: Text(context.tr('weightedAverage')),
              subtitle: Text(context.tr('weightedAverageDescription')),
              value: settings.weighted,
              onChanged: (value) => controller.setGradeAverageSettings(
                settings.copyWith(weighted: value),
              ),
            ),
            _AveragePreview(controller),
          ],
        ),
        if (bridge.configurableInApp || ios)
          _SettingsSection(
            title: context.tr('homeWidgets'),
            children: [
              _HomeWidgetsRow(bridge, controller),
              if (ios && controller.profiles.length > 1)
                _WidgetProfileRow(controller),
              if (ios || android)
                _SwitchTile(
                  key: const ValueKey('settings-live-activity'),
                  secondary: const _SettingsIcon(Icons.schedule_rounded),
                  title: Text(context.tr('liveActivity')),
                  subtitle: Text(
                    context.tr(
                      android
                          ? 'liveActivityDescriptionAndroid'
                          : 'liveActivityDescription',
                    ),
                  ),
                  value: controller.liveActivityOn,
                  onChanged: controller.setLiveActivity,
                ),
            ],
          ),
        _SettingsSection(
          title: context.tr('settingsAbout'),
          children: [
            ListTile(
              leading: const _SettingsIcon(Icons.info_outline_rounded),
              title: const Text('SiberiaGB ${AppBuildInfo.version}'),
              subtitle: Text(
                '${context.tr('buildCommit')}: ${AppBuildInfo.shortCommit}',
              ),
            ),
            _CheckUpdatesRow(controller),
            // The demo leaves the setup until it ends.
            if (!controller.isDemo)
              ListTile(
                key: const ValueKey('settings-onboarding'),
                leading: const _SettingsIcon(Icons.restart_alt_rounded),
                title: Text(context.tr('onboardingAgain')),
                trailing: const _Chevron(),
                // The settings move back and the setup comes forward.
                onTap: () => ScreenTransitions.run(
                  context,
                  ScreenChange.zoom,
                  controller.restartOnboarding,
                ),
              ),
            ListTile(
              key: const ValueKey('settings-whats-new'),
              leading: const _SettingsIcon(Icons.new_releases_rounded),
              title: Text(context.tr('whatsNew')),
              trailing: const AppIcon(Icons.open_in_new_rounded, size: 20),
              onTap: () => _openLink(context, '$_repositoryUrl/releases'),
            ),
            ListTile(
              key: const ValueKey('settings-source'),
              leading: const _SettingsIcon(Icons.code_rounded),
              title: Text(context.tr('sourceCode')),
              subtitle: const Text('github.com/johnnydotpm/Siberia'),
              trailing: const AppIcon(Icons.open_in_new_rounded, size: 20),
              onTap: () => _openLink(context, _repositoryUrl),
            ),
          ],
        ),
        const SizedBox(height: _Space.section),
        Center(
          child: TextButton.icon(
            key: const ValueKey('settings-reset'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => _confirmResetSettings(context, controller),
            icon: const AppIcon(Icons.restart_alt_rounded),
            label: Text(context.tr('resetSettings')),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// A titled group of settings in one card.
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _Space.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupLabel(title, accent: true),
          Card(
            clipBehavior: Clip.antiAlias,
            // Expressive: a group of the settings, rounded as the mockup's.
            shape: ExpressiveStyle.of(context)
                ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Corners.extraLarge),
                  )
                : null,
            child: Column(
              children: [
                for (final (index, child) in children.indexed) ...[
                  // From the text on, past the icon, as in the system's
                  // own settings.
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: ExpressiveStyle.of(context) ? 72 : 66,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The icon at the start of a settings row.
class _SettingsIcon extends StatelessWidget {
  const _SettingsIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final expressive = ExpressiveStyle.of(context);
    return Container(
      width: expressive ? 40 : 34,
      height: expressive ? 40 : 34,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(expressive ? Corners.medium : 10),
      ),
      child: AppIcon(
        icon,
        size: expressive ? 24 : 20,
        color: colors.onPrimaryContainer,
      ),
    );
  }
}

/// The signed-in student, when the data was last synced, and a sync button.
class _SettingsProfile extends StatelessWidget {
  const _SettingsProfile(this.controller);
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final several = controller.profiles.length > 1;
    return Card(
      key: const ValueKey('settings-profile'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showProfiles(context, controller),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
          child: Row(
            children: [
              _OpenProfileSign(
                controller,
                radius: 28,
                news: controller.otherProfilesHaveNews,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      several
                          ? _plural(
                              context,
                              controller.profiles.length,
                              'profiles',
                            )
                          : context.tr('profile'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: muted,
                      ),
                    ),
                    Text(
                      _openProfileName(context, controller),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_openProfileDetail(context, controller)
                        case final detail when detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        AppIcon(
                          Icons.cloud_done_rounded,
                          size: 15,
                          color: muted,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          // "przed chwilą" turns into "5 min temu" on its own.
                          child: _MinuteClock(
                            builder: (context, _) => Text(
                              _syncedAgo(context, controller.snapshot.lastSync),
                              key: const ValueKey('settings-synced-ago'),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (controller.syncing)
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton(
                  key: const ValueKey('settings-sync'),
                  tooltip: context.tr('sync'),
                  onPressed: controller.sync,
                  icon: const AppIcon(Icons.sync_rounded),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Synced just now", "5 min ago", "2 h ago", or the date.
String _syncedAgo(BuildContext context, DateTime lastSync) {
  final elapsed = clock.now().difference(lastSync);
  if (elapsed.inMinutes < 1) return context.tr('syncedJustNow');
  if (elapsed.inHours < 1) {
    return context.trArgs('syncedMinutesAgo', {
      'minutes': '${elapsed.inMinutes}',
    });
  }
  if (elapsed.inHours < 24) {
    return context.trArgs('syncedHoursAgo', {'hours': '${elapsed.inHours}'});
  }
  return context.trArgs('syncedAt', {
    'date': '${_shortDate(context, lastSync)}, ${_time(lastSync)}',
  });
}

const _languageCodes = ['pl', 'en', 'ru', 'de', 'uk'];

String _languageName(BuildContext context, Locale? locale) =>
    switch (locale?.languageCode) {
      null => context.tr('systemLanguage'),
      'pl' => context.tr('polish'),
      'en' => context.tr('english'),
      'ru' => context.tr('russian'),
      'de' => context.tr('german'),
      'uk' => context.tr('ukrainian'),
      final code => code,
    };

Future<void> _showLanguageSheet(
  BuildContext context,
  AppController controller,
) => showAppSheet<void>(
  context: context,
  compact: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => SafeArea(
    child: Padding(
      key: const ValueKey('language-sheet'),
      // The rows' own 16 makes the sheet's 20.
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              sheetContext.tr('language'),
              style: _sheetTitleStyle(sheetContext),
            ),
          ),
          for (final code in [null, ..._languageCodes])
            ListTile(
              key: ValueKey('language-${code ?? 'system'}'),
              title: Text(
                _languageName(sheetContext, code == null ? null : Locale(code)),
              ),
              trailing: controller.locale?.languageCode == code
                  ? AppIcon(
                      Icons.check_rounded,
                      color: Theme.of(sheetContext).colorScheme.primary,
                    )
                  : null,
              // The texts dissolve into the new language as the sheet goes.
              onTap: () => ScreenTransitions.run(
                sheetContext,
                ScreenChange.dissolve,
                () {
                  controller.setLocale(code == null ? null : Locale(code));
                  Navigator.pop(sheetContext);
                },
              ),
            ),
        ],
      ),
    ),
  ),
);

class _HomeWidgetsRow extends StatefulWidget {
  const _HomeWidgetsRow(this.bridge, this.controller);
  final HomeWidgetBridge bridge;
  final AppController controller;

  @override
  State<_HomeWidgetsRow> createState() => _HomeWidgetsRowState();
}

class _HomeWidgetsRowState extends State<_HomeWidgetsRow> {
  late final Future<HomeWidgetStatus?> _status = widget.bridge.status();

  @override
  Widget build(BuildContext context) {
    final android = widget.bridge.configurableInApp;
    return ListTile(
      key: const ValueKey('settings-home-widgets'),
      leading: const _SettingsIcon(Icons.widgets_rounded),
      title: Text(context.tr('homeWidgets')),
      subtitle: android
          ? Text(context.tr('homeWidgetsDescription'))
          : FutureBuilder(
              future: _status,
              builder: (context, snapshot) {
                // A signer that dropped the app group leaves the widget
                // without data; say so instead of the hint.
                final status = snapshot.data;
                if (status != null && !status.shared) {
                  return Text(
                    context.tr('homeWidgetsIosNoGroup'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
                return Text(context.tr('homeWidgetsIosHint'));
              },
            ),
      trailing: android ? const _Chevron() : null,
      onTap: android
          ? () => showAppSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              builder: (_) => HomeWidgetsSheet(
                bridge: widget.bridge,
                profiles: widget.controller.profiles,
                defaultProfileId: widget.controller.widgetProfileId,
              ),
            )
          : null,
    );
  }
}

/// The profile the iPhone widget shows. Its widgets have no settings of
/// their own, so the app picks for them.
class _WidgetProfileRow extends StatelessWidget {
  const _WidgetProfileRow(this.controller);
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final together = controller.widgetProfileId == togetherId;
    final shown = controller.profiles.firstWhere(
      (profile) => profile.id == controller.widgetProfileId,
      orElse: () => controller.profiles.first,
    );
    Widget check(bool selected, BuildContext context) => selected
        ? AppIcon(
            Icons.check_rounded,
            color: Theme.of(context).colorScheme.primary,
          )
        : const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('settings-widget-profile'),
      leading: together
          ? ProfileStack(controller.togetherProfiles, radius: 18)
          : ProfileAvatar(
              name: shown.displayName,
              color: shown.color,
              radius: 18,
            ),
      title: Text(context.tr('widgetProfile')),
      subtitle: Text(together ? context.tr('together') : shown.displayName),
      trailing: const _Chevron(),
      onTap: () => showAppSheet<void>(
        context: context,
        compact: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => ListView(
          shrinkWrap: true,
          primary: false,
          padding: EdgeInsets.fromLTRB(
            _Space.sheet,
            0,
            _Space.sheet,
            24 + MediaQuery.viewPaddingOf(sheetContext).bottom,
          ),
          children: [
            Text(
              sheetContext.tr('widgetProfile'),
              style: _sheetTitleStyle(sheetContext),
            ),
            const SizedBox(height: 12),
            if (controller.canBeTogether)
              ListTile(
                key: const ValueKey('widget-profile-$togetherId'),
                contentPadding: EdgeInsets.zero,
                leading: ProfileStack(controller.togetherProfiles),
                title: Text(sheetContext.tr('together')),
                subtitle: Text(
                  _openProfileDetailOf(controller, together: true),
                ),
                trailing: check(together, sheetContext),
                onTap: () {
                  Navigator.pop(sheetContext);
                  controller.setWidgetProfile(togetherId);
                },
              ),
            for (final profile in controller.profiles)
              ListTile(
                key: ValueKey('widget-profile-${profile.id}'),
                contentPadding: EdgeInsets.zero,
                leading: ProfileAvatar(
                  name: profile.displayName,
                  color: profile.color,
                ),
                title: Text(profile.displayName),
                subtitle: profile.school.isEmpty ? null : Text(profile.school),
                trailing: check(
                  !together && profile.id == shown.id,
                  sheetContext,
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  controller.setWidgetProfile(profile.id);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _CheckUpdatesRow extends StatefulWidget {
  const _CheckUpdatesRow(this.controller);
  final AppController controller;

  @override
  State<_CheckUpdatesRow> createState() => _CheckUpdatesRowState();
}

class _CheckUpdatesRowState extends State<_CheckUpdatesRow> {
  bool _checking = false;

  Future<void> _check() async {
    final controller = widget.controller;
    setState(() => _checking = true);
    final latest = await controller.checkForUpdateNow();
    if (!mounted) return;
    setState(() => _checking = false);
    final notifier = _Notifier.of(context);
    if (latest == null) {
      notifier.show(context.tr('updateCheckFailed'));
    } else if (isNewerVersion(latest, AppBuildInfo.version)) {
      // The Android app downloads and installs it; elsewhere the release's
      // page opens.
      final self = controller.canSelfUpdate;
      void open() => self
          ? controller.installUpdate()
          : _openLink(context, '$_repositoryUrl/releases/latest');
      notifier.show(
        context.trArgs('updateAvailableShort', {'version': latest}),
        key: const ValueKey('update-snackbar-link'),
        onTap: open,
        action: context.tr(self ? 'updateInstall' : 'openRelease'),
        onAction: open,
      );
    } else {
      notifier.show(context.tr('updateLatest'));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final downloading = controller.updateStage == UpdateStage.downloading;
      final failed = controller.updateStage == UpdateStage.failed;
      final progress = controller.updateProgress;
      return ListTile(
        key: const ValueKey('settings-check-updates'),
        leading: const _SettingsIcon(Icons.system_update_rounded),
        title: Text(context.tr('checkUpdates')),
        subtitle: downloading
            ? Text(
                progress == null
                    ? context.tr('updateDownloading')
                    : context.trArgs('updateDownloadingPercent', {
                        'percent': '${(progress * 100).floor()}',
                      }),
              )
            : failed
            ? Text(context.tr('updateDownloadFailed'))
            : null,
        trailing: _checking || downloading
            ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: downloading ? progress : null,
                ),
              )
            : const _Chevron(),
        // After a failed download, a tap tries it again.
        onTap: _checking || downloading
            ? null
            : failed
            ? controller.installUpdate
            : _check,
      );
    },
  );
}

Future<void> _confirmResetSettings(
  BuildContext context,
  AppController controller,
) async {
  final confirmed = await _confirm(
    context,
    title: context.tr('resetSettings'),
    message: context.tr('resetSettingsConfirm'),
    action: context.tr('resetDefaults'),
    actionKey: const ValueKey('settings-reset-confirm'),
  );
  if (!confirmed) return;
  await controller.resetSettings();
  if (!context.mounted) return;
  _Notifier.of(context).show(context.tr('resetSettingsDone'));
}

/// The three tabs beside Today on the bottom bar of [profile], by default
/// the open one.
Future<void> _showBottomTabsSheet(
  BuildContext context,
  AppController controller, {
  SchoolProfile? profile,
}) => showAppSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) =>
      _BottomTabsSheet(controller, profile ?? controller.activeProfile),
);

class _BottomTabsSheet extends StatefulWidget {
  const _BottomTabsSheet(this.controller, this.profile);
  final AppController controller;
  final SchoolProfile? profile;

  @override
  State<_BottomTabsSheet> createState() => _BottomTabsSheetState();
}

class _BottomTabsSheetState extends State<_BottomTabsSheet> {
  late final Set<int> chosen = {
    ...widget.controller.bottomTabsOf(widget.profile).skip(1),
  };

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    primary: false,
    padding: EdgeInsets.fromLTRB(
      _Space.sheet,
      0,
      _Space.sheet,
      24 + MediaQuery.viewPaddingOf(context).bottom,
    ),
    children: [
      Text(context.tr('settingsBottomTabs'), style: _sheetTitleStyle(context)),
      const SizedBox(height: 8),
      Text(context.tr('settingsBottomTabsText')),
      const SizedBox(height: 8),
      for (var tab = 1; tab <= 8; tab++)
        CheckboxListTile(
          key: ValueKey('bottom-tab-$tab'),
          contentPadding: EdgeInsets.zero,
          secondary: AppIcon(_tabLooks[tab].selectedIcon),
          title: Text(context.tr(_tabLooks[tab].label)),
          value: chosen.contains(tab),
          // Three at most: one comes off before another goes on.
          onChanged: chosen.contains(tab) || chosen.length < 3
              ? (value) => setState(() {
                  if (value ?? false) {
                    chosen.add(tab);
                  } else {
                    chosen.remove(tab);
                  }
                })
              : null,
        ),
      const SizedBox(height: 16),
      FilledButton(
        key: const ValueKey('bottom-tabs-save'),
        style: _wideButton,
        onPressed: chosen.length == 3
            ? () {
                final profile = widget.profile;
                if (profile != null) {
                  widget.controller.setBottomTabs(profile.id, [
                    0,
                    ...(chosen.toList()..sort()),
                  ]);
                }
                Navigator.pop(context);
              }
            : null,
        child: Text(context.tr('widgetSave')),
      ),
    ],
  );
}

/// How the generated excuse notes of [profile]'s child read: the greeting,
/// the word for the child and the closing. Each child keeps its own.
class _ExcuseWording extends StatelessWidget {
  const _ExcuseWording(this.controller, this.profile);
  final AppController controller;
  final SchoolProfile profile;

  @override
  Widget build(BuildContext context) {
    final preferences = profile.parentPreferences;
    final word = ExcuseChild.byName(preferences.excuseChild);
    void save(ParentPreferences value) =>
        controller.setParentPreferences(profile.id, value);
    return Padding(
      key: ValueKey('settings-excuse-wording-${profile.id}'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            contextMenuBuilder: _textMenu,
            key: const ValueKey('settings-excuse-greeting'),
            initialValue: preferences.excuseGreeting,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: context.tr('excuseGreeting'),
              hintText: 'Dzień dobry Pani Anno,',
            ),
            onChanged: (value) =>
                save(preferences.copyWith(excuseGreeting: value)),
          ),
          const SizedBox(height: 12),
          // Above its choices: beside them it does not fit a narrow phone.
          Text(context.tr('excuseChildWord')),
          const SizedBox(height: 6),
          _Segmented<ExcuseChild>(
            key: const ValueKey('settings-excuse-child'),
            showSelectedIcon: false,
            segments: [
              for (final value in ExcuseChild.values)
                ButtonSegment(
                  value: value,
                  label: Text(value.nominative.split(' ').last),
                ),
            ],
            selected: {word},
            onSelectionChanged: (value) =>
                save(preferences.copyWith(excuseChild: value.first.name)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            contextMenuBuilder: _textMenu,
            key: const ValueKey('settings-excuse-closing'),
            initialValue: preferences.excuseClosing,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: context.tr('excuseClosing'),
              hintText: defaultExcuseClosing,
            ),
            onChanged: (value) =>
                save(preferences.copyWith(excuseClosing: value)),
          ),
        ],
      ),
    );
  }
}

/// How clear the drawn glass is: from clearer, as iOS 26's, to frostier.
/// It follows the finger, and is written down once the finger lets go.
class _GlassDensityTile extends StatelessWidget {
  const _GlassDensityTile(this.controller);

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ends = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final solid = controller.glassSolid;
    return ValueListenableBuilder(
      valueListenable: controller.glassDensity,
      builder: (context, density, _) => ListTile(
        key: const ValueKey('settings-glass-density'),
        leading: const _SettingsIcon(Icons.tune_rounded),
        enabled: !solid,
        title: Text(context.tr('glassTransparency')),
        subtitle: Row(
          children: [
            Text(context.tr('glassClearer'), style: ends),
            Expanded(
              child: CupertinoSlider(
                key: const ValueKey('settings-glass-density-slider'),
                value: density,
                activeColor: theme.colorScheme.primary,
                onChanged: solid
                    ? null
                    : (value) => controller.setGlassDensity(value, keep: false),
                onChangeEnd: solid ? null : controller.setGlassDensity,
              ),
            ),
            Text(context.tr('glassFrostier'), style: ends),
          ],
        ),
      ),
    );
  }
}
