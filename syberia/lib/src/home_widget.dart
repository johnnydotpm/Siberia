import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'domain/models.dart';
import 'l10n/app_localizations.dart';

/// How far ahead the widget knows the timetable. It picks the current and
/// next lesson from the clock itself, so it stays right between syncs.
const homeWidgetHorizon = Duration(days: 14);
const homeWidgetMaxLessons = 60;

/// The data the home screen widgets on iOS and Android read: today's and
/// upcoming lessons and the labels to show, already translated in the app's
/// language. Today's past lessons are included so the widget can tell a break
/// from the start of the day and show the day's progress.
///
/// The other iOS widgets read the rest: tests and homework ahead, the lucky
/// number, recent grades and the average, unread mail, attendance and the
/// next days off. [average] counts the grades as the app does, and homework
/// in [doneHomework] is left out.
String buildHomeWidgetPayload(
  AppSnapshot data,
  DateTime now,
  AppLocalizations l10n, {
  Map<String, String> shortNames = const {},
  GradeAverageSettings average = const GradeAverageSettings(),
  Set<String> doneHomework = const {},
}) {
  final today = DateTime(now.year, now.month, now.day);
  final until = now.add(homeWidgetHorizon);
  final lessons =
      data.lessons
          .where(
            (lesson) =>
                !lesson.cancelled &&
                lesson.end.isAfter(today) &&
                lesson.start.isBefore(until),
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  return jsonEncode({
    'v': 1,
    'generatedAt': now.millisecondsSinceEpoch,
    // Weekday names on the widget follow the app's language, not the phone's.
    'locale': l10n.locale.languageCode,
    'labels': {
      'now': l10n.text('widgetNow'),
      'next': l10n.text('widgetNext'),
      'break': l10n.text('widgetBreak'),
      'tomorrow': l10n.text('widgetTomorrow'),
      'substitution': l10n.text('substitution'),
      'startsIn': l10n.text('widgetStartsIn'),
      'endsIn': l10n.text('widgetEndsIn'),
      'lessonsFew': l10n.text('widgetLessonsFew'),
      'lessonsMany': l10n.text('widgetLessonsMany'),
      'noLessons': l10n.text('widgetNoLessons'),
      'openApp': l10n.text('widgetOpenApp'),
      'today': l10n.text('widgetToday'),
      'lessonOf': l10n.text('widgetLessonOf'),
      'until': l10n.text('widgetUntil'),
      'freeTomorrow': l10n.text('widgetFreeTomorrow'),
      'tests': l10n.text('widgetTests'),
      'noTests': l10n.text('widgetNoTests'),
      'homework': l10n.text('widgetHomework'),
      'noHomework': l10n.text('widgetNoHomework'),
      'toDo': l10n.text('widgetToDo'),
      'lucky': l10n.text('widgetLucky'),
      'noLucky': l10n.text('widgetNoLucky'),
      'grades': l10n.text('widgetGrades'),
      'noGrades': l10n.text('widgetNoGrades'),
      'newGrades': l10n.text('widgetNewGrades'),
      'average': l10n.text('widgetAverage'),
      'lowest': l10n.text('widgetLowest'),
      'weekChange': l10n.text('widgetWeekChange'),
      'messages': l10n.text('widgetMessages'),
      'allRead': l10n.text('widgetAllRead'),
      'announcements': l10n.text('widgetAnnouncements'),
      'untilBreak': l10n.text('widgetUntilBreak'),
      'onBreak': l10n.text('widgetOnBreak'),
      'daysOff': l10n.text('widgetDaysOff'),
      'noBreaks': l10n.text('widgetNoBreaks'),
      'daysOne': l10n.text('widgetDaysOne'),
      'daysFew': l10n.text('widgetDaysFew'),
      'daysMany': l10n.text('widgetDaysMany'),
      'attendance': l10n.text('widgetAttendance'),
      'unexcused': l10n.text('widgetUnexcused'),
      'allExcused': l10n.text('widgetAllExcused'),
    },
    'lessons': [
      for (final lesson in lessons.take(homeWidgetMaxLessons))
        {
          'subject': displaySubject(lesson.subject, shortNames),
          'room': lesson.room,
          'teacher': lesson.teacher,
          'start': lesson.start.millisecondsSinceEpoch,
          'end': lesson.end.millisecondsSinceEpoch,
          'substitution': lesson.substitution,
        },
    ],
    'tests': _upcoming(data, EventKind.exam, today, shortNames, const {}),
    'homework': _upcoming(
      data,
      EventKind.homework,
      today,
      shortNames,
      doneHomework,
    ),
    'lucky': ?_lucky(data.luckyNumbers, today),
    'grades': _recentGrades(data.grades, average, shortNames),
    'average': ?_averages(data.grades, average, now, shortNames),
    'mail': _mail(data),
    'attendance': ?_attendance(data.attendance),
    'breaks': _breaks(data.freeDays, today),
  });
}

const homeWidgetMaxEvents = 8;
const homeWidgetMaxGrades = 6;
const homeWidgetMaxBreaks = 4;

/// How far ahead the tests and homework widgets look.
const homeWidgetEventHorizon = Duration(days: 28);

int _dayMs(DateTime date) =>
    DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;

/// Tests or homework from [today] on, soonest first.
List<Map<String, Object?>> _upcoming(
  AppSnapshot data,
  EventKind kind,
  DateTime today,
  Map<String, String> shortNames,
  Set<String> done,
) {
  final until = today.add(homeWidgetEventHorizon);
  final events =
      data.events
          .where(
            (event) =>
                event.kind == kind &&
                !event.date.isBefore(today) &&
                event.date.isBefore(until) &&
                !done.contains(event.id),
          )
          .toList()
        ..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          if (byDate != 0) return byDate;
          return (a.lessonNumber ?? 99).compareTo(b.lessonNumber ?? 99);
        });
  return [
    for (final event in events.take(homeWidgetMaxEvents))
      {
        'subject': displaySubject(event.subject, shortNames),
        'title': event.title,
        'type': event.typeLabel,
        'day': _dayMs(event.date),
        'lesson': ?event.lessonNumber,
      },
  ];
}

