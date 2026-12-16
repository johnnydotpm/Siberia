import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_build_info.dart';
import '../app_update.dart';
import '../domain/librus_error.dart';
import '../domain/models.dart';
import '../domain/today_news.dart';
import '../domain/profiles.dart';
import '../domain/parent.dart';
import '../home_widget.dart';
import '../homework_done.dart';
import '../live_activity.dart' show LiveActivityBridge;
import '../school_notifications.dart';
import 'demo_data.dart';
import 'diary_plugins.dart';
import 'diary_plugin.dart';
import 'diary_plugin_registry.dart';
import 'librus/librus_plugin.dart';
import 'librus/librus_client.dart';
import 'librus/librus_logins.dart';
import 'librus/reference_cache.dart';
import 'profile_store.dart';
import 'snapshot_store.dart';
import 'snapshot_cache.dart';

/// Local-first repository boundary. Real e-dziennik connectors plug in behind
/// this API so provider-specific protocols never leak into the UI.
///
/// The phone keeps any number of profiles, each one student at one school.
/// What works on "the" account (sync, messages, the timetable, the
/// student's own settings) works on the open profile.
class AppRepository {
  AppRepository({
    Future<SharedPreferences>? preferences,
    FlutterSecureStorage? secureStorage,
    LibrusClient? librusClient,
    LibrusClient Function(SchoolProfile? profile)? librusClients,
    Dio? githubClient,
    DiaryPlugins? plugins,
    SnapshotStore? snapshotStore,
    LibrusLogins? logins,
    LibrusReferenceCache? referenceCache,
    Future<Directory> Function()? updateCache,
  }) : this._(
         preferences ?? SharedPreferences.getInstance(),
         secureStorage: secureStorage,
         librusClient: librusClient,
         librusClients: librusClients,
         githubClient: githubClient,
         plugins: plugins,
         snapshotStore: snapshotStore,
         logins: logins,
         referenceCache: referenceCache,
         updateCache: updateCache,
       );

