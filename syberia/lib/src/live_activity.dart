import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'domain/models.dart';
import 'home_widget.dart' show displaySubject;
import 'l10n/app_localizations.dart';

/// How long before the first lesson the Live Activity starts counting down.
const liveActivityLead = Duration(hours: 1);

/// What the lesson Live Activity on the iPhone shows at [now]: the lesson
/// going on, or in a break the one coming, with the time to count down to
/// and the lesson after it. Null when there is nothing to show today: no
/// lessons, the last one over, or the first more than [liveActivityLead]
/// away. iOS cannot read the clock for it, so the app writes it again at
/// [LiveLessonState.to].
LiveLessonState? buildLiveLessonState(
  AppSnapshot data,
  DateTime now,
  AppLocalizations l10n, {
  Map<String, String> shortNames = const {},
}) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final lessons =
      data.lessons
          .where(
            (lesson) =>
                !lesson.cancelled &&
                !lesson.start.isBefore(today) &&
                lesson.start.isBefore(tomorrow),
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  if (lessons.isEmpty) return null;
  final dayStart = lessons.first.start;
  final dayEnd = lessons
      .map((lesson) => lesson.end)
      .reduce((a, b) => a.isAfter(b) ? a : b);
  if (!now.isBefore(dayEnd)) return null;
  if (now.isBefore(dayStart.subtract(liveActivityLead))) return null;

  // The lesson going on, the latest started if two overlap.
  final current = lessons.lastIndexWhere(
    (lesson) => !lesson.start.isAfter(now) && lesson.end.isAfter(now),
  );
  final int index;
  final DateTime from;
  final DateTime to;
  final bool lessonNow;
  if (current >= 0) {
    index = current;
    from = lessons[current].start;
    to = lessons[current].end;
    lessonNow = true;
  } else {
    index = lessons.indexWhere((lesson) => lesson.start.isAfter(now));
    if (index < 0) return null;
    final previous = lessons
        .take(index)
        .map((lesson) => lesson.end)
        .where((end) => !end.isAfter(now))
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    from = previous ?? lessons[index].start.subtract(liveActivityLead);
    to = lessons[index].start;
    lessonNow = false;
  }
  final lesson = lessons[index];
  final next = lessons
      .skip(index + 1)
      .where((other) => other.start.isAfter(lesson.start))
      .firstOrNull;
  return LiveLessonState(
    lessonNow: lessonNow,
    subject: displaySubject(lesson.subject, shortNames),
    room: lesson.room,
    start: lesson.start,
    end: lesson.end,
    substitution: lesson.substitution,
    from: from,
    to: to,
    dayStart: dayStart,
    dayEnd: dayEnd,
    index: index + 1,
    count: lessons.length,
    nextSubject: next == null ? null : displaySubject(next.subject, shortNames),
    nextRoom: next?.room,
    nextStart: next?.start,
    labels: {
      'now': l10n.text('widgetNow'),
      'break': l10n.text('widgetBreak'),
      'next': l10n.text('widgetNext'),
      'endsIn': l10n.text('widgetEndsIn'),
      'startsIn': l10n.text('widgetStartsIn'),
      'lessonOf': l10n.text('widgetLessonOf'),
      'substitution': l10n.text('substitution'),
      // The name of Android's notification channel.
      'title': l10n.text('liveActivity'),
    },
  );
}

/// Every stretch [buildLiveLessonState] shows from [now] over the next
/// [days], soonest first. Android's notification moves on through them by
/// itself, without the app, until the next sync writes them anew.
List<LiveLessonState> buildLiveLessonSchedule(
  AppSnapshot data,
  DateTime now,
  AppLocalizations l10n, {
  Map<String, String> shortNames = const {},
  int days = 7,
}) {
  final until = DateTime(now.year, now.month, now.day + days);
  final starts =
      data.lessons
          .where((lesson) => !lesson.cancelled && lesson.start.isBefore(until))
          .map((lesson) => lesson.start)
          .toList()
        ..sort();
  final schedule = <LiveLessonState>[];
  var at = now;
  while (schedule.length < 200) {
    final state = buildLiveLessonState(data, at, l10n, shortNames: shortNames);
    if (state != null) {
      schedule.add(state);
      at = state.to;
      continue;
    }
    // Too early, or the day is over: on to an hour before the next day's
    // first lesson.
    final next = starts
        .map((start) => start.subtract(liveActivityLead))
        .where((start) => start.isAfter(at))
        .firstOrNull;
    if (next == null) break;
    at = next;
  }
  return schedule;
}