/// Today's lucky number, or the next one the school has given.
Map<String, Object>? _lucky(List<LuckyNumber> numbers, DateTime today) {
  final ahead = numbers.where((number) => !number.day.isBefore(today)).toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  if (ahead.isEmpty) return null;
  return {'number': ahead.first.number, 'day': _dayMs(ahead.first.day)};
}

List<Map<String, Object?>> _recentGrades(
  List<Grade> grades,
  GradeAverageSettings average,
  Map<String, String> shortNames,
) {
  final recent = [...grades]..sort((a, b) => b.date.compareTo(a.date));
  return [
    for (final grade in recent.take(homeWidgetMaxGrades))
      {
        'subject': displaySubject(grade.subject, shortNames),
        'value': grade.value,
        'n': ?average.valueOf(grade.value),
        'day': _dayMs(grade.date),
      },
  ];
}

/// The mean of the subjects' averages in the latest semester, what it was a
/// week ago, and the subject with the lowest average.
Map<String, Object?>? _averages(
  List<Grade> grades,
  GradeAverageSettings average,
  DateTime now,
  Map<String, String> shortNames,
) {
  final counted = grades.where((grade) => average.valueOf(grade.value) != null);
  if (counted.isEmpty) return null;
  final semester = counted
      .map((grade) => grade.semester)
      .reduce((a, b) => a > b ? a : b);
  final ofSemester = [
    for (final grade in counted)
      if (grade.semester == semester) grade,
  ];
  Map<String, double> bySubject(Iterable<Grade> grades) {
    final subjects = <String, List<Grade>>{};
    for (final grade in grades) {
      subjects.putIfAbsent(grade.subject, () => []).add(grade);
    }
    return {
      for (final entry in subjects.entries)
        entry.key: ?average.average(entry.value),
    };
  }

  double? mean(Map<String, double> subjects) => subjects.isEmpty
      ? null
      : subjects.values.reduce((a, b) => a + b) / subjects.length;

  final current = bySubject(ofSemester);
  final overall = mean(current);
  if (overall == null) return null;
  final weekAgo = now.subtract(const Duration(days: 7));
  final before = mean(
    bySubject(ofSemester.where((grade) => grade.date.isBefore(weekAgo))),
  );
  final lowest = current.entries.reduce((a, b) => a.value <= b.value ? a : b);
  return {
    'overall': overall,
    'weekAgo': ?before,
    'semester': semester,
    'lowestSubject': displaySubject(lowest.key, shortNames),
    'lowest': lowest.value,
  };
}

