import 'dart:async';

import 'dart:ui' show PlatformDispatcher;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../app_build_info.dart';
import '../app_update.dart';
import '../background_notifications.dart';
import '../data/app_repository.dart';
import '../data/diary_plugins.dart';
import '../data/diary_plugin.dart';
import '../debug/diagnostics.dart';
import '../domain/librus_error.dart';
import '../domain/models.dart';
import '../domain/profiles.dart';
import '../domain/parent.dart';
import '../domain/sync_news.dart';
import '../domain/today_news.dart';
import '../domain/together.dart';
import '../domain/together.dart'
    as together_lib
    show togetherName, togetherSign;
import '../home_widget.dart';
import '../home_widget.dart' as home_widget show displaySubject;
import '../l10n/app_localizations.dart';
import '../live_activity.dart';
import '../ui/glass/glass_quality.dart';
import '../school_notifications.dart';
import '../test_reminders.dart';
import '../theme/wallpaper_colors.dart';

/// The parts of signing in to Librus, in the order they happen.
enum SignInStage {
  /// Librus checks the e-mail and the password.
  checking,

  /// The user picks the students to add.
  choosing,

  /// The first student's data loads.
  loading,
}

class AppController extends ChangeNotifier {
  AppController(
    this._repository, {
    this.updatesEnabled = true,
    this.notifications,
    this.backgroundScheduling,
    this.homeWidget,
    this.liveActivity,
  });

  final AppRepository _repository;
  final bool updatesEnabled;
  final SchoolNotificationService? notifications;
  final Future<void> Function(bool enabled)? backgroundScheduling;
  final HomeWidgetBridge? homeWidget;

  /// The lesson Live Activity on the iPhone's lock screen.
  final LiveActivityBridge? liveActivity;
  AppSnapshot? _snapshot;
  List<SchoolProfile> _profiles = const [];
  Set<String> _profileNews = const {};

  /// The profiles a sync runs for; '' stands for none, as in demo mode.
  final _syncingProfiles = <String>{};
  bool _signingIn = false;
  bool _onboardingDone = true;
  Duration? _intro;
  SignInStage? _signInStage;
  bool _markingMessagesRead = false;
  bool _deletingMessages = false;
  bool get deletingMessages => _deletingMessages;
  bool _loadingSentMessages = false;
  AppError? _sentMessagesError;
  DateTime? _sentMessagesLoadedAt;
  int _tabIndex = 0;
  AppError? _error;
  Locale? _locale;
  String? _latestVersion;
  bool _updateAvailable = false;
  bool _selfUpdate = false;
  bool _selfUpdateAsked = false;
  UpdateStage _updateStage = UpdateStage.idle;
  double? _updateProgress;
  bool _updateCancelled = false;
  bool _disposed = false;
  AttendanceChartStyle _attendanceChartStyle = AttendanceChartStyle.ring;
  AppDesign _design = AppDesign.glass;
  bool _useWallpaperColors = true;
  final _glassDensity = ValueNotifier<double>(0.5);
  bool _glassSolid = false;
  GlassTier _glassTier = GlassTier.full;
  WallpaperColors? _wallpaperColors;
  AppColorMode _colorMode = AppColorMode.system;
  GradeAverageSettings _gradeAverage = const GradeAverageSettings();
  Map<String, String> _subjectShortNames = const {};
  TimetableView _timetableView = TimetableView.timeline;
  bool _mergeTimetableLessons = false;
  bool _showTimetableBreaks = true;
  GradesView _gradesView = GradesView.compact;

  /// Null until the user arranges Today: then it follows the role.
  TodayLayout? _todayLayout;
  TodayTiles? _todayTiles;
  Map<String, DateTime> _doneHomework = const {};
  SyncNews? _syncNews;
  Timer? _homeWidgetDebounce;
  bool _homeWidgetWriting = false;
  bool _homeWidgetAgain = false;
  String? _widgetProfileId;
  SchoolNotificationSettings _notificationSettings =
      const SchoolNotificationSettings();
  bool _autoSyncOnOpen = true;
  bool _liveActivityOn = true;
  Timer? _liveActivityTimer;
  bool _sidebarFolded = false;

  /// Whether every profile in the view together is shown at once.
  bool _together = false;

  /// In the view together: the data of each profile in it, in their order.
  Map<String, AppSnapshot> _parts = const {};

  /// In the view together: the settings and marks of each profile in it.
  Map<String, GradeAverageSettings> _gradeAverages = const {};
  Map<String, Map<String, String>> _shortNamesOf = const {};
  Map<String, Map<String, DateTime>> _doneOf = const {};

  /// The profile of the last error in the view together, if it had one.
  String? _errorSource;

  AppSnapshot get snapshot => _snapshot!;
  bool get isParent => together
      ? togetherProfiles.isNotEmpty &&
            togetherProfiles.every(
              (profile) => profile.role == ProfileRole.parent,
            )
      : activeProfile?.role == ProfileRole.parent;

  /// Whether absences can be excused from here: some diaries' plugins do
  /// not take excuses.
  bool get canExcuseAbsences => together
      ? togetherProfiles.any((profile) => profile.supportsAbsenceRequests)
      : activeProfile?.supportsAbsenceRequests == true;
  bool canUseStudentToolsFor(String? source) {
    final profile = profileOf(source) ?? activeProfile;
    return profile?.role != ProfileRole.parent ||
        (profile?.parentPreferences.studentTools ?? false);
  }

  bool get canUseStudentTools =>
      !isParent || (activeProfile?.parentPreferences.studentTools ?? false);

  /// The bottom bar of the open profile: Today, then three tabs.
  List<int> get bottomTabs => bottomTabsOf(activeProfile);

  /// Today first, then up to three of the tabs [profile] keeps.
  List<int> bottomTabsOf(SchoolProfile? profile) => [
    0,
    ...(profile?.bottomTabs ?? const [0, 1, 2, 5])
        .where((tab) => tab > 0 && tab < 9)
        .toSet()
        .take(3),
  ];

  /// Who uses the profile [id]; null, or the one its account says, leaves
  /// it to the account, so a role never goes stale.
  Future<void> setProfileRole(String id, ProfileRole? role) async {
    final profile = profileOf(id);
    if (profile == null) return;
    final own = profile.parent ? ProfileRole.parent : ProfileRole.student;
    await notifications?.cancelParentSchedules(profile);
    await _repository.setProfileRole(id, role == own ? null : role);
    _profiles = _repository.profiles;
    if (notifications != null) {
      _notificationSettings = await notifications!.settingsForProfile(
        activeProfile,
      );
    }
    notifyListeners();
    await configureBackground();
    await _updateReminders();
  }

  Future<void> setParentPreferences(
    String id,
    ParentPreferences preferences,
  ) async {
    await _repository.setParentPreferences(id, preferences);
    _profiles = _repository.profiles;
    await notifications?.rescheduleParentSchedules(profileOf(id));
    notifyListeners();
    await _updateReminders();
  }

  Future<void> setBottomTabs(String id, List<int> tabs) async {
    if (tabs.length != 4 ||
        tabs.toSet().length != 4 ||
        tabs.any((tab) => tab < 0 || tab >= 10)) {
      return;
    }
    await _repository.setProfileTabs(id, tabs);
    _profiles = _repository.profiles;
    notifyListeners();
  }

  Future<AppSnapshot> absenceSnapshot(String id) =>
      _repository.loadProfileSnapshot(id);
  Future<List<AbsenceRequest>> absenceRequests(String id) =>
      _repository.absenceRequests(id);
  final _sendingAbsences = <String>{};
  Future<void> sendAbsenceRequest({
    required String profileId,
    required Set<String> recordIds,
    required MessageRecipient recipient,
    required String subject,
    required String body,
    List<DateTime> days = const [],
    List<String> reasons = const [],
    bool planned = false,
  }) async {
    final profile = profileOf(profileId);
    if (profile == null ||
        !profile.supportsAbsenceRequests ||
        (recordIds.isEmpty && !planned) ||
        subject.trim().isEmpty ||
        body.trim().isEmpty) {
      throw ArgumentError('Invalid absence request');
    }
    if (!_sendingAbsences.add(profileId)) {
      throw StateError('Sending in progress');
    }
    // The device's time, not [clock]: an id stays unique under a test's clock.
    final requestId = '$profileId-${DateTime.now().microsecondsSinceEpoch}';
    try {
      final data = await _repository.loadProfileSnapshot(profileId);
      final allowed = unexcusedAbsences(data.attendance)
          .map((record) => record.id)
          .toSet();
      if (!allowed.containsAll(recordIds)) {
        throw StateError('Attendance changed; refresh the selection');
      }
      final recipients = await _repository.fetchMessageRecipients(
        profileId: profileId,
      );
      if (!recipients.any((item) => item.id == recipient.id) ||
          !profiles.any((item) => item.id == profileId)) {
        throw StateError('Recipient or profile no longer available');
      }
      final at = clock.now();
      AbsenceRequest entry(AbsenceRequestState state, String messageId) =>
          AbsenceRequest(
            id: requestId,
            profileId: profileId,
            messageId: messageId,
            at: at,
            subject: subject,
            body: body,
            recipient: recipient.name,
            recordIds: recordIds.toList(),
            state: state,
            days: days,
            reasons: reasons,
            planned: planned,
          );
      // Persist uncertainty before the request: interruption must not invite an automatic resend.
      await _repository.recordAbsenceRequest(
        entry(AbsenceRequestState.uncertain, ''),
      );
      _absenceHistory[profileId] = await _repository.absenceRequests(profileId);
      notifyListeners();
      final message = await _repository.sendMessage(
        recipients: [recipient],
        subject: subject,
        body: body,
        profileId: profileId,
      );
      await _repository.recordAbsenceRequest(
        entry(AbsenceRequestState.sent, message.id),
      );
      _absenceHistory[profileId] = await _repository.absenceRequests(profileId);
      if (_together) {
        _changePart(profileId, (snapshot) => snapshot.withSent(message));
      } else if (activeProfile?.id == profileId) {
        _snapshot = snapshot.withSent(message);
      }
      notifyListeners();
    } finally {
      _sendingAbsences.remove(profileId);
    }
  }

  bool get isDemo => _snapshot?.profile.provider == 'Demo';

  /// The login screen's hidden gesture enters a disposable local session.
  void startDemo() {
    if (syncing ||
        _markingMessagesRead ||
        snapshot.profile.provider != 'Signed out') {
      return;
    }
    _snapshot = _repository.enterDemo();
    _profiles = _repository.profiles;
    _doneHomework = const {};
    _forgetSentMessages();
    _error = null;
    _tabIndex = 0;
    notifyListeners();
    _updateHomeWidget();
  }

  /// Whether the first setup has been gone through. Until then it is what
  /// the app shows, and nothing asks for the notification permission
  /// before the setup's own step explains it.
  bool get onboardingDone => _onboardingDone;

  bool get _signedIn => isDemo || snapshot.profile.connected;