/// One stretch of the school day on the lesson Live Activity.
@immutable
class LiveLessonState {
  const LiveLessonState({
    required this.lessonNow,
    required this.subject,
    required this.room,
    required this.start,
    required this.end,
    required this.substitution,
    required this.from,
    required this.to,
    required this.dayStart,
    required this.dayEnd,
    required this.index,
    required this.count,
    required this.labels,
    this.nextSubject,
    this.nextRoom,
    this.nextStart,
  });

  /// True while the lesson goes on, false in the break before it.
  final bool lessonNow;
  final String subject;
  final String room;
  final DateTime start;
  final DateTime end;
  final bool substitution;

  /// The countdown runs from [from] to [to]; at [to] the app writes anew.
  final DateTime from;
  final DateTime to;
  final DateTime dayStart;
  final DateTime dayEnd;

  /// The lesson's place in the day, from 1, of [count].
  final int index;
  final int count;
  final String? nextSubject;
  final String? nextRoom;
  final DateTime? nextStart;
  final Map<String, String> labels;

  /// The JSON LessonActivityAttributes.ContentState decodes, times in ms.
  Map<String, Object?> toJson() => {
    'phase': lessonNow ? 'lesson' : 'break',
    'subject': subject,
    'room': room,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'substitution': substitution,
    'from': from.millisecondsSinceEpoch,
    'to': to.millisecondsSinceEpoch,
    'dayStart': dayStart.millisecondsSinceEpoch,
    'dayEnd': dayEnd.millisecondsSinceEpoch,
    'index': index,
    'count': count,
    'nextSubject': ?nextSubject,
    'nextRoom': ?nextRoom,
    'nextStart': ?nextStart?.millisecondsSinceEpoch,
    'labels': labels,
  };
}

/// Talks to the iPhone's lesson Live Activity, and on Android to the
/// ongoing notification that stands in for it. Elsewhere (web, tests) every
/// call quietly does nothing.
class LiveActivityBridge {
  const LiveActivityBridge();

  static const _channel = MethodChannel('siberia/live_activity');

  /// SharedPreferences key a headless Android worker writes the schedule to,
  /// as it has no channel. SiberiaApplication.kt reads it from the
  /// FlutterSharedPreferences file, so it must be written with the legacy
  /// SharedPreferences API.
  static const backgroundScheduleKey = 'background_live_lessons_v1';

  bool get supported => !kIsWeb && (_ios || android);

  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// Whether the notification takes a whole [buildLiveLessonSchedule].
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// The JSON list Android's notification reads, soonest first.
  static String encodeSchedule(List<LiveLessonState> schedule) =>
      jsonEncode([for (final state in schedule) state.toJson()]);

  /// Shows [state] for [profile], or ends the activity when it is null.
  /// Returns whether an activity shows it: iOS starts one only while the
  /// app is on screen. Android shows [schedule] instead, and ends the
  /// notification when it is empty.
  Future<bool> show(
    LiveLessonState? state, {
    required String profile,
    List<LiveLessonState> schedule = const [],
  }) async {
    if (!supported) return false;
    if (android ? schedule.isEmpty : state == null) {
      await end();
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>(
            'update',
            android
                ? {'states': encodeSchedule(schedule)}
                : {'state': jsonEncode(state!.toJson()), 'profile': profile},
          ) ??
          android;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> end() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('end');
    } on PlatformException {
      // Nothing to end.
    } on MissingPluginException {
      // An engine without the channel, such as an old background one.
    }
  }
}