Map<String, Object?> _mail(AppSnapshot data) {
  final unread = data.messages.where((message) => message.unread).toList()
    ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
  final latest = unread.isEmpty
      ? null
      : {
          'sender': unread.first.sender,
          'subject': unread.first.subject,
          'at': unread.first.receivedAt.millisecondsSinceEpoch,
        };
  return {
    'unread': unread.length,
    'announcements': data.announcements
        .where((announcement) => !announcement.read)
        .length,
    'latest': ?latest,
  };
}

Map<String, Object>? _attendance(List<AttendanceRecord> records) {
  if (records.isEmpty) return null;
  final present = records.where((record) => record.isPresence).length;
  return {
    'percent': present * 100 / records.length,
    'unexcused': records
        .where((record) => record.kind == AttendanceKind.absent)
        .length,
  };
}

/// Days off for the whole school or class from [today] on. Stretches a
/// weekend apart are one break.
List<Map<String, Object?>> _breaks(List<FreeDay> days, DateTime today) {
  final whole =
      days
          .where(
            (day) =>
                day.wholeDays &&
                !DateTime(
                  day.to.year,
                  day.to.month,
                  day.to.day,
                ).isBefore(today),
          )
          .toList()
        ..sort((a, b) => a.from.compareTo(b.from));
  final merged = <({String name, DateTime from, DateTime to})>[];
  for (final day in whole) {
    final from = DateTime(day.from.year, day.from.month, day.from.day);
    final to = DateTime(day.to.year, day.to.month, day.to.day);
    final last = merged.isEmpty ? null : merged.last;
    if (last != null && from.difference(last.to).inDays <= 3) {
      merged[merged.length - 1] = (
        name: last.name.isNotEmpty ? last.name : day.name,
        from: last.from,
        to: to.isAfter(last.to) ? to : last.to,
      );
    } else {
      merged.add((name: day.name, from: from, to: to));
    }
  }
  return [
    for (final item in merged.take(homeWidgetMaxBreaks))
      {
        'name': item.name,
        'from': item.from.millisecondsSinceEpoch,
        'to': item.to.millisecondsSinceEpoch,
      },
  ];
}

/// The student's short name for [subject], or the subject with a capital
/// first letter: some schools write every subject in lower case.
String displaySubject(String subject, Map<String, String> shortNames) {
  final short = shortNames[subject]?.trim() ?? '';
  if (short.isNotEmpty) return short;
  if (subject.isEmpty) return subject;
  return subject[0].toUpperCase() + subject.substring(1);
}

/// The look of one widget.
enum HomeWidgetTheme { brand, system, light, dark, black, translucent }

/// What one Android home screen widget looks like and shows.
/// The iOS widget uses a fixed presentation.
@immutable
class HomeWidgetConfig {
  const HomeWidgetConfig({
    this.theme = HomeWidgetTheme.brand,
    this.showRoom = true,
    this.showTeacher = false,
    this.showNextLessons = true,
    this.showCountdown = true,
    this.showProgress = true,
    this.highlightSubstitutions = true,
    this.mergeDoubleLessons = true,
    this.profileId,
  });