  /// Ends the setup and opens the app.
  Future<void> completeOnboarding() async {
    _onboardingDone = true;
    notifyListeners();
    await _repository.saveOnboardingDone();
    await configureBackground();
  }

  /// Goes through the setup again, from the settings, opening on the logo
  /// animation as a first launch does.
  void restartOnboarding() {
    _onboardingDone = false;
    _intro = Duration.zero;
    notifyListeners();
  }

  /// Has the setup open on the startup animation, carried on [from] where the
  /// startup screen got to and played to the whole logo.
  void playIntro({Duration from = Duration.zero}) => _intro = from;

  /// The animation the setup is to open on, given once.
  Duration? takeIntro() {
    final intro = _intro;
    _intro = null;
    return intro;
  }

  /// Whether the open profile is syncing, or an account is being added.
  /// Another profile's sync goes on unseen.
  bool get syncing => _signingIn || _syncingProfiles.contains(_syncKey);

  String get _syncKey =>
      _together ? togetherId : _repository.activeProfile?.id ?? '';

  /// The profiles on the phone, in the order they were added.
  List<SchoolProfile> get profiles => _profiles;

  /// The open profile; null when signed out, in demo mode, or for data from
  /// a repository without profiles.
  SchoolProfile? get activeProfile => _repository.activeProfile;

  /// Whether the profile [profileId] has news the user has not seen.
  bool profileHasNews(String profileId) => _profileNews.contains(profileId);

  /// Whether a profile other than the open one has news.
  bool get otherProfilesHaveNews => _profileNews.any(
    (id) => _together ? !_isTogether(id) : id != activeProfile?.id,
  );

  /// Whether every profile in the view together is shown at once.
  bool get together => _together;

  /// The profiles in the view together, in their order.
  List<SchoolProfile> get togetherProfiles => [
    for (final profile in _profiles)
      if (profile.together) profile,
  ];

  /// Whether the view together can open: two profiles at least are in it.
  bool get canBeTogether => togetherProfiles.length >= 2;

  bool _isTogether(String profileId) =>
      togetherProfiles.any((profile) => profile.id == profileId);

  /// The profile an item of the view together comes from.
  SchoolProfile? profileOf(String? source) => source == null
      ? null
      : _profiles.where((profile) => profile.id == source).firstOrNull;

  /// How an item of the view together shows the profile [source] it comes
  /// from: by the profile's name on its colour, or by its school when
  /// another profile in the view has the same name, as one child at two
  /// schools does. Nothing outside the view together.
  ({String name, int color})? profileMark(String? source) {
    if (!_together) return null;
    final profile = profileOf(source);
    if (profile == null) return null;
    return (name: togetherName(profile), color: profile.color);
  }

  /// The name [profile] goes by beside the others in the view together:
  /// its own, or its school when another one in it has the same name.
  String togetherName(SchoolProfile profile) =>
      together_lib.togetherName(profile, togetherProfiles);

  /// What the initials of [profile] come from in the view together.
  String togetherSign(SchoolProfile profile) =>
      together_lib.togetherSign(profile, togetherProfiles);

  /// The profile the last error came from, in the view together.
  SchoolProfile? get errorProfile =>
      _together && _error != null ? profileOf(_errorSource) : null;

  /// The name and colour the open profile is shown with.
  ({String name, String school, int color}) get profileLook {
    final profile = activeProfile;
    if (profile != null) {
      return (
        name: profile.displayName,
        school: profile.school.isEmpty
            ? snapshot.profile.school
            : profile.school,
        color: profile.color,
      );
    }
    final student = snapshot.profile;
    return (
      name: student.name,
      school: student.school,
      color: freeProfileColor(const [], student.name),
    );
  }

  bool get markingMessagesRead => _markingMessagesRead;
  bool get loadingSentMessages => _loadingSentMessages;
  AppError? get sentMessagesError => _sentMessagesError;
  int get tabIndex => _tabIndex;
  AppError? get error => _error;
  Locale? get locale => _locale;
  String? get latestVersion => _latestVersion;
  bool get updateAvailable => _updateAvailable;

  /// Whether the app downloads and installs a release itself, rather than
  /// opening its page: the Android app, not Preview.
  bool get canSelfUpdate => _selfUpdate;

  UpdateStage get updateStage => _updateStage;

  /// How much of the update has downloaded, 0 to 1; null before the size
  /// is known.
  double? get updateProgress => _updateProgress;
  AttendanceChartStyle get attendanceChartStyle => _attendanceChartStyle;
  AppDesign get design => _design;

  /// Whether the Expressive design should take the wallpaper's colours.
  bool get useWallpaperColors => _useWallpaperColors;

  /// How tinted the drawn glass is, from 0 to 1. It changes under the
  /// user's finger, so only what draws the glass listens to it, not the
  /// whole app.
  ValueListenable<double> get glassDensity => _glassDensity;

  /// Whether the drawn glass is solid, for less transparency.
  bool get glassSolid => _glassSolid;

  /// How much of the drawn glass this phone keeps up with.
  GlassTier get glassTier => _glassTier;

  /// The colours Android picked from the wallpaper; null where the phone
  /// has none, so there is nothing to choose.
  WallpaperColors? get wallpaperColors => _wallpaperColors;

  /// The wallpaper's colours when they are on and the phone has them, for
  /// the Expressive theme; otherwise it takes the brand colour.
  WallpaperColors? get themeWallpaperColors =>
      _useWallpaperColors ? _wallpaperColors : null;

  AppColorMode get colorMode => _colorMode;
  GradeAverageSettings get gradeAverage => _gradeAverage;

  /// The grade average settings of [source], the profile of an item; the
  /// open profile's for a single profile's items.
  GradeAverageSettings gradeAverageFor(String? source) =>
      (source == null ? null : _gradeAverages[source]) ?? _gradeAverage;

  /// The subjects' short names; in the view together, those of every
  /// profile in it, the first profile's where two differ.
  Map<String, String> get subjectShortNames {
    if (!_together) return _subjectShortNames;
    // Merged once for each change of the names, not for every subject on
    // screen: the names are replaced, never changed in place.
    if (!identical(_mergedShortNamesFrom, _shortNamesOf)) {
      _mergedShortNamesFrom = _shortNamesOf;
      _mergedShortNames = Map.unmodifiable({
        for (final names in _shortNamesOf.values.toList().reversed) ...names,
      });
    }
    return _mergedShortNames;
  }

  Map<String, Map<String, String>>? _mergedShortNamesFrom;
  Map<String, String> _mergedShortNames = const {};
  TimetableView get timetableView => _timetableView;
  bool get mergeTimetableLessons => _mergeTimetableLessons;
  bool get showTimetableBreaks => _showTimetableBreaks;
  GradesView get gradesView => _gradesView;
  TodayLayout get todayLayout =>
      _todayLayout ??
      (isParent ? TodayLayout.parentDefaults : TodayLayout.defaults);
  TodayTiles get todayTiles => _todayTiles ?? TodayTiles.defaults;

  /// Whether [tile] shows on Today. The figures go with the summary
  /// block, the lucky number with its own block. The days to the days off
  /// show while the calendar has days off still to come.
  bool showsTodayTile(TodayTile tile) => switch (tile) {
    TodayTile.lucky => todayLayout.shows(TodayBlock.luckyNumber),
    TodayTile.daysOff =>
      todayLayout.shows(TodayBlock.summary) &&
          todayTiles.flagOf(tile) &&
          _hasDaysOffAhead,
    _ => todayLayout.shows(TodayBlock.summary) && todayTiles.flagOf(tile),
  };

  bool get _hasDaysOffAhead {
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    return snapshot.freeDays.any(
      (day) => day.wholeDays && day.from.isAfter(today),
    );
  }

  /// What the last sync brought, until it is seen or dismissed.
  SyncNews? get syncNews => _syncNews;

  /// What syncs brought since all was last seen, for Today's block of
  /// what is new: the open profile's, or the view together's.
  TodayNews? get todayNews => _todayNews;
  TodayNews? _todayNews;

  String? get _todayNewsKey =>
      _together ? togetherId : activeProfile?.id ?? _snapshot?.profile.id;

  /// Keeps what a sync brought, from [before] to [after], among the news.
  Future<void> _recordTodayNews(AppSnapshot before, AppSnapshot after) async {
    final key = _todayNewsKey;
    if (key == null) return;
    final kept =
        _todayNews ??
        await _repository.todayNews(key) ??
        TodayNews(since: before.lastSync);
    final next = kept.add(before, after, clock.now());
    _todayNews = next;
    if (!identical(next, kept)) await _repository.saveTodayNews(key, next);
  }

  /// All that is new is seen: the block of news empties.
  Future<void> markTodayNewsSeen() async {
    final key = _todayNewsKey;
    if (key == null) return;
    final now = clock.now();
    _todayNews = (_todayNews ?? TodayNews(since: now)).seen(now);
    notifyListeners();
    await _repository.saveTodayNews(key, _todayNews!);
  }

  void dismissSyncNews() {
    if (_syncNews == null) return;
    _syncNews = null;
    notifyListeners();
  }

  /// Whether the student marked [item] as done.
  bool isHomeworkDone(SchoolEvent item) {
    final source = item.source;
    if (source == null) return _doneHomework.containsKey(item.id);
    return _doneOf[source]?.containsKey(localId(item.id, source)) ?? false;
  }

  /// The name to show for [subject]: the student's short name if they set one.
  String displaySubject(String subject) =>
      home_widget.displaySubject(subject, subjectShortNames);
  SchoolNotificationSettings get notificationSettings => _notificationSettings;
  bool get autoSyncOnOpen => _autoSyncOnOpen;

  /// Whether the iPhone shows the lesson Live Activity.
  bool get liveActivityOn => _liveActivityOn;

  /// Whether the sidebar of the desktop layout shows only its icons.
  bool get sidebarFolded => _sidebarFolded;

  /// Loads settings and the saved snapshot. It never waits on the network;
  /// [startAutoSync] refreshes the data once the app is on screen.
  Future<void> bootstrap() async {
    _snapshot = await _repository.load();
    _profiles = _repository.profiles;
    await _loadPreferences();
    await loadExcuseSent();
    if (await _repository.loadTogether() && canBeTogether) {
      _together = true;
      await _loadParts(open: _snapshot);
      await _loadProfileSettings();
    }
    _profileNews = await _repository.loadProfileNews();
    _widgetProfileId = await _repository.loadWidgetProfile();
    _onboardingDone = await _repository.loadOnboardingDone();
    if (!_onboardingDone && _signedIn) {
      // In use before the setup existed: it is not shown to them.
      _onboardingDone = true;
      await _repository.saveOnboardingDone();
    }
    await _recordNotifications();
    _updateHomeWidget();
    if (updatesEnabled) unawaited(checkForUpdate());
  }

  /// The sync when the app opens, if automatic sync is on and a Librus
  /// account is signed in. The saved data stays on screen meanwhile.
  Future<void> startAutoSync() async {
    if (!_autoSyncOnOpen) return;
    if (!snapshot.profile.connected) return;
    await sync();
  }

