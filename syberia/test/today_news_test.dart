import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/librus_error.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/domain/today_news.dart';
import 'package:syberia/src/state/app_controller.dart';

import 'support/test_clock.dart';

/// The widget tests' day and time.
final _now = testNow;

Grade _grade(String id) => Grade(
  id: id,
  subject: 'matematyka',
  value: '5',
  description: '',
  date: DateTime(_now.year, _now.month, _now.day),
  weight: 1,
  semester: 1,
  category: 'Sprawdzian $id',
);

SchoolMessage _message(String id, {bool unread = true}) => SchoolMessage(
  id: id,
  sender: 'Jan Testowy',
  subject: 'Wycieczka $id',
  preview: '',
  receivedAt: _now,
  unread: unread,
);

SchoolAnnouncement _announcement(String id) => SchoolAnnouncement(
  id: id,
  title: 'Dzień otwarty $id',
  content: '',
  author: 'Dyrekcja',
  createdAt: _now,
  validUntil: null,
  read: false,
);

AppSnapshot _snapshot({
  List<Grade> grades = const [],
  List<SchoolMessage> messages = const [],
  List<SchoolAnnouncement> announcements = const [],
  DateTime? lastSync,
  AppError? messagesError,
}) => AppSnapshot(
  profile: const StudentProfile(
    id: 'p1',
    name: 'Anna Przykładowa',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: const [],
  grades: grades,
  events: const [],
  messages: messages,
  messagesError: messagesError,
  attendance: const [],
  announcements: announcements,
  notices: const [],
  lastSync: lastSync ?? _now.subtract(const Duration(hours: 1)),
);

class _Repository extends AppRepository {
  _Repository(this.data);
  AppSnapshot data;
  AppSnapshot? next;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<AppSnapshot> sync(AppSnapshot current) async => data = next ?? current;

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}

/// The app on [data], with the settings set before the repository reads
/// them; [next] is what a sync brings.
Future<AppController> _pump(
  WidgetTester tester,
  AppSnapshot data,
  AppSnapshot next, {
  List<String>? layout,
}) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': 'classic',
    'app_locale_v1': 'en',
    'auto_sync_on_open_v1': false,
    'today_layout_v1': ?layout,
  });
  final repository = _Repository(data)..next = next;
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(repository, updatesEnabled: false);
  await controller.bootstrap();
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what is new', () {
    final at = DateTime(2026, 12, 1, 8, 30);

    test('keeps what a sync brought, newest first, once each', () {
      final before = _snapshot(
        grades: [_grade('g1')],
        messages: [_message('m1')],
        announcements: [_announcement('a1')],
      );
      final after = _snapshot(
        grades: [_grade('g1'), _grade('g2')],
        messages: [_message('m1'), _message('m2')],
        announcements: [_announcement('a1'), _announcement('a2')],
      );
      final news = TodayNews(since: at).add(before, after, at);
      expect(news.entries.map((entry) => (entry.kind, entry.id)), [
        (NewsKind.grade, 'g2'),
        (NewsKind.message, 'm2'),
        (NewsKind.announcement, 'a2'),
      ]);
      // The same news again adds nothing.
      expect(news.add(before, after, at), same(news));
      // Later news comes first.
      final later = news.add(
        after,
        _snapshot(
          grades: [_grade('g1'), _grade('g2'), _grade('g3')],
          messages: after.messages,
          announcements: after.announcements,
        ),
        at.add(const Duration(hours: 2)),
      );
      expect(later.entries.first.id, 'g3');
      expect(later.entries, hasLength(4));
    });

    test('a kind only arriving, or messages that failed before, are no '
        'news', () {
      final news = TodayNews(since: at).add(
        _snapshot(messagesError: const AppError(raw: 'failed')),
        _snapshot(grades: [_grade('g1')], messages: [_message('m1')]),
        at,
      );
      expect(news.entries, isEmpty);
    });

    test('seen, it empties; it is kept as it was', () {
      final news = TodayNews(since: at).add(
        _snapshot(grades: [_grade('g1')]),
        _snapshot(grades: [_grade('g1'), _grade('g2')]),
        at,
      );
      final again = TodayNews.fromJson(news.toJson())!;
      expect(again.since, news.since);
      expect(again.entries, news.entries);
      final seen = news.seen(at.add(const Duration(hours: 1)));
      expect(seen.entries, isEmpty);
      expect(seen.since, at.add(const Duration(hours: 1)));
    });
  });

  group('the Today layout', () {
    test('has the news under the figures, in place of the recent grades and '
        'the unread messages', () {
      final blocks = TodayLayout.defaults.blocks;
      final news = blocks.indexWhere((entry) => entry.block == TodayBlock.news);
      final summary = blocks.indexWhere(
        (entry) => entry.block == TodayBlock.summary,
      );
      expect(news, summary + 1);
      expect(TodayLayout.defaults.visible, contains(TodayBlock.news));
      expect(TodayLayout.defaults.visible, isNot(contains(TodayBlock.grades)));
      expect(
        TodayLayout.defaults.visible,
        isNot(contains(TodayBlock.messages)),
      );
      expect(
        TodayLayout.parentDefaults.visible,
        containsAll([TodayBlock.news, TodayBlock.toExcuse]),
      );
    });

    test('one arranged before the news gets them under the figures, and '
        'keeps its own blocks as they were', () {
      final layout = TodayLayout.decode([
        'currentLesson',
        'summary',
        'grades',
        'messages',
      ]);
      final names = [for (final entry in layout.blocks) entry.block];
      expect(
        names.indexOf(TodayBlock.news),
        names.indexOf(TodayBlock.summary) + 1,
      );
      expect(layout.visible, containsAll([TodayBlock.grades, TodayBlock.news]));
    });
  });

  testWidgets('Today lists what a sync brought; all seen, the block goes', (
    tester,
  ) async {
    final controller = await _pump(
      tester,
      _snapshot(
        grades: [_grade('g1')],
        messages: [_message('m1', unread: false)],
        announcements: [_announcement('a1')],
      ),
      _snapshot(
        grades: [_grade('g1'), _grade('g2')],
        messages: [_message('m1', unread: false), _message('m2')],
        announcements: [_announcement('a1'), _announcement('a2')],
      ),
    );
    expect(find.byKey(const ValueKey('today-news')), findsNothing);
    await controller.sync();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('today-news')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-news-grade-g2')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-news-message-m2')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('today-news-announcement-a2')),
      findsOneWidget,
    );
    expect(find.text('Sprawdzian g2'), findsOneWidget);
    expect(find.text('Grade · Matematyka'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('today-news-seen')));
    await tester.tap(find.byKey(const ValueKey('today-news-seen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('today-news')), findsNothing);
    expect(controller.todayNews!.entries, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('with the recent grades back on Today, the news leave the '
      'grades to them', (tester) async {
    final controller = await _pump(
      tester,
      _snapshot(grades: [_grade('g1')], announcements: [_announcement('a1')]),
      _snapshot(
        grades: [_grade('g1'), _grade('g2')],
        announcements: [_announcement('a1'), _announcement('a2')],
      ),
      layout: ['currentLesson', 'summary', 'news', 'grades'],
    );
    await controller.sync();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('today-recent-grades')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-news-grade-g2')), findsNothing);
    expect(
      find.byKey(const ValueKey('today-news-announcement-a2')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