  factory HomeWidgetConfig.fromJson(Map<String, Object?> json) {
    const defaults = HomeWidgetConfig();
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key]! as bool : fallback;
    return HomeWidgetConfig(
      theme: HomeWidgetTheme.values.firstWhere(
        (theme) => theme.name == json['theme'],
        orElse: () => defaults.theme,
      ),
      showRoom: flag('showRoom', defaults.showRoom),
      showTeacher: flag('showTeacher', defaults.showTeacher),
      showNextLessons: flag('showNextLessons', defaults.showNextLessons),
      showCountdown: flag('showCountdown', defaults.showCountdown),
      showProgress: flag('showProgress', defaults.showProgress),
      highlightSubstitutions: flag(
        'highlightSubstitutions',
        defaults.highlightSubstitutions,
      ),
      mergeDoubleLessons: flag(
        'mergeDoubleLessons',
        defaults.mergeDoubleLessons,
      ),
      profileId: json['profileId'] is String && json['profileId'] != ''
          ? json['profileId']! as String
          : null,
    );
  }

  final HomeWidgetTheme theme;
  final bool showRoom;
  final bool showTeacher;
  final bool showNextLessons;
  final bool showCountdown;
  final bool showProgress;
  final bool highlightSubstitutions;
  final bool mergeDoubleLessons;

  /// The profile whose lessons the widget shows; null for the one chosen
  /// for widgets in the app.
  final String? profileId;

  Map<String, Object> toJson() => {
    'theme': theme.name,
    'showRoom': showRoom,
    'showTeacher': showTeacher,
    'showNextLessons': showNextLessons,
    'showCountdown': showCountdown,
    'showProgress': showProgress,
    'highlightSubstitutions': highlightSubstitutions,
    'mergeDoubleLessons': mergeDoubleLessons,
    'profileId': ?profileId,
  };

  HomeWidgetConfig copyWith({
    HomeWidgetTheme? theme,
    bool? showRoom,
    bool? showTeacher,
    bool? showNextLessons,
    bool? showCountdown,
    bool? showProgress,
    bool? highlightSubstitutions,
    bool? mergeDoubleLessons,
    String? profileId,
  }) => HomeWidgetConfig(
    theme: theme ?? this.theme,
    showRoom: showRoom ?? this.showRoom,
    showTeacher: showTeacher ?? this.showTeacher,
    showNextLessons: showNextLessons ?? this.showNextLessons,
    showCountdown: showCountdown ?? this.showCountdown,
    showProgress: showProgress ?? this.showProgress,
    highlightSubstitutions:
        highlightSubstitutions ?? this.highlightSubstitutions,
    mergeDoubleLessons: mergeDoubleLessons ?? this.mergeDoubleLessons,
    profileId: profileId ?? this.profileId,
  );

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetConfig &&
      other.theme == theme &&
      other.showRoom == showRoom &&
      other.showTeacher == showTeacher &&
      other.showNextLessons == showNextLessons &&
      other.showCountdown == showCountdown &&
      other.showProgress == showProgress &&
      other.highlightSubstitutions == highlightSubstitutions &&
      other.mergeDoubleLessons == mergeDoubleLessons &&
      other.profileId == profileId;

  @override
  String toString() => 'HomeWidgetConfig(${toJson()})';

  @override
  int get hashCode => Object.hash(
    theme,
    showRoom,
    showTeacher,
    showNextLessons,
    showCountdown,
    showProgress,
    highlightSubstitutions,
    mergeDoubleLessons,
    profileId,
  );
}

/// A widget the student has placed on the Android home screen.
@immutable
class PlacedHomeWidget {
  const PlacedHomeWidget({required this.id, this.width = 0, this.height = 0});

  final int id;

  /// Its size in dp, 0 when the launcher has not reported one.
  final int width;
  final int height;
}

/// Whether the iOS widget can read what the app writes.
@immutable
class HomeWidgetStatus {
  const HomeWidgetStatus({required this.shared, this.group});

  /// False when the tool that signed the app left the app and the widget
  /// without a common app group.
  final bool shared;
  final String? group;
}

/// Talks to the native widget code. Where there is no widget (web, desktop,
/// tests) every call quietly does nothing.
class HomeWidgetBridge {
  const HomeWidgetBridge();