  Future<void> _loadPreferences() async {
    final languageCode = await _repository.loadLocale();
    _locale = languageCode == null ? null : Locale(languageCode);
    _attendanceChartStyle = await _repository.loadAttendanceChartStyle();
    _design = await _repository.loadDesign();
    _useWallpaperColors = await _repository.loadUseWallpaperColors();
    _glassDensity.value = await _repository.loadGlassDensity();
    _glassSolid = await _repository.loadGlassSolid();
    _glassTier =
        GlassTier.values.asNameMap()[await _repository.loadGlassTier()] ??
        GlassTier.full;
    _colorMode = await _repository.loadColorMode();
    await _loadProfileSettings();
    _timetableView = await _repository.loadTimetableView();
    _mergeTimetableLessons = await _repository.loadMergeTimetableLessons();
    _showTimetableBreaks = await _repository.loadShowTimetableBreaks();
    _gradesView = await _repository.loadGradesView();
    _todayLayout = await _repository.loadTodayLayout();
    _todayTiles = await _repository.loadTodayTiles();
    _excuseSignature = await _repository.loadExcuseSignature();
    _autoSyncOnOpen = await _repository.loadAutoSyncOnOpen();
    _liveActivityOn = await _repository.loadLiveActivity();
    _sidebarFolded = await _repository.loadSidebarFolded();
  }

  /// The settings each profile keeps for itself.
  Future<void> _loadProfileSettings() async {
    final newsKey = _todayNewsKey;
    _todayNews = newsKey == null ? null : await _repository.todayNews(newsKey);
    if (notifications != null) {
      _notificationSettings = await notifications!.settingsForProfile(
        activeProfile,
      );
    }
    _gradeAverage = await _repository.loadGradeAverageSettings();
    _subjectShortNames = await _repository.loadSubjectShortNames();
    _doneHomework = await _repository.loadDoneHomework();
    final included = _together ? togetherProfiles : const <SchoolProfile>[];
    _gradeAverages = {
      for (final profile in included)
        profile.id: await _repository.loadGradeAverageSettings(
          profileId: profile.id,
        ),
    };
    _shortNamesOf = {
      for (final profile in included)
        profile.id: await _repository.loadSubjectShortNamesOf(profile.id),
    };
    _doneOf = {
      for (final profile in included)
        profile.id: await _repository.loadDoneHomework(profileId: profile.id),
    };
    // The settings screen shows the first profile's in the view together.
    if (included.isNotEmpty) _gradeAverage = _gradeAverages[included.first.id]!;
  }

  /// Puts every setting back to its default. The account, the school data,
  /// subject short names and home screen widgets stay as they are.
  Future<void> resetSettings() async {
    await _repository.resetPreferences();
    await notifications?.saveSettings(const SchoolNotificationSettings());
    await _loadPreferences();
    notifyListeners();
    // The design and the wallpaper colours are back to theirs.
    _sendWidgetDefaultTheme();
    _updateHomeWidget();
    await configureBackground();
    await _updateReminders();
  }

  Future<void> configureBackground() async {
    try {
      final scheduler = backgroundScheduling;
      if (scheduler == null) return;
      var shouldRun = _autoSyncOnOpen && snapshot.profile.connected;
      if (shouldRun) {
        final service = notifications;
        shouldRun = service != null
            ? await anyProfileNeedsBackgroundCheck(_profiles, service)
            : _notificationSettings.needsBackgroundCheck &&
                  (_profiles.isEmpty ||
                      _profiles.any((profile) => profile.notify));
      }
      await scheduler(shouldRun);
    } on Object {
      // The manual sync button remains usable if scheduling is unavailable.
    }
  }

  /// The profile the widgets show, unless an Android widget has its own:
  /// the one chosen in the settings, or the first.
  String? get widgetProfileId {
    final chosen = _widgetProfileId;
    // Every profile together, while two at least are in it.
    if (chosen == togetherId && canBeTogether) return chosen;
    if (_profiles.any((profile) => profile.id == chosen)) return chosen;
    return _profiles.isEmpty ? null : _profiles.first.id;
  }

  Future<void> setWidgetProfile(String profileId) async {
    _widgetProfileId = profileId;
    notifyListeners();
    _updateHomeWidget();
    await _repository.saveWidgetProfile(profileId);
  }

  /// Writes the widgets' lessons. A change while a write is running is
  /// written right after it, from the state of then, so the last state
  /// always lands last and a burst of changes writes once more, not each.
  void _updateHomeWidget() {
    refreshLiveActivity();
    if (homeWidget == null) return;
    if (_homeWidgetWriting) {
      _homeWidgetAgain = true;
      return;
    }
    unawaited(_writeHomeWidgets());
  }

  Future<void> _writeHomeWidgets() async {
    _homeWidgetWriting = true;
    try {
      do {
        _homeWidgetAgain = false;
        try {
          await _writeHomeWidget();
        } on Object {
          // A widget that cannot be refreshed must not disturb the app.
        }
      } while (_homeWidgetAgain);
    } finally {
      _homeWidgetWriting = false;
    }
  }

  Future<void> _writeHomeWidget() async {
    final widget = homeWidget!;
    if (!isDemo && !snapshot.profile.connected) {
      await widget.clear();
      return;
    }
    final l10n = AppLocalizations(
      _locale ?? PlatformDispatcher.instance.locale,
    );
    final now = clock.now();
    final open = activeProfile;
    if (open == null || _profiles.length < 2) {
      await widget.update(
        buildHomeWidgetPayload(
          snapshot,
          now,
          l10n,
          shortNames: _subjectShortNames,
          average: _gradeAverage,
          doneHomework: _doneHomework.keys.toSet(),
        ),
      );
      return;
    }
    Future<String> lessonsOf(SchoolProfile profile) async =>
        buildHomeWidgetPayload(
          _ownData(profile.id) ??
              await _repository.loadProfileSnapshot(profile.id),
          now,
          l10n,
          shortNames: profile.id == open.id && !_together
              ? _subjectShortNames
              : _shortNamesOf[profile.id] ??
                    await _repository.loadSubjectShortNamesOf(profile.id),
          average: gradeAverageFor(profile.id),
          doneHomework:
              (profile.id == open.id
                      ? _doneHomework
                      : _doneOf[profile.id] ?? const <String, DateTime>{})
                  .keys
                  .toSet(),
        );
    // The lessons of every profile together, for widgets set to show them.
    Future<String>? together;
    Future<String> togetherLessons() => together ??= () async {
      final included = togetherProfiles;
      return buildHomeWidgetPayload(
        mergeSnapshots([
          for (final profile in included)
            (
              profile,
              _ownData(profile.id) ??
                  await _repository.loadProfileSnapshot(profile.id),
            ),
        ]),
        now,
        l10n,
        shortNames: {
          // The first profile's where two differ, as in the app.
          for (final profile in included.reversed)
            ...(_shortNamesOf[profile.id] ??
                await _repository.loadSubjectShortNamesOf(profile.id)),
        },
      );
    }();
    final shown = _profiles.firstWhere(
      (profile) => profile.id == widgetProfileId,
      orElse: () => open,
    );
    await widget.update(
      widgetProfileId == togetherId
          ? await togetherLessons()
          : await lessonsOf(shown),
      profiles: widget.configurableInApp
          ? {
              for (final profile in _profiles)
                profile.id: await lessonsOf(profile),
              if (canBeTogether) togetherId: await togetherLessons(),
            }
          : const {},
    );
  }

  /// The data of the profile [profileId] the app holds: the open profile's,
  /// or in the view together, each of its profiles'.
  AppSnapshot? _ownData(String profileId) => _together
      ? _parts[profileId]
      : profileId == activeProfile?.id
      ? snapshot
      : null;

  /// Reads the data of every profile in the view together. The open one's
  /// is [open] when given, as it holds timetable weeks loaded since.
  Future<void> _loadParts({AppSnapshot? open}) async {
    final openId = activeProfile?.id;
    _parts = {
      for (final profile in togetherProfiles)
        profile.id: open != null && profile.id == openId
            ? open
            : await _repository.loadProfileSnapshot(profile.id),
    };
    _mergeParts();
  }

  /// Shows the parts as one.
  void _mergeParts() {
    _snapshot = mergeSnapshots([
      for (final profile in togetherProfiles)
        if (_parts[profile.id] case final data?) (profile, data),
    ]);
  }

  /// Changes the data of the profile [profileId] in the view together.
  void _changePart(String profileId, AppSnapshot Function(AppSnapshot) change) {
    final part = _parts[profileId];
    if (!_together || part == null) return;
    _parts = {..._parts, profileId: change(part)};
    _mergeParts();
  }

  /// Opens the view of every profile in it at once, with their saved data.
  Future<void> openTogether() async {
    if (_together || !canBeTogether) return;
    _together = true;
    await _loadParts(open: snapshot);
    await _loadProfileSettings();
    _syncNews = null;
    _forgetSentMessages();
    _error = null;
    for (final profile in togetherProfiles) {
      _seeNews(profile.id);
    }
    notifyListeners();
    _updateHomeWidget();
    if (!isDemo) await _repository.saveTogether(true);
    final age = clock.now().difference(snapshot.lastSync);
    if (_autoSyncOnOpen && age >= switchSyncAfter) unawaited(sync());
  }

  /// Leaves the view together, for one profile's.
  void _leaveTogether() {
    if (!_together) return;
    _together = false;
    _parts = const {};
    _errorSource = null;
    if (!isDemo) unawaited(_repository.saveTogether(false));
  }

  Future<void> setSubjectShortName(String subject, String shortName) async {
    if (_together) return _setSubjectShortNameTogether(subject, shortName);
    final names = Map<String, String>.of(_subjectShortNames);
    final trimmed = shortName.trim();
    if (trimmed.isEmpty) {
      names.remove(subject);
    } else {
      names[subject] = trimmed;
    }
    _subjectShortNames = Map.unmodifiable(names);
    notifyListeners();
    // Typing a name changes it with every key; the widget follows once the
    // typing pauses.
    _homeWidgetDebounce?.cancel();
    _homeWidgetDebounce = Timer(
      const Duration(milliseconds: 600),
      _updateHomeWidget,
    );
    await _repository.saveSubjectShortNames(names);
  }