  AppRepository._(
    Future<SharedPreferences> preferences, {
    FlutterSecureStorage? secureStorage,
    LibrusClient? librusClient,
    LibrusClient Function(SchoolProfile? profile)? librusClients,
    Dio? githubClient,
    DiaryPlugins? plugins,
    SnapshotStore? snapshotStore,
    LibrusLogins? logins,
    LibrusReferenceCache? referenceCache,
    Future<Directory> Function()? updateCache,
  }) : _preferences = preferences,
       _updateCache = updateCache ?? getTemporaryDirectory,
       _legacySnapshots =
           snapshotStore ?? SnapshotStore(preferences: preferences),
       _secureStorage = secureStorage ?? const FlutterSecureStorage(),
       _logins = logins ?? LibrusLogins(secureStorage: secureStorage),
       _references = referenceCache ?? LibrusReferenceCache(),
       _plugins = plugins ?? DiaryPlugins(storage: secureStorage),
       _sharedClient = librusClient,
       _clientFactory = librusClients,
       _profileStore = ProfileStore(preferences),
       _githubClient =
           githubClient ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 5),
               receiveTimeout: const Duration(seconds: 5),
               headers: const {
                 'Accept': 'application/vnd.github+json',
                 'X-GitHub-Api-Version': '2022-11-28',
                 'User-Agent': 'SiberiaGB-Flutter',
               },
             ),
           );

  /// Where a version before profiles kept its one student.
  static const _legacyProfileKey = 'active_profile_v1';
  static const _autoSyncKey = 'auto_sync_on_open_v1';
  static const _liveActivityKey = 'live_activity_v1';
  static const _sidebarFoldedKey = 'desktop_sidebar_folded_v1';
  static const _credentialKey = 'active_profile_credential';
  static const _localeKey = 'app_locale_v1';
  static const _attendanceChartStyleKey = 'attendance_chart_style_v1';
  static const _designKey = 'app_design_v1';
  static const _wallpaperColorsKey = 'app_wallpaper_colors_v1';
  static const _glassDensityKey = 'glass_density_v1';
  static const _glassSolidKey = 'glass_solid_v1';
  static const _glassTierKey = 'glass_tier_v1';
  static const _glassTierBuildKey = 'glass_tier_build_v1';
  static const _colorModeKey = 'app_color_mode_v1';
  static const _gradePlusKey = 'grade_plus_value_v1';
  static const _gradeMinusKey = 'grade_minus_value_v1';
  static const _gradeWeightedKey = 'grade_weighted_average_v1';
  static const _subjectShortNamesKey = 'subject_short_names_v1';
  static const _timetableViewKey = 'timetable_view_v1';
  static const _mergeTimetableLessonsKey = 'merge_timetable_lessons_v1';
  static const _showTimetableBreaksKey = 'show_timetable_breaks_v1';

  /// The look of the message list older versions let one pick; only cleared
  /// now, with the other settings.
  static const _messageListStyleKey = 'message_list_style_v1';
  static const _gradesViewKey = 'grades_view_v1';
  static const _todayLayoutKey = 'today_layout_v1';
  static const _todayTilesKey = 'today_tiles_v1';
  static const _todayNewsKey = 'today_news_v1';
  static const _dismissedUpdateKey = 'dismissed_update_version_v1';

  /// The profile the widgets show, unless an Android widget has its own.
  static const _widgetProfileKey = 'widget_profile_id_v1';

  /// Whether the first setup is done. It outlives signing out and resetting
  /// the settings: after either the app opens on signing in, not the setup.
  static const _onboardingKey = 'onboarding_done_v1';

  /// Whether the app shows every profile together.
  static const _togetherKey = 'profiles_together_v1';

  /// Which event's logo to show at every launch, set in the debug menu.
  static const _brandEventKey = 'debug_brand_event_v1';
  static const _latestReleaseUrl =
      'https://api.github.com/repos/johnnydotpm/Siberia/releases/latest';
  static const _releaseByTagUrl =
      'https://api.github.com/repos/johnnydotpm/Siberia/releases/tags/';

  /// The settings each profile keeps for itself.
  static const _profileSettingKeys = [
    _subjectShortNamesKey,
    _gradePlusKey,
    _gradeMinusKey,
    _gradeWeightedKey,
  ];

  DemoData? _demo;

  /// The demo's profiles and their data, only in memory: one student at a
  /// regular school and at a music school.
  List<SchoolProfile> _demoProfiles = const [];
  final _demoData = <String, DemoData>{};
  String? _demoActive;

  /// Starts an in-memory session without writing accounts or credentials.
  AppSnapshot enterDemo() {
    _demoAbsenceRequests.clear();
    _demoTodayNews.clear();
    final regular = DemoData();
    final music = DemoData.music();
    _demoData
      ..clear()
      ..addAll({'demo-regular': regular, 'demo-music': music});
    final first = SchoolProfile(
      id: 'demo-regular',
      account: '',
      synergiaLogin: null,
      name: regular.snapshot.profile.name,
      school: regular.snapshot.profile.school,
      color: freeProfileColor(const [], regular.snapshot.profile.name),
      studentId: regular.snapshot.profile.id,
    );
    _demoProfiles = List.unmodifiable([
      first,
      SchoolProfile(
        id: 'demo-music',
        account: '',
        synergiaLogin: null,
        name: music.snapshot.profile.name,
        school: music.snapshot.profile.school,
        color: freeProfileColor([first], music.snapshot.profile.name),
        slot: 1,
        studentId: music.snapshot.profile.id,
      ),
    ]);
    _demoActive = first.id;
    return (_demo = regular).snapshot;
  }

  final Future<SharedPreferences> _preferences;
  final SnapshotStore _legacySnapshots;
  final FlutterSecureStorage _secureStorage;
  final LibrusLogins _logins;
  final LibrusReferenceCache _references;
  final LibrusClient? _sharedClient;

  /// Makes the client of a profile, or of a sign-in when given none.
  final LibrusClient Function(SchoolProfile? profile)? _clientFactory;
  final ProfileStore _profileStore;
  final Dio _githubClient;
  final DiaryPlugins _plugins;

  /// The cache the downloaded update goes in; on Android the folder the
  /// system installer is allowed to read from.
  final Future<Directory> Function() _updateCache;

  /// Stops the update downloading now.
  CancelToken? _updateDownload;

  DiaryPluginRegistry? _registry;
  DiaryPluginRegistry get _diaries => _registry ??= DiaryPluginRegistry(
    bundled: [
      LibrusDiaryPlugin(
        logins: _logins,
        references: _references,
        client: _sharedClient,
        clients: _clientFactory,
      ),
    ],
    downloads: _plugins,
    defaultId: LibrusDiaryPlugin.descriptor.id,
  );
  List<DiaryDefinition> get bundledDiaries => _diaries.bundled;
  DiaryDefinition get defaultDiary => _diaries.defaultPlugin.definition;
  final _stores = <String, SnapshotStore>{};
  List<SchoolProfile> _profiles = const [];
  String? _activeId;
  Future<void>? _ready;

  /// The profiles on the phone, once loaded; in demo mode the demo's.
  List<SchoolProfile> get profiles => _demo != null ? _demoProfiles : _profiles;

  /// The open profile; null when signed out.
  SchoolProfile? get activeProfile {
    final open = _demo != null ? _demoActive : _activeId;
    for (final profile in profiles) {
      if (profile.id == open) return profile;
    }
    return null;
  }

  Future<void> _ensureReady() => _ready ??= () async {
    await _migrate();
    await _readProfiles();
  }();

  Future<void> _readProfiles({bool reload = false}) async {
    _profiles = await _profileStore.read(reload: reload);
    final active = await _profileStore.readActive();
    _activeId = _profiles.any((profile) => profile.id == active)
        ? active
        : _profiles.isEmpty
        ? null
        : _profiles.first.id;
  }

  /// The profiles, read again: the background check may have changed them.
  Future<List<SchoolProfile>> loadProfiles({bool reload = false}) async {
    if (_demo != null) return _demoProfiles;
    await _ensureReady();
    if (reload) await _readProfiles(reload: true);
    return _profiles;
  }

  /// The profiles with news the user has not seen yet.
  Future<Set<String>> loadProfileNews({bool reload = false}) async =>
      _demo != null ? const {} : _profileStore.readNews(reload: reload);

  Future<void> setProfileNews(String profileId, bool news) async {
    if (_demo != null) return;
    await _profileStore.setNews(profileId, news);
  }

  DiarySession _sessionFor(SchoolProfile profile) =>
      _diaries.forProfile(profile).session(profile);

  SnapshotStore _storeFor(String profileId) => _stores.putIfAbsent(
    profileId,
    () => _legacySnapshots.forProfile(profileId),
  );

  SchoolProfile _profile(String id) => _profiles.firstWhere(
    (profile) => profile.id == id,
    orElse: () => throw StateError('No profile $id on the phone.'),
  );

  /// The open profile, for what needs an account.
  SchoolProfile _requireActive() =>
      activeProfile ??
      (throw const LibrusException(LibrusErrorCode.noStoredAccount));

  /// The key of [base] for the open profile. Signed out, the base key.
  String _ownKey(String base) {
    final id = _activeId;
    return id == null ? base : ProfileStore.key(base, id);
  }

  /// The key of [base] for the profile [profileId], or the open one.
  String _keyOf(String base, String? profileId) =>
      profileId == null ? _ownKey(base) : ProfileStore.key(base, profileId);

  /// The profile [profileId], or the open one, for what needs an account.
  SchoolProfile _accountOf(String? profileId) =>
      profileId == null ? _requireActive() : _profile(profileId);

  /// The demo data of [profileId], or the open demo's.
  DemoData _demoOf(String? profileId) =>
      (profileId == null ? null : _demoData[profileId]) ?? _demo!;

  /// A version before profiles kept one student: it becomes the first
  /// profile, with its login, its data and its own settings. Each step can
  /// run again, so an interrupted move finishes the next time.
  ///
  /// The old version was signed in when it kept a Librus student, so the
  /// secure storage is read only then, as the old version did.
  Future<void> _migrate() async {
    final preferences = await _preferences;
    final rawStudent = preferences.getString(_legacyProfileKey);
    if (rawStudent == null) return;
    final student = _decodeStudent(rawStudent);
    if (student?.provider != 'Librus Synergia') {
      await preferences.remove(_legacyProfileKey);
      return;
    }
    (LibrusLogin, String?)? legacy;
    var legacyRead = true;
    try {
      legacy = await _logins.readLegacy();
    } on Object {
      // Moved without the login for now; it joins the profile next time.
      legacyRead = false;
    }
    final login = legacy?.$1;
    final account = login == null ? '' : LibrusLogin.keyOf(login.email);
    final synergiaLogin = legacy?.$2;
    if (login != null) await _logins.write(account, login);
    var profiles = await _profileStore.read();
    var profile = profiles
        .where(
          (saved) =>
              saved.account == account && saved.synergiaLogin == synergiaLogin,
        )
        .firstOrNull;
    // A move the secure storage failed made the profile without its login.
    final orphan = profiles.where((saved) => saved.account.isEmpty).firstOrNull;
    if (profile == null && login != null && orphan != null) {
      profile = SchoolProfile(
        id: orphan.id,
        account: account,
        synergiaLogin: synergiaLogin,
        name: orphan.name,
        school: orphan.school,
        label: orphan.label,
        color: orphan.color,
        slot: orphan.slot,
        notify: orphan.notify,
        studentId: orphan.studentId,
      );
      profiles = [
        for (final saved in profiles) saved.id == orphan.id ? profile : saved,
      ];
      await _profileStore.write(profiles);
    }
    if (profile == null) {
      profile = SchoolProfile(
        id: SchoolProfile.idFor(account, synergiaLogin),
        account: account,
        synergiaLogin: synergiaLogin,
        name: student!.name,
        school: student.school,
        color: freeProfileColor(profiles, student.name),
        slot: freeProfileSlot(profiles),
        studentId: student.id,
      );
      profiles = [...profiles, profile];
      await _profileStore.write(profiles);
    }
    final id = profile.id;
    if (await _profileStore.readActive() == null) {
      await _profileStore.writeActive(id);
    }
    await _storeFor(id).adopt(_legacySnapshots);
    await _moveSetting(
      preferences,
      HomeworkDoneStore.key,
      HomeworkDoneStore.keyFor(id),
    );
    for (final key in _profileSettingKeys) {
      await _moveSetting(preferences, key, ProfileStore.key(key, id));
    }
    if (!legacyRead) return;
    if (legacy != null) await _logins.removeLegacy();
    await preferences.remove(_legacyProfileKey);
  }

  static StudentProfile? _decodeStudent(String? raw) {
    if (raw == null) return null;
    try {
      return StudentProfile.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } on Object {
      return null;
    }
  }

  /// Moves the value of [from] to [to], unless [to] has one already.
  static Future<void> _moveSetting(
    SharedPreferences preferences,
    String from,
    String to,
  ) async {
    final value = preferences.get(from);
    if (value == null) return;
    if (preferences.get(to) == null) {
      switch (value) {
        case String text:
          await preferences.setString(to, text);
        case bool flag:
          await preferences.setBool(to, flag);
        case int number:
          await preferences.setInt(to, number);
        case double number:
          await preferences.setDouble(to, number);
        case List<Object?> list:
          await preferences.setStringList(
            to,
            list.whereType<String>().toList(),
          );
      }
    }
    await preferences.remove(from);
  }

  /// Reads the open profile and its last snapshot without the network, so
  /// the app opens at once; the launch sync refreshes it afterwards.
  Future<AppSnapshot> load() async {
    await _ensureReady();
    if (_demo != null) return _demo!.snapshot;
    final profile = activeProfile;
    return profile == null
        ? _emptySnapshot(_signedOutProfile)
        : loadProfileSnapshot(profile.id);
  }

  /// The last snapshot of the profile [profileId], without the network.
  Future<AppSnapshot> loadProfileSnapshot(String profileId) async {
    final demo = _demoData[profileId];
    if (_demo != null && demo != null) return demo.snapshot;
    await _ensureReady();
    final profile = _profile(profileId);
    return await _storeFor(profile.id).read() ??
        _emptySnapshot(_studentOf(profile));
  }

  static StudentProfile _studentOf(SchoolProfile profile) =>
      profile.usesDownloadedPlugin
      ? DiaryPlugins.student(profile)
      : StudentProfile(
          id: profile.studentId ?? profile.id,
          name: profile.name,
          school: profile.school,
          provider: 'Librus Synergia',
          pluginId: 'librus',
        );

  /// Opens the profile [profileId] with its saved data.
  Future<AppSnapshot> switchProfile(String profileId) async {
    if (_demo != null) {
      final demo = _demoData[profileId];
      if (demo == null) throw StateError('No demo profile $profileId.');
      _demoActive = profileId;
      return (_demo = demo).snapshot;
    }
    await _ensureReady();
    final profile = _profile(profileId);
    _activeId = profile.id;
    await _profileStore.writeActive(profile.id);
    return loadProfileSnapshot(profile.id);
  }

  /// Logs in to a Librus account and lists its students, those the phone
  /// has profiles for selected.
  Future<LibrusSignIn> signIn({
    required String username,
    required String password,
  }) async {
    if (_demo != null) {
      throw StateError('Exit demo mode before connecting an account.');
    }
    await _ensureReady();
    if (_profiles.isEmpty) {
      // Logins an earlier install left in the keychain, which outlives the
      // app on iPhone, are of no use to anyone now.
      await _logins.clear();
      await _logins.removeLegacy();
    }
    final found = await _diaries.defaultPlugin.signIn({
      'username': username,
      'password': password,
    });
    return LibrusSignIn(
      account: found.account,
      students: [
        for (final student in found.children)
          LinkedSynergiaAccount(
            login: student.id,
            name: student.name,
            account: found.account,
            parent: student.parent,
            selected: _hasProfile(found.account, student.id),
          ),
      ],
    );
  }

  bool _hasProfile(String account, String login) => _profiles.any(
    (profile) => profile.account == account && profile.synergiaLogin == login,
  );

  /// The students in the phone's Librus logins, those with a profile
  /// selected. A login that cannot be reached leaves out its students.
  Future<List<LinkedSynergiaAccount>> availableStudents() async {
    if (_demo != null) return const [];
    await _ensureReady();
    final students = <LinkedSynergiaAccount>[];
    Object? failure;
    final accounts = <String>{};
    for (final profile in _profiles) {
      if (profile.usesDownloadedPlugin) continue;
      if (profile.account.isEmpty || !accounts.add(profile.account)) continue;
      try {
        for (final student
            in await _diaries.forProfile(profile).children(profile)) {
          students.add(
            LinkedSynergiaAccount(
              login: student.id,
              name: student.name,
              account: profile.account,
              parent: student.parent,
              selected: _hasProfile(profile.account, student.id),
            ),
          );
        }
      } on Object catch (error) {
        failure ??= error;
      }
    }
    if (students.isEmpty && failure != null) throw failure;
    return students;
  }

  /// Makes profiles for [students]; those the phone has already are left.
  /// The new profiles come back in the order given, without data yet.
  Future<List<SchoolProfile>> addProfiles(
    List<LinkedSynergiaAccount> students,
  ) async {
    if (_demo != null) {
      throw StateError('Exit demo mode before connecting an account.');
    }
    await _ensureReady();
    final profiles = [..._profiles];
    final added = <SchoolProfile>[];
    for (final student in students) {
      if (profiles.length >= SchoolProfile.maxProfiles) break;
      if (profiles.any(
        (profile) =>
            profile.account == student.account &&
            profile.synergiaLogin == student.login,
      )) {
        continue;
      }
      final profile = SchoolProfile(
        id: SchoolProfile.idFor(student.account, student.login),
        account: student.account,
        synergiaLogin: student.login,
        name: student.name,
        color: freeProfileColor(profiles, student.name),
        slot: freeProfileSlot(profiles),
        parent: student.parent,
      );
      profiles.add(profile);
      added.add(profile);
    }
    _profiles = List.unmodifiable(profiles);
    await _profileStore.write(_profiles);
    if (activeProfile == null && added.isNotEmpty) {
      _activeId = added.first.id;
      await _profileStore.writeActive(_activeId);
    }
    return added;
  }

  Future<List<PluginManifest>> diaryPlugins() => _plugins.catalog();
  Future<PluginSignIn> signInPlugin(
    PluginManifest manifest,
    Map<String, Object?> fields,
  ) async {
    if (_demo != null) {
      throw StateError('Exit demo mode before connecting an account.');
    }
    await _ensureReady();
    final login = await _diaries.download(manifest).signIn(fields);
    return PluginSignIn(login.account, manifest, [
      for (final child in login.children)
        PluginStudent(child.id, child.name, child.school, child.parent),
    ]);
  }

  Future<List<SchoolProfile>> addPluginProfiles(
    PluginSignIn login,
    List<PluginStudent> students,
  ) async {
    await _ensureReady();
    final profiles = [..._profiles];
    final added = <SchoolProfile>[];
    for (final child in students) {
      if (!login.students.any((s) => s.id == child.id)) {
        throw StateError('Invalid child');
      }
      final id = SchoolProfile.idFor(login.account, 'plugin:${child.id}');
      if (profiles.any((p) => p.id == id)) continue;
      if (profiles.length >= SchoolProfile.maxProfiles) break;
      final profile = SchoolProfile(
        id: id,
        account: login.account,
        synergiaLogin: null,
        providerId: login.manifest.id,
        providerName: login.manifest.name,
        pluginStudent: child.id,
        name: child.name,
        school: child.school,
        studentId: '${login.account}/${child.id}',
        parent: child.parent,
        color: freeProfileColor(profiles, child.name),
        slot: freeProfileSlot(profiles),
      );
      profiles.add(profile);
      added.add(profile);
    }
    _profiles = List.unmodifiable(profiles);
    await _profileStore.write(_profiles);
    return added;
  }

  /// Gives the profile [profileId] the user's own name; empty brings back
  /// the student's.
  Future<void> renameProfile(String profileId, String? label) {
    final own = label?.trim() ?? '';
    return _changeProfile(
      profileId,
      (saved) => saved.copyWith(label: () => own.isEmpty ? null : own),
    );
  }

  Future<void> setProfileRole(String id, ProfileRole? role) =>
      _changeProfile(id, (saved) => saved.copyWith(roleOverride: () => role));
  Future<void> setParentPreferences(String id, ParentPreferences preferences) =>
      _changeProfile(
        id,
        (saved) => saved.copyWith(parentPreferences: preferences),
      );
  Future<void> setProfileTabs(String id, List<int> tabs) => _changeProfile(
    id,
    (saved) => saved.copyWith(tabs: List.unmodifiable(tabs)),
  );
  final _demoTodayNews = <String, TodayNews>{};

  /// What syncs brought to [id]'s Today since all was last seen; [id] is a
  /// profile's, or the view together's.
  Future<TodayNews?> todayNews(String id) async {
    if (_demo != null) return _demoTodayNews[id];
    final raw = (await _preferences).getString(
      ProfileStore.key(_todayNewsKey, id),
    );
    if (raw == null) return null;
    try {
      return TodayNews.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  Future<void> saveTodayNews(String id, TodayNews news) async {
    if (_demo != null) {
      _demoTodayNews[id] = news;
      return;
    }
    await (await _preferences).setString(
      ProfileStore.key(_todayNewsKey, id),
      jsonEncode(news.toJson()),
    );
  }

  final _demoAbsenceRequests = <String, List<AbsenceRequest>>{};
  Future<List<AbsenceRequest>> absenceRequests(String id) async {
    if (_demo != null) return _demoAbsenceRequests[id] ?? const [];
    final raw = (await _preferences).getString(
      ProfileStore.key('absence_requests_v1', id),
    );
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .map(AbsenceRequest.fromJson)
          .whereType<AbsenceRequest>()
          .toList();
    } on Object {
      return const [];
    }
  }

  Future<void> recordAbsenceRequest(AbsenceRequest request) async {
    if (!profiles.any((profile) => profile.id == request.profileId)) return;
    final items = [
      request,
      ...[
        for (final previous in await absenceRequests(request.profileId))
          if (previous.id != request.id) previous,
      ],
    ].take(200).toList();
    if (_demo != null) {
      _demoAbsenceRequests[request.profileId] = items;
      return;
    }
    await (await _preferences).setString(
      ProfileStore.key('absence_requests_v1', request.profileId),
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> setProfileColor(String profileId, int color) => _changeProfile(
    profileId,
    (saved) => saved.copyWith(color: color % profileColorCount),
  );

  /// Whether the profile's news and reminders come as notifications.
  Future<void> setProfileNotify(String profileId, bool notify) =>
      _changeProfile(profileId, (saved) => saved.copyWith(notify: notify));

  /// Whether the profile [profileId] is in the view of every profile
  /// together.
  Future<void> setProfileTogether(String profileId, bool together) =>
      _changeProfile(profileId, (saved) => saved.copyWith(together: together));

  /// Whether the app showed every profile together when it was left.
  Future<bool> loadTogether() async =>
      (await _preferences).getBool(_togetherKey) ?? false;

  Future<void> saveTogether(bool together) async =>
      (await _preferences).setBool(_togetherKey, together);

  /// Changes one profile as it is saved now. The background check may have
  /// changed the profiles meanwhile, and none of that is lost.
  Future<void> _changeProfile(
    String profileId,
    SchoolProfile Function(SchoolProfile saved) change,
  ) async {
    if (_demo != null) {
      _demoProfiles = List.unmodifiable([
        for (final profile in _demoProfiles)
          profile.id == profileId ? change(profile) : profile,
      ]);
      return;
    }
    await _ensureReady();
    final saved = [...await _profileStore.read(reload: true)];
    final index = saved.indexWhere((profile) => profile.id == profileId);
    if (index < 0) return;
    final changed = change(saved[index]);
    if (changed != saved[index]) {
      saved[index] = changed;
      await _profileStore.write(saved);
    }
    _profiles = List.unmodifiable(saved);
  }

  /// Forgets the login [account] when no profile came from it, as when the
  /// user signed in and then added none of its students.
  Future<void> discardLogin(String account) async {
    await _ensureReady();
    if (_profiles.any((profile) => profile.account == account)) return;
    await _diaries.forgetUnclaimedAccount(account);
  }

  /// Removes the profile [profileId] with its data and settings; its login
  /// goes when no profile is left in it. Returns the open profile's data,
  /// or none when no profile is left.
  Future<AppSnapshot> removeProfile(String profileId) async {
    _demoAbsenceRequests.remove(profileId);
    if (_demo != null) {
      throw StateError('Demo profiles cannot be removed.');
    }
    await _ensureReady();
    final profile = _profile(profileId);
    final rest = [
      for (final other in _profiles)
        if (other.id != profile.id) other,
    ];
    // Publish removal before any adapter cleanup: a late sync must not restore
    // this child's cache, regardless of how its plugin is distributed.
    _profiles = List.unmodifiable(rest);
    await _profileStore.write(_profiles);
    if (_activeId == profile.id) {
      _activeId = rest.firstOrNull?.id;
      await _profileStore.writeActive(_activeId);
    }
    await _forget(profile);
    if (profile.account.isNotEmpty &&
        !rest.any((p) => p.account == profile.account)) {
      await _diaries.forProfile(profile).forgetAccount(profile.account);
    }
    return load();
  }

  Future<void> _forget(SchoolProfile profile) async {
    await (await _preferences).remove(
      ProfileStore.key('absence_requests_v1', profile.id),
    );
    try {
      await _diaries.forProfile(profile).forgetProfile(profile);
    } on Object {
      // Its lists are fetched again if it ever comes back.
    }
    await _storeFor(profile.id).clear();
    _stores.remove(profile.id);
    final preferences = await _preferences;
    await preferences.remove(HomeworkDoneStore.keyFor(profile.id));
    await preferences.remove(ProfileStore.key(_todayNewsKey, profile.id));
    for (final key in _profileSettingKeys) {
      await preferences.remove(ProfileStore.key(key, profile.id));
    }
    await SchoolNotificationService.clearProfileStorage(
      preferences,
      profile.id,
    );
    await _profileStore.setNews(profile.id, false);
  }

  /// Signs in and opens the first student of the login: the student's own
  /// account when there is one.
  Future<AppSnapshot> loginLibrus({
    required String username,
    required String password,
  }) async {
    final found = await signIn(username: username, password: password);
    if (found.students.isEmpty) {
      throw const LibrusException(LibrusErrorCode.noSynergiaAccount);
    }
    final student = found.students.firstWhere(
      (student) => !student.parent,
      orElse: () => found.students.first,
    );
    final id = SchoolProfile.idFor(found.account, student.login);
    if (!_hasProfile(found.account, student.login)) {
      await addProfiles([student]);
    }
    await switchProfile(id);
    return syncProfile(id);
  }

  Future<AppSnapshot> sync(AppSnapshot current) async {
    if (_demo != null) {
      return _demo!.snapshot = current.copyWith(lastSync: clock.now());
    }
    if (!current.profile.connected) {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      return current.copyWith(lastSync: clock.now());
    }
    await _ensureReady();
    final profile = activeProfile;
    if (profile == null) {
      throw const LibrusException(LibrusErrorCode.sessionExpired);
    }
    return _sync(profile, current);
  }

  /// Syncs the profile [profileId], open or not, from its saved data.
  Future<AppSnapshot> syncProfile(String profileId) async {
    final demo = _demo == null ? null : _demoData[profileId];
    if (demo != null) {
      return demo.snapshot = demo.snapshot.copyWith(lastSync: clock.now());
    }
    await _ensureReady();
    final profile = _profile(profileId);
    return _sync(profile, await _storeFor(profile.id).read());
  }

  Future<AppSnapshot> _sync(SchoolProfile profile, AppSnapshot? current) async {
    final session = _sessionFor(profile);
    final snapshot = await session.sync(current);
    if (snapshot == null) {
      throw const LibrusException(LibrusErrorCode.sessionExpired);
    }
    if (!_profiles.any((p) => p.id == profile.id)) {
      throw StateError('Profile removed');
    }
    final withMessages =
        current != null &&
            snapshot.messagesError != null &&
            snapshot.profile.id == current.profile.id
        ? snapshot.copyWith(messages: current.messages)
        : snapshot;
    final result = _keepSent(
      _keepLaterWeeks(withMessages, current, clock.now()),
      current,
    );
    await _storeFor(profile.id).write(result);
    await _remember(profile, result, session);
    await _replaceStale(profile.id, result.profile.id);
    return result;
  }

  /// A profile moved from before profiles without its login, as when the
  /// phone's backup brought back the data but not the keychain, cannot sync.
  /// Once the user adds the student again, the new profile takes its place
  /// and its settings.
  Future<void> _replaceStale(String profileId, String studentId) async {
    final stale = [
      for (final saved in _profiles)
        if (saved.id != profileId &&
            saved.account.isEmpty &&
            saved.studentId == studentId)
          saved,
    ];
    if (stale.isEmpty) return;
    final preferences = await _preferences;
    for (final old in stale) {
      await _moveSetting(
        preferences,
        HomeworkDoneStore.keyFor(old.id),
        HomeworkDoneStore.keyFor(profileId),
      );
      for (final key in _profileSettingKeys) {
        await _moveSetting(
          preferences,
          ProfileStore.key(key, old.id),
          ProfileStore.key(key, profileId),
        );
      }
      await _forget(old);
    }
    final ids = {for (final old in stale) old.id};
    _profiles = List.unmodifiable([
      for (final saved in _profiles)
        if (!ids.contains(saved.id)) saved,
    ]);
    await _profileStore.write(_profiles);
    if (ids.contains(_activeId)) {
      _activeId = profileId;
      await _profileStore.writeActive(profileId);
    }
  }

  /// Fills in what the profile learns from its first syncs: its school, its
  /// student's id, and the student chosen for a profile from before
  /// profiles.
  Future<void> _remember(
    SchoolProfile profile,
    AppSnapshot snapshot,
    DiarySession session,
  ) async {
    final fetched = snapshot.profile;
    if (!fetched.connected) return;
    SchoolProfile learn(SchoolProfile saved) => saved.copyWith(
      name: saved.name.isEmpty ? fetched.name : null,
      school: fetched.school.isEmpty ? null : fetched.school,
      studentId: fetched.id,
      synergiaLogin:
          saved.synergiaLogin ??
          (saved.usesDownloadedPlugin ? null : session.studentKey),
    );
    final known = _profiles
        .where((saved) => saved.id == profile.id)
        .firstOrNull;
    // Saving reads the profiles again, which only a change is worth.
    if (known == null || learn(known) == known) return;
    await _changeProfile(profile.id, learn);
  }

  /// A sync does not fetch the Sent folder, so the one loaded earlier stays.
  AppSnapshot _keepSent(AppSnapshot fetched, AppSnapshot? previous) =>
      previous == null ||
          previous.profile.id != fetched.profile.id ||
          previous.sentMessages.isEmpty
      ? fetched
      : fetched.copyWith(sentMessages: previous.sentMessages);

  /// A sync fetches a single timetable week. Later weeks the app has already
  /// loaded stay, so the next lessons on the Today screen and in the home
  /// screen widget do not vanish after a sync once this week is over.
  AppSnapshot _keepLaterWeeks(
    AppSnapshot fetched,
    AppSnapshot? previous,
    DateTime now,
  ) {
    if (previous == null || previous.profile.id != fetched.profile.id) {
      return fetched;
    }
    final weekStart = librusSyncWeekStart(now);
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 7,
    );
    final later = previous.lessons.where(
      (lesson) => !lesson.start.isBefore(weekEnd),
    );
    if (later.isEmpty) return fetched;
    return fetched.copyWith(
      lessons: [...fetched.lessons, ...later]
        ..sort((a, b) => a.start.compareTo(b.start)),
    );
  }

  /// A background sync shortly after the app synced finds nothing new.
  static const backgroundPause = Duration(minutes: 20);

  /// The background check of the open profile. [parts] are what
  /// notifications are on for; the rest is kept from the saved snapshot
  /// instead of being downloaded. The app checks every profile with
  /// [fetchBackgroundSnapshots]; tests check one with this.
  @visibleForTesting
  Future<AppSnapshot?> fetchBackgroundSnapshot({Set<DiaryPart>? parts}) async {
    await _ensureReady();
    final profile = activeProfile;
    return profile == null ? null : _backgroundSnapshot(profile, parts);
  }

  /// The background check of every profile with notifications on. A profile
  /// that cannot be fetched is left out. When [partsFor] is given, each
  /// profile fetches only the diary parts its own notification settings need.
  /// When [timeout] is set (e.g. iOS BGAppRefreshTask budget), remaining
  /// profiles are skipped once the budget is exhausted. A download still
  /// running then is given up: it keeps nothing it brings, so the next check
  /// fetches it again and notifies of it.
  Future<List<(SchoolProfile, AppSnapshot)>> fetchBackgroundSnapshots({
    Set<DiaryPart>? parts,
    Set<DiaryPart>? Function(SchoolProfile profile)? partsFor,
    Duration? timeout,
  }) async {
    if (_demo != null) return const [];
    if (!await reloadAutoSyncOnOpen()) return const [];
    await loadProfiles(reload: true);
    final results = <(SchoolProfile, AppSnapshot)>[];
    final watch = timeout == null ? null : (Stopwatch()..start());
    var gaveUp = false;
    for (final profile in _profiles) {
      if (!profile.notify) continue;
      final profileParts = partsFor != null ? partsFor(profile) : parts;
      if (profileParts != null && profileParts.isEmpty) continue;
      Duration? remaining;
      if (timeout != null) {
        remaining = timeout - watch!.elapsed;
        if (remaining <= Duration.zero) break;
      }
      try {
        final call = _backgroundSnapshot(
          profile,
          profileParts,
          checkedAutoSync: true,
          abandoned: () => gaveUp,
        );
        final snapshot = remaining == null
            ? await call
            : await call.timeout(remaining);
        if (snapshot != null) results.add((profile, snapshot));
      } on TimeoutException {
        // Stop fetching further profiles once the OS time budget is spent.
        // Saving what the late download brings would skip its notifications.
        gaveUp = true;
        break;
      } on Object {
        // The next check tries again.
      }
    }
    return results;
  }

  /// The saved data of every profile with notifications on, for the test
  /// reminders.
  Future<List<(SchoolProfile, AppSnapshot)>> notifyingSnapshots() async {
    await _ensureReady();
    return [
      for (final profile in _profiles)
        if (profile.notify) (profile, await loadProfileSnapshot(profile.id)),
    ];
  }

  /// Writes a refreshed home widget payload for the Android [SiberiaApplication]
  /// listener when a headless WorkManager isolate has no [HomeWidgetChannel].
  Future<void> saveBackgroundWidgetPayload(
    String payload, {
    Map<String, String> profiles = const {},
  }) async {
    await (await _preferences).setString(
      HomeWidgetBridge.backgroundPayloadKey,
      jsonEncode({'payload': payload, 'profiles': profiles}),
    );
  }

  /// Writes the lesson notification's schedule for the Android
  /// [SiberiaApplication] listener, as a headless worker has no channel.
  Future<void> saveBackgroundLiveSchedule(String schedule) async {
    await (await _preferences).setString(
      LiveActivityBridge.backgroundScheduleKey,
      schedule,
    );
  }

  /// [abandoned] tells that the caller stopped waiting: then nothing is saved.
  Future<AppSnapshot?> _backgroundSnapshot(
    SchoolProfile profile,
    Set<DiaryPart>? parts, {
    bool checkedAutoSync = false,
    bool Function()? abandoned,
  }) async {
    if (_demo != null) return null;
    if (!checkedAutoSync && !await loadAutoSyncOnOpen()) return null;
    if (parts != null && parts.isEmpty) return null;
    final store = _storeFor(profile.id);
    final previous = await store.read();
    if (previous != null) {
      final sinceSync = clock.now().difference(previous.lastSync);
      if (!sinceSync.isNegative && sinceSync < backgroundPause) return null;
    }
    // Without a saved snapshot there is nothing to keep, so all of it comes.
    final wanted = previous == null ? null : parts;
    final session = _sessionFor(profile);
    final merged = await session.sync(previous, parts: wanted);
    if (merged == null) return null;
    final preserved =
        merged.messagesError != null &&
            previous != null &&
            previous.profile.id == merged.profile.id
        ? merged.copyWith(messages: previous.messages)
        : merged;
    // The app may have removed the profile while it was fetched.
    final stillThere = await _profileStore.read(reload: true);
    if (!stillThere.any((saved) => saved.id == profile.id)) return null;
    // Kept lessons already include the later weeks.
    final live = _keepSent(
      wanted == null || wanted.contains(DiaryPart.timetable)
          ? _keepLaterWeeks(preserved, previous, clock.now())
          : preserved,
      previous,
    );
    if (abandoned?.call() ?? false) return null;
    await store.write(live);
    await _remember(profile, live, session);
    return live;
  }

  Future<bool> loadAutoSyncOnOpen() async =>
      (await _preferences).getBool(_autoSyncKey) ?? true;

  /// Reloads preferences from disk before reading [loadAutoSyncOnOpen], for
  /// background isolates that may outlive foreground preference changes.
  Future<bool> reloadAutoSyncOnOpen() async {
    await (await _preferences).reload();
    return loadAutoSyncOnOpen();
  }

  Future<void> saveAutoSyncOnOpen(bool enabled) async =>
      (await _preferences).setBool(_autoSyncKey, enabled);

  /// Whether the iPhone shows the lesson Live Activity.
  Future<bool> loadLiveActivity() async =>
      (await _preferences).getBool(_liveActivityKey) ?? true;

  /// Like [loadLiveActivity], read from disk anew for background isolates.
  Future<bool> reloadLiveActivity() async {
    await (await _preferences).reload();
    return loadLiveActivity();
  }

  Future<void> saveLiveActivity(bool enabled) async =>
      (await _preferences).setBool(_liveActivityKey, enabled);

  /// Whether the sidebar of the desktop layout shows only its icons.
  Future<bool> loadSidebarFolded() async =>
      (await _preferences).getBool(_sidebarFoldedKey) ?? false;

  Future<void> saveSidebarFolded(bool folded) async =>
      (await _preferences).setBool(_sidebarFoldedKey, folded);

  /// Signs out of every profile: their data, settings and logins go.
  Future<AppSnapshot> logout() async {
    _demoAbsenceRequests.clear();
    _demoTodayNews.clear();
    if (_demo != null) {
      _demo = null;
      _demoProfiles = const [];
      _demoData.clear();
      _demoActive = null;
      return _emptySnapshot(_signedOutProfile);
    }
    await _ensureReady();
    final forgotten = _profiles;
    _profiles = const [];
    _activeId = null;
    await _profileStore.write(const []);
    await _profileStore.writeActive(null);
    for (final profile in forgotten) {
      await _forget(profile);
    }
    final owners = <String>{};
    for (final profile in forgotten) {
      if (owners.add(profile.account)) {
        await _diaries.forProfile(profile).forgetAccount(profile.account);
      }
    }
    await _logins.clear();
    await _references.clear();
    await clearCredential();
    final preferences = await _preferences;
    await preferences.remove(_legacyProfileKey);
    await preferences.remove(HomeworkDoneStore.key);
    await preferences.remove(_widgetProfileKey);
    await _legacySnapshots.clear();
    return _emptySnapshot(_signedOutProfile);
  }

  Future<void> clearCredential() => _secureStorage.delete(key: _credentialKey);

  Future<String?> loadLocale() async =>
      (await _preferences).getString(_localeKey);

  /// The logo event chosen in the debug menu for every launch, by name.
  Future<String?> loadBrandEventOverride() async =>
      (await _preferences).getString(_brandEventKey);

  Future<void> saveBrandEventOverride(String? name) async {
    final preferences = await _preferences;
    if (name == null) {
      await preferences.remove(_brandEventKey);
    } else {
      await preferences.setString(_brandEventKey, name);
    }
  }

  Future<void> saveLocale(String? languageCode) async {
    final preferences = await _preferences;
    if (languageCode == null) {
      await preferences.remove(_localeKey);
    } else {
      await preferences.setString(_localeKey, languageCode);
    }
  }

  Future<AttendanceChartStyle> loadAttendanceChartStyle() async {
    final saved = (await _preferences).getString(_attendanceChartStyleKey);
    return AttendanceChartStyle.values.firstWhere(
      (style) => style.name == saved,
      orElse: () => AttendanceChartStyle.ring,
    );
  }

  Future<void> saveAttendanceChartStyle(AttendanceChartStyle style) async =>
      (await _preferences).setString(_attendanceChartStyleKey, style.name);

  Future<AppColorMode> loadColorMode() async {
    final saved = (await _preferences).getString(_colorModeKey);
    return AppColorMode.values.firstWhere(
      (mode) => mode.name == saved,
      orElse: () => AppColorMode.system,
    );
  }

  Future<void> saveColorMode(AppColorMode mode) async =>
      (await _preferences).setString(_colorModeKey, mode.name);

  /// The grade average settings of the profile [profileId], or the open one.
  Future<GradeAverageSettings> loadGradeAverageSettings({
    String? profileId,
  }) async {
    await _ensureReady();
    final preferences = await _preferences;
    const defaults = GradeAverageSettings();
    double modifier(String key, double fallback) {
      final saved = preferences.getDouble(key);
      return GradeAverageSettings.modifierOptions.contains(saved)
          ? saved!
          : fallback;
    }

    return GradeAverageSettings(
      plus: modifier(_keyOf(_gradePlusKey, profileId), defaults.plus),
      minus: modifier(_keyOf(_gradeMinusKey, profileId), defaults.minus),
      weighted:
          preferences.getBool(_keyOf(_gradeWeightedKey, profileId)) ??
          defaults.weighted,
    );
  }

  Future<TimetableView> loadTimetableView() async {
    final saved = (await _preferences).getString(_timetableViewKey);
    return TimetableView.values.firstWhere(
      (view) => view.name == saved,
      orElse: () => TimetableView.timeline,
    );
  }

  Future<void> saveTimetableView(TimetableView view) async =>
      (await _preferences).setString(_timetableViewKey, view.name);

  Future<bool> loadMergeTimetableLessons() async =>
      (await _preferences).getBool(_mergeTimetableLessonsKey) ?? false;

  Future<void> saveMergeTimetableLessons(bool enabled) async =>
      (await _preferences).setBool(_mergeTimetableLessonsKey, enabled);

  Future<bool> loadShowTimetableBreaks() async =>
      (await _preferences).getBool(_showTimetableBreaksKey) ?? true;

  Future<void> saveShowTimetableBreaks(bool enabled) async =>
      (await _preferences).setBool(_showTimetableBreaksKey, enabled);

  Future<GradesView> loadGradesView() async {
    final saved = (await _preferences).getString(_gradesViewKey);
    return GradesView.values.firstWhere(
      (view) => view.name == saved,
      orElse: () => GradesView.compact,
    );
  }

  Future<void> saveGradesView(GradesView view) async =>
      (await _preferences).setString(_gradesViewKey, view.name);

  /// The homework marked done in the profile [profileId], or the open one.
  Future<Map<String, DateTime>> loadDoneHomework({String? profileId}) async {
    if (_demo != null) return _demoOf(profileId).doneHomework;
    await _ensureReady();
    return HomeworkDoneStore.read(
      await _preferences,
      key: _homeworkKey(profileId),
    );
  }

  Future<void> saveDoneHomework(
    Map<String, DateTime> marks, {
    String? profileId,
  }) async {
    if (_demo != null) {
      _demoOf(profileId).doneHomework = Map.of(marks);
      return;
    }
    await _ensureReady();
    await HomeworkDoneStore.write(
      await _preferences,
      marks,
      key: _homeworkKey(profileId),
    );
  }

  /// The homework marks of [profileId], or the open profile's; signed out,
  /// the base key.
  String _homeworkKey(String? profileId) {
    final id = profileId ?? _activeId;
    return id == null ? HomeworkDoneStore.key : HomeworkDoneStore.keyFor(id);
  }

  /// The Today layout the user arranged; null until they do.
  Future<TodayLayout?> loadTodayLayout() async {
    final saved = (await _preferences).getStringList(_todayLayoutKey);
    return saved == null ? null : TodayLayout.decode(saved);
  }

  /// The parent's name under an excuse note.
  Future<String> loadExcuseSignature() async =>
      (await _preferences).getString('excuse_signature_v1') ?? '';

  Future<void> saveExcuseSignature(String signature) async =>
      (await _preferences).setString('excuse_signature_v1', signature);

  Future<void> saveTodayLayout(TodayLayout layout) async =>
      (await _preferences).setStringList(_todayLayoutKey, layout.encode());

  /// The tiles of Today as the user arranged them; null until they do.
  Future<TodayTiles?> loadTodayTiles() async {
    final saved = (await _preferences).getStringList(_todayTilesKey);
    return saved == null ? null : TodayTiles.decode(saved);
  }

  Future<void> saveTodayTiles(TodayTiles tiles) async =>
      (await _preferences).setStringList(_todayTilesKey, tiles.encode());

  Future<Map<String, String>> loadSubjectShortNames() async {
    await _ensureReady();
    return _shortNames(_ownKey(_subjectShortNamesKey));
  }

  /// The subject short names of the profile [profileId], open or not.
  Future<Map<String, String>> loadSubjectShortNamesOf(String profileId) async {
    await _ensureReady();
    return _shortNames(ProfileStore.key(_subjectShortNamesKey, profileId));
  }

  Future<Map<String, String>> _shortNames(String key) async {
    final raw = (await _preferences).getString(key);
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String)
            entry.key.toString(): entry.value as String,
      };
    } on FormatException {
      return const {};
    }
  }

  Future<void> saveSubjectShortNames(
    Map<String, String> names, {
    String? profileId,
  }) async {
    await _ensureReady();
    await (await _preferences).setString(
      _keyOf(_subjectShortNamesKey, profileId),
      jsonEncode(names),
    );
  }

  Future<void> saveGradeAverageSettings(
    GradeAverageSettings settings, {
    String? profileId,
  }) async {
    await _ensureReady();
    final preferences = await _preferences;
    await preferences.setDouble(
      _keyOf(_gradePlusKey, profileId),
      settings.plus,
    );
    await preferences.setDouble(
      _keyOf(_gradeMinusKey, profileId),
      settings.minus,
    );
    await preferences.setBool(
      _keyOf(_gradeWeightedKey, profileId),
      settings.weighted,
    );
  }

  Future<bool> loadOnboardingDone() async =>
      (await _preferences).getBool(_onboardingKey) ?? false;

  Future<void> saveOnboardingDone() async =>
      (await _preferences).setBool(_onboardingKey, true);

  /// The profile the widgets show: the one the user chose, while the phone
  /// has it, or else the first. Null without profiles.
  Future<String?> loadWidgetProfile() async {
    await _ensureReady();
    final saved = (await _preferences).getString(_widgetProfileKey);
    if (_profiles.any((profile) => profile.id == saved)) return saved;
    return _profiles.isEmpty ? null : _profiles.first.id;
  }

  Future<void> saveWidgetProfile(String profileId) async {
    if (_demo != null) return;
    await (await _preferences).setString(_widgetProfileKey, profileId);
  }

  Future<AppDesign> loadDesign() async {
    final saved = (await _preferences).getString(_designKey);
    return AppDesign.values.firstWhere(
      (design) => design.name == saved,
      orElse: () => AppDesign.glass,
    );
  }

  Future<void> saveDesign(AppDesign design) async =>
      (await _preferences).setString(_designKey, design.name);

  /// Whether the Expressive design takes the wallpaper's colours where the
  /// phone has them. On unless turned off.
  Future<bool> loadUseWallpaperColors() async =>
      (await _preferences).getBool(_wallpaperColorsKey) ?? true;

  Future<void> saveUseWallpaperColors(bool enabled) async =>
      (await _preferences).setBool(_wallpaperColorsKey, enabled);

  /// How tinted the drawn glass is, from 0 to 1: halfway unless the user
  /// moved it.
  Future<double> loadGlassDensity() async =>
      ((await _preferences).getDouble(_glassDensityKey) ?? 0.5).clamp(0, 1);

  Future<void> saveGlassDensity(double density) async =>
      (await _preferences).setDouble(_glassDensityKey, density);

  /// How much of the glass this phone draws, by name, as this build of
  /// the app found it; null for a new build, which starts with all of it.
  Future<String?> loadGlassTier() async {
    final preferences = await _preferences;
    if (preferences.getString(_glassTierBuildKey) != _build) {
      return null;
    }
    return preferences.getString(_glassTierKey);
  }

  Future<void> saveGlassTier(String tier) async {
    final preferences = await _preferences;
    await preferences.setString(_glassTierKey, tier);
    await preferences.setString(_glassTierBuildKey, _build);
  }

  /// This build of the app: its version and its commit.
  static String get _build => '${AppBuildInfo.version}+${AppBuildInfo.commit}';

  Future<bool> loadGlassSolid() async =>
      (await _preferences).getBool(_glassSolidKey) ?? false;

  Future<void> saveGlassSolid(bool solid) async =>
      (await _preferences).setBool(_glassSolidKey, solid);

  Future<String?> fetchLatestReleaseVersion() async {
    if (_demo != null) return null;
    try {
      final response = await _githubClient.get<Object?>(_latestReleaseUrl);
      final data = response.data;
      if (data is! Map) return null;
      final tag = data['tag_name']?.toString().trim();
      return tag == null || tag.isEmpty ? null : tag;
    } on Object {
      return null;
    }
  }

  Future<Directory> _updateFolder() async =>
      Directory('${(await _updateCache()).path}/updates');

  /// Downloads release [tag]'s APK for this phone, the 64-bit ARM one when
  /// [arm64], into the updates folder. Gives the file, or null when it could
  /// not be downloaded, is not the file the release lists, or was
  /// cancelled. A file already there that matches is given again, so
  /// opening the installer a second time downloads nothing.
  Future<File?> downloadUpdate(
    String tag, {
    required bool arm64,
    void Function(int received, int total)? onProgress,
  }) async {
    if (_demo != null) return null;
    final cancel = _updateDownload = CancelToken();
    try {
      final response = await _githubClient.get<Object?>(
        '$_releaseByTagUrl${Uri.encodeComponent(tag)}',
        cancelToken: cancel,
      );
      final data = response.data;
      if (data is! Map) return null;
      final apk = pickUpdateApk(data['assets'], arm64: arm64);
      if (apk == null) return null;
      final folder = await _updateFolder();
      final file = File('${folder.path}/${apk.name}');
      if (await _isUpdate(file, apk)) return file;
      if (await folder.exists()) await folder.delete(recursive: true);
      await folder.create(recursive: true);
      await _githubClient.download(
        apk.url,
        file.path,
        cancelToken: cancel,
        onReceiveProgress: (received, total) =>
            onProgress?.call(received, total > 0 ? total : apk.size),
        options: Options(
          // Between two pieces of the file, not for all of it.
          receiveTimeout: const Duration(seconds: 30),
          headers: const {'Accept': 'application/octet-stream'},
        ),
      );
      if (await _isUpdate(file, apk)) return file;
      if (await file.exists()) await file.delete();
      return null;
    } on Object {
      return null;
    } finally {
      if (identical(_updateDownload, cancel)) _updateDownload = null;
    }
  }

  /// Stops [downloadUpdate], which then gives null.
  void cancelUpdateDownload() => _updateDownload?.cancel();

  /// Deletes a downloaded update: once installed, or left from before.
  Future<void> clearUpdateDownloads() async {
    if (_updateDownload != null) return;
    try {
      final folder = await _updateFolder();
      if (await folder.exists()) await folder.delete(recursive: true);
    } on Object {
      // Best effort: the system clears the cache when it needs room.
    }
  }

  /// Whether [file] is [apk] whole: its size, and its SHA-256 where GitHub
  /// gives one. Android checks the signature itself when installing.
  static Future<bool> _isUpdate(File file, UpdateApk apk) async {
    if (!await file.exists() || await file.length() != apk.size) return false;
    final expected = apk.sha256;
    if (expected == null) return true;
    return (await sha256.bind(file.openRead()).first).toString() == expected;
  }

  /// Forgets the app settings, every profile's grade average settings
  /// among them; the profiles, their data and subject short names are kept.
  Future<void> resetPreferences() async {
    await _ensureReady();
    final preferences = await _preferences;
    for (final key in [
      _localeKey,
      _attendanceChartStyleKey,
      _designKey,
      _colorModeKey,
      for (final base in const [
        _gradePlusKey,
        _gradeMinusKey,
        _gradeWeightedKey,
      ]) ...[
        base,
        for (final profile in _profiles) ProfileStore.key(base, profile.id),
      ],
      _timetableViewKey,
      _mergeTimetableLessonsKey,
      _showTimetableBreaksKey,
      _messageListStyleKey,
      _gradesViewKey,
      _todayLayoutKey,
      _todayTilesKey,
      _autoSyncKey,
      _wallpaperColorsKey,
      _glassDensityKey,
      _glassSolidKey,
    ]) {
      await preferences.remove(key);
    }
  }

  Future<String?> loadDismissedUpdateVersion() async =>
      (await _preferences).getString(_dismissedUpdateKey);

  Future<void> dismissUpdatesForVersion(String version) async {
    await (await _preferences).setString(_dismissedUpdateKey, version);
  }

  /// Who the profile [profileId], or the open one, can write to.
  /// How Librus answers [endpoints] for the open profile, for the debug
  /// menu; nothing for a demo or another diary.
  Future<List<String>> probeLibrus(List<String> endpoints) async {
    if (_demo != null) return const ['Demo: no Librus.'];
    await _ensureReady();
    final session = _sessionFor(_requireActive());
    if (session is! LibrusProbing) return const ['Not a Librus diary.'];
    return (session as LibrusProbing).probe(endpoints);
  }

  /// Asks Librus once, for the debug menu, with an empty body, what an
  /// excuse note needs.
  Future<List<String>> probeLibrusSend() async {
    if (_demo != null) return const ['Demo: no Librus.'];
    await _ensureReady();
    final session = _sessionFor(_requireActive());
    if (session is! LibrusProbing) return const ['Not a Librus diary.'];
    return (session as LibrusProbing).probeSend();
  }

  /// Asks Librus, for the debug menu, which names a note's dates go by,
  /// with dates it cannot keep.
  Future<List<String>> probeLibrusFields() async {
    if (_demo != null) return const ['Demo: no Librus.'];
    await _ensureReady();
    final session = _sessionFor(_requireActive());
    if (session is! LibrusProbing) return const ['Not a Librus diary.'];
    return (session as LibrusProbing).probeSendFields();
  }

  /// The excuse notes the diary's own module keeps for the profile
  /// [profileId], or the open one; none for a diary without such a module.
  Future<List<SchoolJustification>> fetchJustifications({
    String? profileId,
  }) async {
    if (_demo != null) return const [];
    await _ensureReady();
    final session = _sessionFor(_accountOf(profileId));
    if (session is! JustificationSource) return const [];
    return (session as JustificationSource).justifications();
  }

  Future<List<MessageRecipient>> fetchMessageRecipients({
    String? profileId,
  }) async {
    if (_demo != null) return DemoData.recipients;
    await _ensureReady();
    final profile = _accountOf(profileId);
    return _sessionFor(profile).recipients();
  }

  /// Sends a message from the profile [profileId], or the open one, and
  /// puts it at the top of its saved Sent folder.
  Future<SchoolMessage> sendMessage({
    required List<MessageRecipient> recipients,
    required String subject,
    required String body,
    String? profileId,
  }) async {
    if (_demo != null) {
      return _demoOf(profileId)
          .sendMessage(recipients: recipients, subject: subject, body: body);
    }
    await _ensureReady();
    final profile = _accountOf(profileId);
    final names = {
      for (final recipient in recipients) recipient.id: recipient.name,
    };
    final id = await _sessionFor(profile)
        .send(recipients: recipients, subject: subject, body: body);
    final message = SchoolMessage(
      id: id,
      sender: '',
      subject: subject.trim(),
      preview: body.trim(),
      receivedAt: clock.now(),
      sent: true,
      recipients: names.values.toList(growable: false),
      recipientRead: false,
    );
    await _updateCached(profile.id, (cached) => cached.withSent(message));
    return message;
  }

  /// The Sent folder of the profile [profileId], or the open one.
  Future<List<SchoolMessage>> fetchSentMessages({String? profileId}) async {
    if (_demo != null) return _demoOf(profileId).snapshot.sentMessages;
    await _ensureReady();
    final profile = _accountOf(profileId);
    final folder = await _sessionFor(profile).sent();
    await _updateCached(profile.id, (cached) {
      final updated = cached.copyWith(sentMessages: folder.messages);
      if (folder.providerData.isEmpty) return updated;
      final raw =
          jsonDecode(SnapshotCache.encode(updated)) as Map<String, dynamic>;
      raw['providerData'] = {...cached.providerData, ...folder.providerData};
      return SnapshotCache.decode(jsonEncode(raw))!;
    });
    return folder.messages;
  }

  Future<void> deleteMessage(SchoolMessage message, {String? profileId}) async {
    if (_demo != null) {
      final demo = _demoOf(profileId);
      demo.snapshot = demo.snapshot.withoutMessage(message);
      return;
    }
    await _ensureReady();
    final profile = _accountOf(profileId);
    await _sessionFor(profile).deleteMessage(message);
    await _updateCached(profile.id, (cached) => cached.withoutMessage(message));
  }

  /// Opens [message] of the profile [profileId], or the open one.
  Future<SchoolMessageContent> fetchMessageContent(
    SchoolMessage message, {
    String? profileId,
  }) async {
    if (_demo != null) return _demoOf(profileId).openMessage(message);
    await _ensureReady();
    final profile = _accountOf(profileId);
    final content = await _sessionFor(profile)
        .message(message, await loadProfileSnapshot(profile.id));
    await _updateCached(
      profile.id,
      (cached) => cached.withOpened(message, content),
    );
    return content;
  }

  /// Changes the saved snapshot of the profile [profileId], if the phone
  /// still has it: the user may have switched profiles meanwhile, and the
  /// change still belongs to that profile's data.
  Future<void> _updateCached(
    String profileId,
    AppSnapshot Function(AppSnapshot cached) change,
  ) async {
    if (!_profiles.any((profile) => profile.id == profileId)) return;
    final store = _storeFor(profileId);
    final cached = await store.read();
    if (cached != null) await store.write(change(cached));
  }

  Future<Uri> fetchMessageAttachmentUrl({
    required String messageId,
    required String attachmentId,
    String? profileId,
  }) async {
    if (_demo != null) {
      throw UnsupportedError('Demo messages have no attachments.');
    }
    await _ensureReady();
    final profile = _accountOf(profileId);
    return _sessionFor(profile)
        .attachment(messageId: messageId, attachmentId: attachmentId);
  }

  /// The lessons of the week of [day] of the profile [profileId], or the
  /// open one.
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async {
    if (_demo != null) return _demoOf(profileId).timetableWeek(day);
    await _ensureReady();
    final profile = _accountOf(profileId);
    return _sessionFor(profile).timetable(day);
  }

  AppSnapshot _emptySnapshot(StudentProfile profile) => AppSnapshot(
    profile: profile,
    lessons: const [],
    grades: const [],
    events: const [],
    messages: const [],
    attendance: const [],
    announcements: const [],
    notices: const [],
    lastSync: DateTime.fromMillisecondsSinceEpoch(0),
  );
}

const _signedOutProfile = StudentProfile(
  id: 'signed-out',
  name: 'SiberiaGB',
  school: '',
  provider: 'Signed out',
);