  static const _channel = MethodChannel('siberia/home_widget');

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Whether widgets have per-widget settings in the app (Android only).
  bool get configurableInApp =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// SharedPreferences key used by headless Android background workers when
  /// [MainActivity]'s MethodChannel is not attached. SiberiaApplication.kt
  /// reads it from the FlutterSharedPreferences file, so it must be written
  /// with the legacy SharedPreferences API, never SharedPreferencesAsync.
  static const backgroundPayloadKey = 'background_widget_payload_v1';

  /// Gives the widgets [payload], the lessons of the profile chosen for
  /// widgets. On Android each widget can show another profile, so
  /// [profiles] holds every profile's lessons by its id.
  Future<void> update(
    String payload, {
    Map<String, String> profiles = const {},
  }) async {
    await tryUpdate(payload, profiles: profiles);
  }

  /// Like [update], returning true when the native widget channel accepted the
  /// update and false when unavailable (e.g. a headless Android worker).
  Future<bool> tryUpdate(
    String payload, {
    Map<String, String> profiles = const {},
  }) => _invokeOk('update', {
    'payload': payload,
    if (configurableInApp) 'profiles': profiles,
  });

  Future<void> clear() => _invoke<void>('clear');

  Future<List<PlacedHomeWidget>> placedWidgets() async {
    if (!configurableInApp) return const [];
    final raw = await _invoke<List<Object?>>('placedWidgets') ?? const [];
    return [
      for (final item in raw.whereType<Map<Object?, Object?>>())
        PlacedHomeWidget(
          id: (item['id'] as num?)?.toInt() ?? 0,
          width: (item['width'] as num?)?.toInt() ?? 0,
          height: (item['height'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  Future<HomeWidgetConfig> loadConfig(int id) async {
    final raw = await _invoke<String>('loadConfig', {'id': id});
    if (raw == null) return const HomeWidgetConfig();
    try {
      return HomeWidgetConfig.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } on FormatException {
      return const HomeWidgetConfig();
    }
  }

  /// The theme of the widgets nobody has set up (Android only); those on
  /// the home screen are drawn again in it.
  Future<void> setDefaultTheme(HomeWidgetTheme theme) async {
    if (!configurableInApp) return;
    await _invoke<void>('setDefaultTheme', {'theme': theme.name});
  }

  Future<void> saveConfig(int id, HomeWidgetConfig config) => _invoke<void>(
    'saveConfig',
    {'id': id, 'config': jsonEncode(config.toJson())},
  );

  /// Whether the iOS widget can get the app's data, or null where there is
  /// nothing to tell (Android, web, tests).
  Future<HomeWidgetStatus?> status() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
    final raw = await _invoke<Map<Object?, Object?>>('status');
    if (raw == null) return null;
    return HomeWidgetStatus(
      shared: raw['shared'] == true,
      group: raw['group'] as String?,
    );
  }

  /// Whether the launcher can place the widget when asked (Android 8+).
  Future<bool> canPinWidget() async =>
      configurableInApp && (await _invoke<bool>('canPinWidget') ?? false);

  /// Asks the launcher to place the widget; it shows its own dialog. False
  /// when it would not.
  Future<bool> pinWidget() async =>
      configurableInApp && (await _invoke<bool>('pinWidget') ?? false);

  /// Whether the widget can take its colours from the wallpaper (Android 12+).
  Future<bool> dynamicColorsSupported() async =>
      await _invoke<bool>('dynamicColorsSupported') ?? false;

  /// The widget the launcher asked to set up, when the app was opened for
  /// that rather than from its icon.
  Future<int?> configuringWidgetId() => _invoke<int>('configuringWidgetId');

  /// Closes the setup screen the launcher opened, keeping the widget.
  Future<void> finishConfiguring() => _invoke<void>('finishConfiguring');

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      // Builds without the native widget code have nothing to update.
      return null;
    } on PlatformException {
      // A widget that cannot be refreshed must not disturb the app.
      return null;
    }
  }

  Future<bool> _invokeOk(String method, [Object? arguments]) async {
    if (!_supported) return false;
    try {
      await _channel.invokeMethod<void>(method, arguments);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