  /// In the view together a short name is every profile's in it.
  Future<void> _setSubjectShortNameTogether(
    String subject,
    String shortName,
  ) async {
    final trimmed = shortName.trim();
    final changed = <String, Map<String, String>>{};
    for (final MapEntry(key: id, value: saved) in _shortNamesOf.entries) {
      final names = Map<String, String>.of(saved);
      if (trimmed.isEmpty) {
        names.remove(subject);
      } else {
        names[subject] = trimmed;
      }
      changed[id] = Map.unmodifiable(names);
    }
    _shortNamesOf = changed;
    if (changed[activeProfile?.id] case final open?) _subjectShortNames = open;
    notifyListeners();
    _homeWidgetDebounce?.cancel();
    _homeWidgetDebounce = Timer(
      const Duration(milliseconds: 600),
      _updateHomeWidget,
    );
    for (final MapEntry(key: id, value: names) in changed.entries) {
      await _repository.saveSubjectShortNames(names, profileId: id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.cancelUpdateDownload();
    _homeWidgetDebounce?.cancel();
    _liveActivityTimer?.cancel();
    _glassDensity.dispose();
    super.dispose();
  }

  Future<void> _recordNotifications() async {
    if (_together) {
      for (final MapEntry(key: id, value: data) in _parts.entries) {
        await _notify(data, profileOf(id));
      }
    } else {
      await _notify(snapshot, activeProfile);
    }
    // Scheduling takes a round trip per reminder, so it never holds the app
    // opening or a sync.
    unawaited(_updateReminders());
  }

  /// Notifies of what is new in [data] of [profile]; a profile with
  /// notifications off only marks it as seen.
  Future<void> _notify(AppSnapshot data, SchoolProfile? profile) async {
    try {
      await notifications?.processSnapshot(
        data,
        profile: profile,
        name: _notificationName(profile),
        quiet: profile != null && !profile.notify,
      );
    } on Object {
      // Notifications cannot turn a successful Librus sync into an error.
    }
  }

  /// With more than one profile, notifications start with its name.
  String? _notificationName(SchoolProfile? profile) =>
      profile == null ? null : notificationName(profile, _profiles);

  /// Opens what a tapped notification is about: its profile, then its page.
  Future<void> openNotification(NotificationTarget target) async {
    final profileId = target.profileId;
    // In the view together, a profile in it is already on screen.
    if (profileId != null &&
        profileId != activeProfile?.id &&
        !(_together && _isTogether(profileId)) &&
        _profiles.any((profile) => profile.id == profileId)) {
      await switchProfile(profileId);
    } else {
      await refreshProfiles();
    }
    selectTab(target.category.tabIndex);
  }

  /// Inspects whether the OS currently allows notifications without prompting.
  Future<bool?> checkNotificationPermission() async =>
      await notifications?.checkPermission();

  Future<bool> requestNotificationPermissionIfEnabled() async {
    // During the first setup its notifications step asks, saying why.
    if (!_onboardingDone) return true;
    return askNotificationPermission();
  }

  /// Asks the system for the notification permission when notifications
  /// are on: the setup's notifications step, and every change that turns
  /// one on. True when allowed, or when nothing needs it.
  Future<bool> askNotificationPermission() async {
    if (!_notificationSettings.needsBackgroundCheck ||
        !snapshot.profile.connected) {
      return true;
    }
    return await notifications?.requestPermission() ?? true;
  }

  // The notification setters return what the system answered when they had
  // to ask for the permission: false when it refused, true when it allowed
  // it or nothing needs it. null means nothing was asked, as when turning
  // something off.
  Future<bool?> setNotificationsEnabled(bool enabled) async {
    if (!enabled) {
      for (final profile in profiles) {
        await notifications?.cancelParentSchedules(profile);
      }
    }
    _notificationSettings = _notificationSettings.copyWith(enabled: enabled);
    notifyListeners();
    await notifications?.saveSettings(_notificationSettings);
    await configureBackground();
    await _updateReminders();
    return enabled ? requestNotificationPermissionIfEnabled() : null;
  }

  /// Every kind of notification on, and the reminders as they come; for a
  /// parent, what a parent hears of.
  Future<bool?> useAllNotifications() async {
    _notificationSettings = isParent
        ? SchoolNotificationSettings.parentDefaults
        : const SchoolNotificationSettings();
    notifyListeners();
    await notifications?.saveSettings(_notificationSettings);
    await configureBackground();
    await _updateReminders();
    return requestNotificationPermissionIfEnabled();
  }

  Future<bool?> setNotificationCategoryEnabled(
    SchoolNotificationCategory category,
    bool enabled,
  ) async {
    _notificationSettings = _notificationSettings.copyWith(
      category: category,
      categoryEnabled: enabled,
    );
    notifyListeners();
    await notifications?.saveSettings(_notificationSettings);
    await configureBackground();
    return enabled ? requestNotificationPermissionIfEnabled() : null;
  }

  /// Limits the attendance and timetable notifications to these kinds.
  Future<bool?> setNotificationKinds({
    Set<AttendanceKind>? attendance,
    Set<TimetableChange>? timetable,
  }) async {
    final before = _notificationSettings;
    _notificationSettings = before.copyWith(
      attendanceKinds: attendance,
      timetableChanges: timetable,
    );
    notifyListeners();
    await notifications?.saveSettings(_notificationSettings);
    await configureBackground();
    // Choosing a kind can be what turns notifications back on.
    final gained = SchoolNotificationCategory.values.any(
      (category) =>
          _notificationSettings.allows(category) && !before.allows(category),
    );
    return gained ? requestNotificationPermissionIfEnabled() : null;
  }

  /// Changes when tests are reminded of and schedules the reminders again
  /// right away.
  Future<bool?> setTestReminders(TestReminderSettings reminders) async {
    if (_notificationSettings.reminders == reminders) return null;
    _notificationSettings = _notificationSettings.copyWith(
      reminders: reminders,
    );
    notifyListeners();
    await notifications?.saveSettings(_notificationSettings);
    await configureBackground();
    await _updateReminders();
    return reminders.any ? requestNotificationPermissionIfEnabled() : null;
  }

  /// Schedules the test reminders of every profile with notifications on,
  /// as one list.
  Future<void> _updateReminders() async {
    final service = notifications;
    if (service == null) return;
    try {
      final open = activeProfile;
      final sources = <ReminderSource>[];
      if (open == null) {
        sources.add(ReminderSource(snapshot));
      } else {
        for (final profile in _profiles) {
          if (!profile.notify) continue;
          sources.add(
            ReminderSource(
              _ownData(profile.id) ??
                  await _repository.loadProfileSnapshot(profile.id),
              profile: profile,
              name: _notificationName(profile),
            ),
          );
        }
      }
      await service.updateAllReminders(sources);
    } on Object {
      // Reminders are best effort.
    }
  }

  Future<void> setAutoSyncOnOpen(bool enabled) async {
    if (_autoSyncOnOpen == enabled) return;
    _autoSyncOnOpen = enabled;
    notifyListeners();
    await _repository.saveAutoSyncOnOpen(enabled);
    await configureBackground();
  }

  Future<void> setLiveActivity(bool enabled) async {
    if (_liveActivityOn == enabled) return;
    _liveActivityOn = enabled;
    notifyListeners();
    refreshLiveActivity();
    await _repository.saveLiveActivity(enabled);
  }

  /// Shows the lesson of now on the Live Activity, or ends it, and comes
  /// back when the lesson or break ends. iOS starts an activity only while
  /// the app is on screen, so the app calls this again when it comes back.
  void refreshLiveActivity() {
    final bridge = liveActivity;
    if (bridge == null || !bridge.supported || _disposed) return;
    _liveActivityTimer?.cancel();
    _liveActivityTimer = null;
    final data = _snapshot;
    if (data == null) return;
    final now = clock.now();
    final on = _liveActivityOn && (isDemo || data.profile.connected);
    final l10n = AppLocalizations(
      _locale ?? PlatformDispatcher.instance.locale,
    );
    final state = on
        ? buildLiveLessonState(data, now, l10n, shortNames: _subjectShortNames)
        : null;
    final schedule = on && bridge.android
        ? buildLiveLessonSchedule(
            data,
            now,
            l10n,
            shortNames: _subjectShortNames,
          )
        : const <LiveLessonState>[];
    unawaited(
      bridge
          .show(state, profile: activeProfile?.id ?? '', schedule: schedule)
          .catchError((Object _) => false),
    );
    if (!_liveActivityOn) return;
    // At the end of the lesson or break, or to see whether the day's
    // first lesson is near.
    final wait = state == null
        ? const Duration(minutes: 15)
        : state.to.difference(now) + const Duration(seconds: 1);
    _liveActivityTimer = Timer(
      wait < const Duration(seconds: 1) ? const Duration(seconds: 1) : wait,
      refreshLiveActivity,
    );
  }

  Future<void> setSidebarFolded(bool folded) async {
    if (_sidebarFolded == folded) return;
    _sidebarFolded = folded;
    notifyListeners();
    await _repository.saveSidebarFolded(folded);
  }

  Future<void> checkForUpdate() async {
    // An update downloaded before is installed, or not wanted, by now.
    unawaited(_repository.clearUpdateDownloads());
    _askSelfUpdate();
    final dismissedVersion = await _repository.loadDismissedUpdateVersion();
    if (dismissedVersion == AppBuildInfo.version) return;
    final latest = await _repository.fetchLatestReleaseVersion();
    if (latest == null || _disposed) return;
    _latestVersion = latest;
    _updateAvailable = isNewerVersion(latest, AppBuildInfo.version);
    notifyListeners();
  }

  /// Asks for the latest release even if its banner was dismissed. Returns
  /// its version, or null when it could not be found out.
  Future<String?> checkForUpdateNow() async {
    _askSelfUpdate();
    final latest = await _repository.fetchLatestReleaseVersion();
    if (latest == null || _disposed) return null;
    _latestVersion = latest;
    _updateAvailable = isNewerVersion(latest, AppBuildInfo.version);
    notifyListeners();
    return latest;
  }

  Future<void> dismissUpdate() async {
    _updateAvailable = false;
    notifyListeners();
    await _repository.dismissUpdatesForVersion(AppBuildInfo.version);
  }

  /// Asks the phone once whether the app installs releases itself. The
  /// check for a version does not wait for it: the answer comes long
  /// before anyone taps the banner.
  void _askSelfUpdate() {
    if (_selfUpdateAsked) return;
    _selfUpdateAsked = true;
    unawaited(
      AppUpdater.supported().then((supported) {
        if (_disposed || supported == _selfUpdate) return;
        _selfUpdate = supported;
        notifyListeners();
      }),
    );
  }

  /// Downloads the latest release and opens the system installer on it,
  /// which asks before it updates the app.
  Future<void> installUpdate() async {
    final tag = _latestVersion;
    if (tag == null || !_selfUpdate) return;
    if (_updateStage == UpdateStage.downloading) return;
    _updateStage = UpdateStage.downloading;
    _updateProgress = null;
    _updateCancelled = false;
    notifyListeners();
    final file = await _repository.downloadUpdate(
      tag,
      arm64: AppUpdater.arm64,
      onProgress: _onUpdateProgress,
    );
    if (_disposed) return;
    if (file != null && !_updateCancelled) await _untilShown();
    if (_disposed) return;
    final opened =
        !_updateCancelled &&
        file != null &&
        await AppUpdater.install(file.path);
    if (_disposed) return;
    _updateStage = opened || _updateCancelled
        ? UpdateStage.idle
        : UpdateStage.failed;
    _updateProgress = null;
    notifyListeners();
  }

  /// Android opens the installer only over the app on screen. A download
  /// that ends while the app is away waits for it to come back.
  static Future<void> _untilShown() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) return;
    final shown = Completer<void>();
    final listener = AppLifecycleListener(
      onResume: () {
        if (!shown.isCompleted) shown.complete();
      },
    );
    await shown.future;
    listener.dispose();
  }

  void _onUpdateProgress(int received, int total) {
    if (_disposed || _updateCancelled || total <= 0) return;
    final progress = (received / total).clamp(0.0, 1.0);
    // A rebuild for every whole percent, not for every piece of the file.
    if (_updateProgress case final shown?
        when (shown * 100).floor() == (progress * 100).floor()) {
      return;
    }
    _updateProgress = progress;
    notifyListeners();
  }

  /// Stops the update downloading; the banner says it is available again.
  void cancelUpdate() {
    if (_updateStage != UpdateStage.downloading) return;
    _updateCancelled = true;
    _repository.cancelUpdateDownload();
  }

  /// For the debug menu: [category]'s notification, as it would come.
  Future<void> showSampleNotification(SchoolNotificationCategory category) =>
      notifications?.showSample(category) ?? Future.value();

  /// For the debug menu: the test reminders the phone holds.
  Future<List<String>> scheduledReminders() async =>
      await notifications?.scheduledReminders() ?? const [];

  /// For the debug menu: the background check, run now. Gives how many
  /// profiles it fetched.
  Future<int> checkInBackgroundNow() async {
    final service = notifications;
    if (service == null || isDemo) return 0;
    final checked = await checkProfilesInBackground(
      _repository,
      service,
      null,
      homeWidget: homeWidget,
      liveActivity: liveActivity,
      source: 'manual',
    );
    await refreshProfiles();
    return checked;
  }

  /// For the debug menu: non-sensitive metadata of the latest background run.
  Future<BackgroundCheckRecord?> loadLastBackgroundCheck() =>
      BackgroundCheckRecord.load();

  /// For the debug menu: when each profile last synced, in the profiles'
  /// order.
  Future<List<DateTime>> profileSyncTimes() async => [
    for (final profile in _profiles)
      (await _repository.loadProfileSnapshot(profile.id)).lastSync,
  ];

  /// For the debug menu: the logo event, by name, to show at every launch,
  /// or none.
  Future<void> saveLogoChoice(String? event) =>
      _repository.saveBrandEventOverride(event);

  /// For the debug menu: the home screen widgets drawn again.
  void refreshHomeWidget() => _updateHomeWidget();

  /// What the screens show for [error], noted for the debug menu too.
  AppError _failed(Object error, StackTrace stack, String doing) {
    Diagnostics.instance.recordError(error, stack, source: doing);
    return AppError.from(error);
  }

  /// Who the profile [profileId], or the open one, can write to.
  Future<List<MessageRecipient>> fetchMessageRecipients({
    String? profileId,
  }) async {
    _error = null;
    try {
      return await _repository.fetchMessageRecipients(profileId: profileId);
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'recipients');
      notifyListeners();
      rethrow;
    }
  }

  /// Sends a message from the profile [from], or the open one; it shows in
  /// the Sent folder at once.
  Future<void> sendMessage({
    required List<MessageRecipient> recipients,
    required String subject,
    required String body,
    String? from,
  }) async {
    _error = null;
    final profileId = snapshot.profile.id;
    try {
      final message = await _repository.sendMessage(
        recipients: recipients,
        subject: subject,
        body: body,
        profileId: from,
      );
      if (_together && from != null) {
        _changePart(from, (data) => data.withSent(message));
        notifyListeners();
      } else if (snapshot.profile.id == profileId) {
        _snapshot = snapshot.withSent(message);
        notifyListeners();
      }
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'send');
      notifyListeners();
      rethrow;
    }
  }

  /// A Sent folder loaded this recently is not loaded again on its own.
  static const sentMessagesPause = Duration(minutes: 2);

  /// Loads the Sent folder, which a sync leaves out. Without [force] it is
  /// not loaded again within [sentMessagesPause].
  Future<void> refreshSentMessages({bool force = false}) async {
    if (_loadingSentMessages) return;
    if (!isDemo && !snapshot.profile.connected) return;
    final loadedAt = _sentMessagesLoadedAt;
    if (!force &&
        loadedAt != null &&
        clock.now().difference(loadedAt) < sentMessagesPause) {
      return;
    }
    final profileId = snapshot.profile.id;
    _loadingSentMessages = true;
    _sentMessagesError = null;
    notifyListeners();
    try {
      if (_together) {
        for (final id in [..._parts.keys]) {
          final sent = await _repository.fetchSentMessages(profileId: id);
          if (snapshot.profile.id != profileId) break;
          _changePart(id, (data) => data.copyWith(sentMessages: sent));
        }
        if (snapshot.profile.id == profileId) {
          _sentMessagesLoadedAt = clock.now();
        }
        return;
      }
      final sent = await _repository.fetchSentMessages();
      if (snapshot.profile.id == profileId) {
        _snapshot = snapshot.copyWith(sentMessages: sent);
        _sentMessagesLoadedAt = clock.now();
      }
    } on Object catch (error, stack) {
      if (snapshot.profile.id == profileId) {
        _sentMessagesError = _failed(error, stack, 'sent messages');
      }
    } finally {
      _loadingSentMessages = false;
      notifyListeners();
    }
  }

  /// Another account, or none: its Sent folder is loaded afresh.
  void _forgetSentMessages() {
    _sentMessagesLoadedAt = null;
    _sentMessagesError = null;
  }

  Future<SchoolMessageContent> fetchMessageContent(
    SchoolMessage message,
  ) async {
    _error = null;
    final source = message.source;
    if (source != null) return _fetchMessageContentOf(source, message);
    final scope = (_syncKey, snapshot.profile.id);
    final profileId = activeProfile?.id;
    try {
      final content = await _repository.fetchMessageContent(
        message,
        profileId: profileId,
      );
      if ((_syncKey, snapshot.profile.id) == scope) {
        _snapshot = snapshot.withOpened(message, content);
        notifyListeners();
      }
      return content;
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'message');
      notifyListeners();
      rethrow;
    }
  }

  /// Opens [message] of the view together from its own profile [source].
  /// The content keeps the id of the view together, as its attachments
  /// come from that profile too.
  Future<SchoolMessageContent> _fetchMessageContentOf(
    String source,
    SchoolMessage message,
  ) async {
    final own = message.withSource(null, id: localId(message.id, source));
    try {
      final content = await _repository.fetchMessageContent(
        own,
        profileId: source,
      );
      _changePart(source, (data) => data.withOpened(own, content));
      if (!_together && activeProfile?.id == source) {
        _snapshot = snapshot.withOpened(own, content);
      }
      notifyListeners();
      return SchoolMessageContent(
        id: message.id,
        sender: content.sender,
        subject: content.subject,
        body: content.body,
        receivedAt: content.receivedAt,
        attachments: content.attachments,
        recipients: content.recipients,
      );
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'message');
      _errorSource = source;
      notifyListeners();
      rethrow;
    }
  }

  /// Marks one message read in Librus, which happens when it is fetched.
  Future<void> markMessageRead(SchoolMessage message) async {
    if (!message.unread) return;
    await fetchMessageContent(message);
  }

  Future<void> markMessagesRead(Iterable<SchoolMessage> messages) async {
    if (_markingMessagesRead || _deletingMessages || syncing) return;
    final scope = (_syncKey, snapshot.profile.id);
    final unread = messages.where((m) => !m.sent && m.unread).toList();
    _markingMessagesRead = true;
    _error = null;
    notifyListeners();
    Object? firstError;
    try {
      for (final message in unread) {
        if ((_syncKey, snapshot.profile.id) != scope) break;
        try {
          // GetMessage marks the message as read in Librus, just as opening it.
          await fetchMessageContent(message);
        } on Object catch (error) {
          firstError ??= error;
        }
      }
      if (firstError != null) {
        // Each failure is already in the diagnostics, from opening it.
        _error = AppError.from(firstError);
        throw firstError;
      }
    } finally {
      _markingMessagesRead = false;
      notifyListeners();
    }
  }

  /// Each message retains its own profile identity in the combined inbox.
  /// Failed deletions stay visible; an ambiguous mutation is never retried.
  Future<void> deleteMessages(Iterable<SchoolMessage> messages) async {
    if (_deletingMessages || _markingMessagesRead || syncing) return;
    final scope = (_syncKey, snapshot.profile.id);
    final profileId = activeProfile?.id;
    final pending = messages.toList();
    _deletingMessages = true;
    _error = null;
    notifyListeners();
    Object? firstError;
    try {
      for (final message in pending) {
        if ((_syncKey, snapshot.profile.id) != scope) break;
        final source = message.source;
        final own = source == null
            ? message
            : message.withSource(null, id: localId(message.id, source));
        try {
          await _repository.deleteMessage(own, profileId: source ?? profileId);
          if (source != null) {
            _changePart(source, (data) => data.withoutMessage(own));
            if (!_together && activeProfile?.id == source) {
              _snapshot = snapshot.withoutMessage(own);
            }
          } else if ((_syncKey, snapshot.profile.id) == scope) {
            _snapshot = snapshot.withoutMessage(own);
          }
          notifyListeners();
        } on Object catch (error, stack) {
          firstError ??= error;
          _error = _failed(error, stack, 'deleteMessage');
        }
      }
      if (firstError != null) throw firstError;
    } finally {
      _deletingMessages = false;
      notifyListeners();
    }
  }

  Future<Uri> fetchMessageAttachmentUrl({
    required String messageId,
    required String attachmentId,
  }) {
    final source = _together ? sourceOfId(messageId, _parts.keys) : null;
    return _repository.fetchMessageAttachmentUrl(
      messageId: localId(messageId, source),
      attachmentId: attachmentId,
      profileId: source,
    );
  }

  Future<List<Lesson>> fetchTimetableWeek(DateTime day) async {
    _error = null;
    if (_together) return _fetchTimetableWeekTogether(day);
    final scope = (_syncKey, snapshot.profile.id);
    try {
      final lessons = await _repository.fetchTimetableWeek(day);
      // Another profile opened meanwhile: the week is not its own.
      if ((_syncKey, snapshot.profile.id) != scope) return lessons;
      _snapshot = snapshot.copyWith(
        lessons: _withWeek(snapshot.lessons, lessons, day),
      );
      notifyListeners();
      _updateHomeWidget();
      return lessons;
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'timetable');
      notifyListeners();
      rethrow;
    }
  }

  /// The week of [day] of every profile in the view together. A profile
  /// that cannot load it leaves the others'; only when none can, it fails.
  Future<List<Lesson>> _fetchTimetableWeekTogether(DateTime day) async {
    final week = <Lesson>[];
    (String, Object, StackTrace)? failed;
    var loaded = 0;
    for (final id in [..._parts.keys]) {
      try {
        final lessons = await _repository.fetchTimetableWeek(
          day,
          profileId: id,
        );
        loaded++;
        _changePart(
          id,
          (data) =>
              data.copyWith(lessons: _withWeek(data.lessons, lessons, day)),
        );
        week.addAll([
          for (final lesson in lessons)
            lesson.withSource(id, id: sourcedId(id, lesson.id)),
        ]);
      } on Object catch (error, stack) {
        failed ??= (id, error, stack);
      }
    }
    if (failed case (final id, final error, final stack)) {
      _error = _failed(error, stack, 'timetable');
      _errorSource = id;
    }
    notifyListeners();
    _updateHomeWidget();
    if (loaded == 0 && failed != null) throw failed.$2;
    return week..sort((a, b) => a.start.compareTo(b.start));
  }

  /// [lessons] with the week of [day] in place of what they had for it.
  static List<Lesson> _withWeek(
    List<Lesson> lessons,
    List<Lesson> week,
    DateTime day,
  ) {
    // Calendar days: a week the clocks change in is not 7 × 24 hours.
    final weekStart = DateTime(
      day.year,
      day.month,
      day.day - (day.weekday - 1),
    );
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 7,
    );
    return lessons
        .where(
          (lesson) =>
              lesson.start.isBefore(weekStart) ||
              !lesson.start.isBefore(weekEnd),
        )
        .followedBy(week)
        .toList(growable: false)
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    notifyListeners();
    _updateHomeWidget();
    await _repository.saveLocale(locale?.languageCode);
    unawaited(_updateReminders());
  }

  Future<void> setAttendanceChartStyle(AttendanceChartStyle style) async {
    if (_attendanceChartStyle == style) return;
    _attendanceChartStyle = style;
    notifyListeners();
    await _repository.saveAttendanceChartStyle(style);
  }

  Future<void> setColorMode(AppColorMode mode) async {
    if (_colorMode == mode) return;
    _colorMode = mode;
    notifyListeners();
    await _repository.saveColorMode(mode);
  }

  Future<void> setTimetableView(TimetableView view) async {
    if (_timetableView == view) return;
    _timetableView = view;
    notifyListeners();
    await _repository.saveTimetableView(view);
  }

  Future<void> setMergeTimetableLessons(bool enabled) async {
    if (_mergeTimetableLessons == enabled) return;
    _mergeTimetableLessons = enabled;
    notifyListeners();
    await _repository.saveMergeTimetableLessons(enabled);
  }

  Future<void> setShowTimetableBreaks(bool enabled) async {
    if (_showTimetableBreaks == enabled) return;
    _showTimetableBreaks = enabled;
    notifyListeners();
    await _repository.saveShowTimetableBreaks(enabled);
  }

  Future<void> setGradesView(GradesView view) async {
    if (_gradesView == view) return;
    _gradesView = view;
    notifyListeners();
    await _repository.saveGradesView(view);
  }

  /// Marks [item] as done, or not. Done work is no longer reminded of.
  Future<void> setHomeworkDone(SchoolEvent item, bool done) async {
    if (!canUseStudentToolsFor(item.source)) return;
    if (isHomeworkDone(item) == done) return;
    final source = item.source;
    if (source != null) {
      final id = localId(item.id, source);
      final marks = {
        for (final entry in (_doneOf[source] ?? const {}).entries)
          if (entry.key != id) entry.key: entry.value,
        if (done) id: item.date,
      };
      _doneOf = {..._doneOf, source: marks};
      if (source == activeProfile?.id) _doneHomework = marks;
      notifyListeners();
      await _repository.saveDoneHomework(marks, profileId: source);
      await _updateReminders();
      return;
    }
    _doneHomework = {
      for (final entry in _doneHomework.entries)
        if (entry.key != item.id) entry.key: entry.value,
      if (done) item.id: item.date,
    };
    notifyListeners();
    await _repository.saveDoneHomework(_doneHomework);
    await _updateReminders();
  }

  /// The excuse notes sent of each profile, newest first.
  final _absenceHistory = <String, List<AbsenceRequest>>{};
  String _excuseSignature = '';

  /// The parent's name under an excuse note.
  String get excuseSignature => _excuseSignature;

  Future<void> setExcuseSignature(String signature) async {
    _excuseSignature = signature;
    await _repository.saveExcuseSignature(signature);
  }

  /// The profile [record] belongs to, and its id there.
  (String, String)? _excuseKey(AttendanceRecord record) {
    final profileId = record.source ?? activeProfile?.id;
    if (profileId == null) return null;
    return (profileId, localId(record.id, record.source));
  }

  /// Loads the excuse notes of every profile, once.
  Future<void> loadExcuseSent() async {
    for (final profile in _profiles) {
      if (_absenceHistory.containsKey(profile.id)) continue;
      _absenceHistory[profile.id] = await _repository.absenceRequests(
        profile.id,
      );
    }
    notifyListeners();
  }

  /// Asks Librus, for the debug menu, which names a note's dates go by.
  Future<List<String>> probeLibrusFields() => _repository.probeLibrusFields();

  /// Asks Librus once, for the debug menu, what an excuse note needs.
  Future<List<String>> probeLibrusSend() => _repository.probeLibrusSend();

  /// The excuse notes the diary's own module keeps for [profileId].
  Future<List<SchoolJustification>> schoolJustifications(String profileId) =>
      _repository.fetchJustifications(profileId: profileId);

  /// How Librus answers [endpoints] for the open profile, for the debug menu.
  Future<List<String>> probeLibrus(List<String> endpoints) =>
      _repository.probeLibrus(endpoints);

  /// The excuse notes of the profile [profileId] kept so far, newest first.
  List<AbsenceRequest> absenceHistoryOf(String? profileId) =>
      _absenceHistory[profileId] ?? const [];

  /// When [record] was excused in a note, if it was: sent, or not sure
  /// whether it went.
  DateTime? excuseSentAt(AttendanceRecord record) {
    final key = _excuseKey(record);
    if (key == null) return null;
    for (final request in _absenceHistory[key.$1] ?? const <AbsenceRequest>[]) {
      if (request.recordIds.contains(key.$2)) return request.at;
    }
    return null;
  }

  /// Keeps the note [requestId] about [records] in each profile's history:
  /// [sent], or not sure yet. A planned absence has no records yet: it goes
  /// to [profileId], by default the open profile.
  Future<void> recordExcuse(
    String requestId,
    Iterable<AttendanceRecord> records, {
    required String subject,
    required String body,
    required String recipient,
    required bool sent,
    String? profileId,
    List<DateTime> days = const [],
    List<String> reasons = const [],
    bool planned = false,
  }) async {
    final ids = <String, List<String>>{};
    for (final record in records) {
      final key = _excuseKey(record);
      if (key != null) (ids[key.$1] ??= []).add(key.$2);
    }
    final target = profileId ?? activeProfile?.id;
    if (ids.isEmpty && target != null) ids[target] = [];
    final at = clock.now();
    for (final MapEntry(key: id, value: recordIds) in ids.entries) {
      await _repository.recordAbsenceRequest(
        AbsenceRequest(
          id: '$id-$requestId',
          profileId: id,
          messageId: '',
          at: at,
          subject: subject,
          body: body,
          recipient: recipient,
          recordIds: recordIds,
          state: sent
              ? AbsenceRequestState.sent
              : AbsenceRequestState.uncertain,
          days: days,
          reasons: reasons,
          planned: planned,
        ),
      );
      _absenceHistory[id] = await _repository.absenceRequests(id);
    }
    notifyListeners();
  }

  Future<void> setTodayLayout(TodayLayout layout) async {
    if (_todayLayout == layout) return;
    _todayLayout = layout;
    notifyListeners();
    await _repository.saveTodayLayout(layout);
  }

  Future<void> setTodayTiles(TodayTiles tiles) async {
    if (_todayTiles == tiles) return;
    _todayTiles = tiles;
    notifyListeners();
    await _repository.saveTodayTiles(tiles);
  }

  Future<void> removeTodayTile(TodayTile tile) async {
    if (tile == TodayTile.lucky) {
      await setTodayLayout(
        todayLayout.withVisible(TodayBlock.luckyNumber, false),
      );
    } else {
      await setTodayTiles(todayTiles.withVisible(tile, false));
    }
    // With no tile left, their place goes too: a tile put back brings it.
    if (!TodayTile.values.any(showsTodayTile) &&
        todayLayout.shows(TodayBlock.summary)) {
      await setTodayLayout(todayLayout.withVisible(TodayBlock.summary, false));
    }
  }

  /// [tile] back on Today, last in the grid.
  Future<void> addTodayTile(TodayTile tile) async {
    var tiles = todayTiles.appended(tile, showsTodayTile);
    var layout = todayLayout;
    if (tile == TodayTile.lucky) {
      layout =
          layout.blocks.any((entry) => entry.block == TodayBlock.luckyNumber)
          ? layout.withVisible(TodayBlock.luckyNumber, true)
          : TodayLayout(
              List.unmodifiable([
                ...layout.blocks,
                (block: TodayBlock.luckyNumber, visible: true),
              ]),
            );
    } else if (!layout.shows(TodayBlock.summary)) {
      // The figures were all off: only this one comes back.
      for (final other in TodayTile.values) {
        if (other != TodayTile.lucky) {
          tiles = tiles.withVisible(other, other == tile);
        }
      }
      layout = layout.withVisible(TodayBlock.summary, true);
    } else {
      tiles = tiles.withVisible(tile, true);
    }
    await setTodayTiles(tiles);
    await setTodayLayout(layout);
  }

  /// The shown tiles on the places of [grid].
  Future<void> arrangeTodayTiles(List<TilePlace<TodayTile>> grid) =>
      setTodayTiles(todayTiles.arranged(grid));

  /// With large text, where every tile has a row: the shown tiles in
  /// [order].
  Future<void> reorderTodayTiles(List<TodayTile> order) =>
      setTodayTiles(todayTiles.reordered(order, showsTodayTile));

  /// [tile] in [size]; the tiles it grows over make room.
  Future<void> resizeTodayTile(TodayTile tile, TileSize size) =>
      setTodayTiles(todayTiles.resized(tile, size, shows: showsTodayTile));

  Future<void> removeTodayBlock(TodayBlock block) =>
      setTodayLayout(todayLayout.withVisible(block, false));

  /// [block] back on Today, last.
  Future<void> addTodayBlock(TodayBlock block) =>
      setTodayLayout(todayLayout.moved(block).withVisible(block, true));

  Future<void> moveTodayBlock(TodayBlock block, {TodayBlock? before}) =>
      setTodayLayout(todayLayout.moved(block, before: before));

  /// The settings of the grade average; in the view together, of every
  /// profile in it.
  Future<void> setGradeAverageSettings(GradeAverageSettings settings) async {
    if (_together) {
      if (_gradeAverages.values.every((saved) => saved == settings)) return;
      _gradeAverage = settings;
      _gradeAverages = {for (final id in _gradeAverages.keys) id: settings};
      notifyListeners();
      for (final id in _gradeAverages.keys) {
        await _repository.saveGradeAverageSettings(settings, profileId: id);
      }
      return;
    }
    if (_gradeAverage == settings) return;
    _gradeAverage = settings;
    notifyListeners();
    await _repository.saveGradeAverageSettings(settings);
  }

  Future<void> setDesign(AppDesign design) async {
    if (_design == design) return;
    _design = design;
    notifyListeners();
    _sendWidgetDefaultTheme();
    await _repository.saveDesign(design);
  }

  /// Sets how tinted the glass is. While the finger is still on the
  /// slider, [keep] is false and nothing is written yet.
  Future<void> setGlassDensity(double density, {bool keep = true}) async {
    _glassDensity.value = density.clamp(0.0, 1.0);
    if (keep) await _repository.saveGlassDensity(_glassDensity.value);
  }

  Future<void> setGlassTier(GlassTier tier) async {
    if (_glassTier == tier) return;
    _glassTier = tier;
    notifyListeners();
    await _repository.saveGlassTier(tier.name);
  }

  Future<void> setGlassSolid(bool solid) async {
    if (_glassSolid == solid) return;
    _glassSolid = solid;
    notifyListeners();
    await _repository.saveGlassSolid(solid);
  }

  Future<void> setUseWallpaperColors(bool enabled) async {
    if (_useWallpaperColors == enabled) return;
    _useWallpaperColors = enabled;
    notifyListeners();
    _sendWidgetDefaultTheme();
    await _repository.saveUseWallpaperColors(enabled);
  }

  /// The theme of a home screen widget nobody has set up: the wallpaper's
  /// colours while the Expressive design takes them, so the widget matches
  /// the app, and the brand colour otherwise.
  HomeWidgetTheme get widgetDefaultTheme =>
      _design == AppDesign.expressive && themeWallpaperColors != null
      ? HomeWidgetTheme.system
      : HomeWidgetTheme.brand;

  HomeWidgetTheme? _sentWidgetTheme;

  void _sendWidgetDefaultTheme() {
    final widget = homeWidget;
    final theme = widgetDefaultTheme;
    if (widget == null || theme == _sentWidgetTheme) return;
    _sentWidgetTheme = theme;
    unawaited(
      widget.setDefaultTheme(theme).catchError((Object _) {
        // A widget that cannot be told must not disturb the app.
      }),
    );
  }

  /// Asks the phone for the wallpaper's colours: as the app starts, before
  /// its first frame, and when it comes back, as the wallpaper may have
  /// changed meanwhile.
  Future<void> refreshWallpaperColors() async {
    final colors = await WallpaperColors.load();
    if (colors != _wallpaperColors) {
      _wallpaperColors = colors;
      notifyListeners();
    }
    // Only once the colours are known, so a widget is not drawn in the
    // brand colour for a moment at every start.
    _sendWidgetDefaultTheme();
  }

  void selectTab(int value) {
    if (_tabIndex == value) return;
    _tabIndex = value;
    notifyListeners();
  }

  DateTime? _timetableDay;

  /// Opens the timetable at [day], wherever it was left, as a tap on the
  /// lesson on Today does.
  void openTimetableDay(DateTime day) {
    _timetableDay = DateTime(day.year, day.month, day.day);
    _tabIndex = 1;
    notifyListeners();
  }

  /// The day the timetable was asked to open at, once: the timetable takes
  /// it as it draws.
  DateTime? takeTimetableDay() {
    final day = _timetableDay;
    _timetableDay = null;
    return day;
  }

  /// Data this old opens with a sync when the user switches to its profile
  /// and automatic sync is on.
  static const switchSyncAfter = Duration(minutes: 20);

  /// Opens the profile [profileId] at once with its saved data and its own
  /// settings. A sync of the profile left behind goes on and saves its data.
  Future<void> switchProfile(String profileId) async {
    if (!_together && activeProfile?.id == profileId) return;
    _leaveTogether();
    _snapshot = await _repository.switchProfile(profileId);
    _profiles = _repository.profiles;
    await _loadProfileSettings();
    _syncNews = null;
    _forgetSentMessages();
    _error = null;
    _seeNews(profileId);
    notifyListeners();
    _updateHomeWidget();
    unawaited(_updateReminders());
    final age = clock.now().difference(snapshot.lastSync);
    if (_autoSyncOnOpen && age >= switchSyncAfter) unawaited(sync());
  }

  void _seeNews(String profileId) {
    if (!_profileNews.contains(profileId)) return;
    _profileNews = {..._profileNews}..remove(profileId);
    unawaited(_repository.setProfileNews(profileId, false));
  }

  /// Reads the profiles, their news, and any fresher snapshots saved by the
  /// background check while the app was away.
  Future<void> refreshProfiles() async {
    if (isDemo) return;
    final profiles = await _repository.loadProfiles(reload: true);
    final news = await _repository.loadProfileNews(reload: true);
    _profiles = profiles;
    var snapshotUpdated = false;
    if (_together) {
      final updatedParts = Map<String, AppSnapshot>.of(_parts);
      for (final profile in togetherProfiles) {
        final disk = await _repository.loadProfileSnapshot(profile.id);
        final current = updatedParts[profile.id];
        if (current == null || disk.lastSync.isAfter(current.lastSync)) {
          updatedParts[profile.id] = current == null
              ? disk
              : disk.copyWith(sentMessages: current.sentMessages);
          snapshotUpdated = true;
        }
      }
      if (snapshotUpdated) {
        _parts = updatedParts;
        _mergeParts();
      }
    } else if (activeProfile case final open?) {
      final disk = await _repository.loadProfileSnapshot(open.id);
      if (disk.lastSync.isAfter(snapshot.lastSync)) {
        _snapshot = disk.copyWith(sentMessages: snapshot.sentMessages);
        snapshotUpdated = true;
      }
    }
    // What is on screen is seen: the open profile, or every one together.
    final shown = _together
        ? {for (final profile in togetherProfiles) profile.id}
        : {?activeProfile?.id};
    _profileNews = {...news}..removeAll(shown);
    for (final id in shown.intersection(news)) {
      unawaited(_repository.setProfileNews(id, false));
    }
    notifyListeners();
    if (snapshotUpdated) _updateHomeWidget();
  }

  /// The students of the phone's Librus logins that have no profile yet.
  Future<List<LinkedSynergiaAccount>> availableStudents() async => [
    for (final student in await _repository.availableStudents())
      if (!student.selected) student,
  ];

  /// Adds a profile for [student] of a login the phone has, opens it and
  /// syncs it. Returns the new profile, or null when it could not be added.
  Future<SchoolProfile?> addStudent(LinkedSynergiaAccount student) async {
    if (_signingIn) return null;
    _signingIn = true;
    _error = null;
    notifyListeners();
    try {
      final added = await _addAndOpen([student], student.account);
      return added.isEmpty ? null : added.first;
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'add student');
      return null;
    } finally {
      _signingIn = false;
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  /// Signs in to a Librus account and adds its students as profiles. When
  /// it has several new ones, [choose] picks them, offered as
  /// [defaultStudentChoice] checks them; null or none adds nothing. Without
  /// [choose], the student's own account is added. The first added profile
  /// opens and syncs; the others sync after it.
  Future<bool> loginLibrus({
    required String username,
    required String password,
    Future<List<LinkedSynergiaAccount>?> Function(
      List<LinkedSynergiaAccount> students,
    )?
    choose,
  }) async {
    if (_signingIn || _deletingMessages || _markingMessagesRead) return false;
    _signingIn = true;
    _signInStage = SignInStage.checking;
    _error = null;
    notifyListeners();
    try {
      final found = await _repository.signIn(
        username: username,
        password: password,
      );
      if (found.students.isEmpty) {
        throw const LibrusException(LibrusErrorCode.noSynergiaAccount);
      }
      final fresh = [
        for (final student in found.students)
          if (!student.selected) student,
      ];
      List<LinkedSynergiaAccount> chosen;
      if (fresh.isEmpty) {
        chosen = const [];
      } else if (choose != null && fresh.length > 1) {
        _signInStage = SignInStage.choosing;
        notifyListeners();
        chosen = await choose(fresh) ?? const [];
        if (chosen.isEmpty) {
          await _repository.discardLogin(found.account);
          return false;
        }
      } else {
        final defaults = defaultStudentChoice(fresh);
        chosen = [
          fresh.firstWhere(
            (student) => defaults.contains(student.login) && !student.parent,
            orElse: () => fresh.first,
          ),
        ];
      }
      _signInStage = SignInStage.loading;
      notifyListeners();
      final added = await _addAndOpen(chosen, found.account);
      unawaited(_syncInTurn(added.skip(1).toList()));
      unawaited(configureBackground());
      unawaited(requestNotificationPermissionIfEnabled());
      return true;
    } on Object catch (error, stack) {
      _error = _failed(error, stack, 'sign-in');
      return false;
    } finally {
      _signingIn = false;
      _signInStage = null;
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  DiaryDefinition get defaultDiary => _repository.defaultDiary;
  List<DiaryDefinition> get bundledDiaries => _repository.bundledDiaries;
  Future<List<DiaryDefinition>> availableDiaryDefinitions() async =>
      (await availableDiaryPlugins())
          .map(DiaryDefinition.downloadable)
          .toList();

  /// The plugin registry owns authentication. Existing login orchestration is
  /// retained for old Librus profile IDs and the parent/student chooser.
  Future<bool> loginDiary(
    DiaryDefinition definition,
    Map<String, Object?> fields, {
    Future<List<PluginStudent>?> Function(List<PluginStudent>)? choose,
  }) {
    if (definition.isBundled) {
      return loginLibrus(
        username: fields['username']! as String,
        password: fields['password']! as String,
        choose: choose == null
            ? null
            : (linked) async {
                final selected = await choose([
                  for (final child in linked)
                    PluginStudent(child.login, child.name, '', child.parent),
                ]);
                if (selected == null) return null;
                return linked
                    .where((child) => selected.any((s) => s.id == child.login))
                    .toList();
              },
      );
    }
    return loginPlugin(definition.release!, fields, choose: choose);
  }

  Future<List<PluginManifest>> availableDiaryPlugins() =>
      _repository.diaryPlugins();

  Future<bool> loginPlugin(
    PluginManifest manifest,
    Map<String, Object?> fields, {
    Future<List<PluginStudent>?> Function(List<PluginStudent>)? choose,
  }) async {
    if (_signingIn || _deletingMessages || _markingMessagesRead || isDemo) {
      return false;
    }
    _signingIn = true;
    _signInStage = SignInStage.checking;
    _error = null;
    notifyListeners();
    final before = activeProfile?.id;
    final added = <SchoolProfile>[];
    String? account;
    try {
      final found = await _repository.signInPlugin(manifest, fields);
      account = found.account;
      final selected = choose != null && found.students.length > 1
          ? await choose(found.students) ?? const <PluginStudent>[]
          : found.students;
      if (selected.isEmpty) {
        await _repository.discardLogin(account);
        return false;
      }
      added.addAll(await _repository.addPluginProfiles(found, selected));
      final first =
          added.firstOrNull ??
          _repository.profiles.firstWhere((p) => p.account == account);
      _signInStage = SignInStage.loading;
      notifyListeners();
      await _repository.switchProfile(first.id);
      final synced = await _repository.syncProfile(first.id);
      _leaveTogether();
      _snapshot = synced;
      _profiles = _repository.profiles;
      await _loadProfileSettings();
      _forgetSentMessages();
      _syncNews = null;
      _seeNews(first.id);
      await _recordNotifications();
      _updateHomeWidget();
      unawaited(_syncInTurn(added.skip(1).toList()));
      unawaited(configureBackground());
      unawaited(requestNotificationPermissionIfEnabled());
      return true;
    } on Object catch (error, stack) {
      for (final profile in added) {
        await _repository.removeProfile(profile.id);
      }
      if (account != null) await _repository.discardLogin(account);
      if (before != null) await _repository.switchProfile(before);
      _error = _failed(error, stack, 'plugin-sign-in');
      return false;
    } finally {
      _signingIn = false;
      _signInStage = null;
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  /// What signing in is doing, while it runs.
  SignInStage? get signInStage => _signInStage;

  /// Adds profiles for [students] of the login [account] and opens the
  /// first, synced while the user waits. Signing in again to a login whose
  /// students are all here opens the first of them. If that sync fails,
  /// nothing is added and the profile open before stays open, as a failed
  /// sign-in always left the app.
  Future<List<SchoolProfile>> _addAndOpen(
    List<LinkedSynergiaAccount> students,
    String account,
  ) async {
    final before = activeProfile?.id;
    final added = await _repository.addProfiles(students);
    final first = added.isNotEmpty
        ? added.first
        : _repository.profiles.firstWhere(
            (profile) => profile.account == account,
          );
    try {
      await _repository.switchProfile(first.id);
      final synced = await _repository.syncProfile(first.id);
      _leaveTogether();
      _snapshot = synced;
    } on Object {
      for (final profile in added) {
        await _repository.removeProfile(profile.id);
      }
      await _repository.discardLogin(account);
      if (before != null && _repository.activeProfile?.id != before) {
        await _repository.switchProfile(before);
      }
      rethrow;
    }
    _profiles = _repository.profiles;
    await _loadProfileSettings();
    _syncNews = null;
    _forgetSentMessages();
    _seeNews(first.id);
    await _recordNotifications();
    _updateHomeWidget();
    return added;
  }

  /// Syncs newly added profiles one after another, so their names, schools
  /// and data are ready before the user opens them.
  Future<void> _syncInTurn(List<SchoolProfile> added) async {
    for (final profile in added) {
      try {
        final result = await _repository.syncProfile(profile.id);
        await _notify(result, profile);
      } on Object {
        // Synced again when the user opens it.
      }
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  /// Removes the profile [profileId] and its data from the phone. Librus
  /// keeps everything. The last one leaves the app signed out.
  Future<void> removeProfile(String profileId) async {
    await notifications?.cancelProfileNotifications(profileOf(profileId));
    final open = activeProfile?.id == profileId;
    final remaining = await _repository.removeProfile(profileId);
    _profiles = _repository.profiles;
    _profileNews = {..._profileNews}..remove(profileId);
    _absenceHistory.remove(profileId);
    final wasTogether = _together;
    if (_together && canBeTogether) {
      _parts = {..._parts}..remove(profileId);
      _mergeParts();
      await _loadProfileSettings();
    } else if (wasTogether || open || _profiles.isEmpty) {
      // Fewer than two left together: the open profile shows alone.
      _leaveTogether();
      _snapshot = remaining;
      await _loadProfileSettings();
      _syncNews = null;
      _forgetSentMessages();
      _error = null;
      if (_profiles.isEmpty) _tabIndex = 0;
    }
    notifyListeners();
    _updateHomeWidget();
    unawaited(configureBackground());
    unawaited(_updateReminders());
  }

  Future<void> renameProfile(String profileId, String? label) async {
    await _repository.renameProfile(profileId, label);
    _profiles = _repository.profiles;
    notifyListeners();
    unawaited(_updateReminders());
  }

  Future<void> setProfileColor(String profileId, int color) async {
    await _repository.setProfileColor(profileId, color);
    _profiles = _repository.profiles;
    notifyListeners();
  }

  Future<void> setProfileNotify(String profileId, bool notify) async {
    if (!notify) {
      await notifications?.cancelParentSchedules(profileOf(profileId));
    }
    await _repository.setProfileNotify(profileId, notify);
    _profiles = _repository.profiles;
    notifyListeners();
    await configureBackground();
    await _updateReminders();
  }

  /// Puts the profile [profileId] in the view together, or takes it out.
  /// With fewer than two left in it, the view shows the open profile alone.
  Future<void> setProfileTogether(String profileId, bool together) async {
    await _repository.setProfileTogether(profileId, together);
    _profiles = _repository.profiles;
    if (_together && !canBeTogether) {
      _leaveTogether();
      _snapshot = await _repository.load();
      await _loadProfileSettings();
      _syncNews = null;
      _forgetSentMessages();
      _error = null;
    } else if (_together) {
      if (together && !_parts.containsKey(profileId)) {
        _parts = {
          ..._parts,
          profileId: await _repository.loadProfileSnapshot(profileId),
        };
      } else if (!together) {
        _parts = {..._parts}..remove(profileId);
      }
      _mergeParts();
      await _loadProfileSettings();
    }
    notifyListeners();
    // A widget may show every profile together, whichever view is open.
    _updateHomeWidget();
  }

  /// Syncs the open profile. Switching profiles meanwhile leaves the sync
  /// to finish and save its data, without touching the screen.
  Future<void> sync() async {
    if (_together) return _syncTogether();
    final key = _syncKey;
    if (_syncingProfiles.contains(key) ||
        _signingIn ||
        _deletingMessages ||
        _markingMessagesRead) {
      return;
    }
    _syncingProfiles.add(key);
    _error = null;
    notifyListeners();
    final profile = activeProfile;
    try {
      final before = snapshot;
      final result = await _repository.sync(snapshot);
      if (_syncKey != key) {
        await _notify(result, profile);
        return;
      }
      final sameProfile = result.profile.id == snapshot.profile.id;
      // A Sent folder loaded, a message sent or read while this sync ran
      // stays.
      _snapshot = sameProfile
          ? _keepReadMeanwhile(
              result.copyWith(sentMessages: snapshot.sentMessages),
              before: before,
              now: snapshot,
            )
          : result;
      // Nothing is news on the first sync or for another account.
      final news = sameProfile && before.lastSync.millisecondsSinceEpoch != 0
          ? SyncNews.between(before, snapshot)
          : null;
      _syncNews = news == null || news.isEmpty ? null : news;
      if (news != null && !news.isEmpty) {
        await _recordTodayNews(before, snapshot);
      }
      await _recordNotifications();
      _updateHomeWidget();
    } on Object catch (error, stack) {
      if (_syncKey == key) _error = _failed(error, stack, 'sync');
    } finally {
      _syncingProfiles.remove(key);
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  /// [result] with the messages read on the phone while it was fetched
  /// read too, as it was fetched before they were opened.
  static AppSnapshot _keepReadMeanwhile(
    AppSnapshot result, {
    required AppSnapshot before,
    required AppSnapshot now,
  }) {
    final unreadBefore = {
      for (final message in before.messages)
        if (message.unread) message.id,
    };
    final read = {
      for (final message in now.messages)
        if (!message.unread && unreadBefore.contains(message.id)) message.id,
    };
    if (read.isEmpty) return result;
    return result.copyWith(
      messages: [
        for (final message in result.messages)
          message.unread && read.contains(message.id)
              ? message.copyWith(unread: false)
              : message,
      ],
    );
  }

  /// Syncs every profile in the view together, one after another, as a
  /// Librus login two of them share renews its session once at a time. A
  /// profile that fails leaves the others' data, and the error names it.
  Future<void> _syncTogether() async {
    if (_syncingProfiles.contains(togetherId) ||
        _signingIn ||
        _deletingMessages ||
        _markingMessagesRead) {
      return;
    }
    _syncingProfiles.add(togetherId);
    _error = null;
    _errorSource = null;
    notifyListeners();
    final before = snapshot;
    // Each profile's data as the sync began: the ones synced later wait on
    // the first, and a message may be read meanwhile.
    final partsBefore = _parts;
    (SchoolProfile, Object, StackTrace)? failed;
    try {
      for (final profile in togetherProfiles) {
        _syncingProfiles.add(profile.id);
        try {
          final result = await _repository.syncProfile(profile.id);
          // A Sent folder loaded, a message sent or read meanwhile stays.
          _changePart(
            profile.id,
            (data) => _keepReadMeanwhile(
              result.copyWith(sentMessages: data.sentMessages),
              before: partsBefore[profile.id] ?? data,
              now: data,
            ),
          );
          await _notify(result, profile);
        } on Object catch (error, stack) {
          failed ??= (profile, error, stack);
        } finally {
          _syncingProfiles.remove(profile.id);
        }
      }
      if (!_together) return;
      final news = before.lastSync.millisecondsSinceEpoch != 0
          ? SyncNews.between(before, snapshot)
          : null;
      _syncNews = news == null || news.isEmpty ? null : news;
      if (news != null && !news.isEmpty) {
        await _recordTodayNews(before, snapshot);
      }
      if (failed case (final profile, final error, final stack)) {
        _error = _failed(error, stack, 'sync');
        _errorSource = profile.id;
      }
      unawaited(_updateReminders());
      _updateHomeWidget();
    } finally {
      _syncingProfiles.remove(togetherId);
      _profiles = _repository.profiles;
      notifyListeners();
    }
  }

  /// Signs out of every profile: their data and logins leave the phone.
  Future<void> logout() async {
    for (final profile in profiles) {
      await notifications?.cancelProfileNotifications(profile);
    }
    _leaveTogether();
    _snapshot = await _repository.logout();
    _profiles = const [];
    _profileNews = const {};
    _absenceHistory.clear();
    await _loadProfileSettings();
    _syncNews = null;
    _forgetSentMessages();
    _error = null;
    _tabIndex = 0;
    notifyListeners();
    _updateHomeWidget();
    unawaited(configureBackground());
    // Signed out, the reminders of the old account are cancelled.
    unawaited(_updateReminders());
  }
}

bool isNewerVersion(String candidate, String current) {
  List<int> parts(String value) {
    final clean = value
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split(RegExp(r'[-+]'))
        .first;
    return clean
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList(growable: false);
  }

  final candidateParts = parts(candidate);
  final currentParts = parts(current);
  final length = candidateParts.length > currentParts.length
      ? candidateParts.length
      : currentParts.length;
  for (var index = 0; index < length; index++) {
    final next = index < candidateParts.length ? candidateParts[index] : 0;
    final installed = index < currentParts.length ? currentParts[index] : 0;
    if (next != installed) return next > installed;
  }
  return false;
}
