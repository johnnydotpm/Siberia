import 'models.dart';

/// The kinds of what can be new on Today.
enum NewsKind { grade, message, homework, event, announcement, notice }

/// Something a sync brought: of which kind, its id, and when it came.
class NewsEntry {
  const NewsEntry(this.kind, this.id, this.at);

  final NewsKind kind;
  final String id;
  final DateTime at;

  Map<String, Object> toJson() => {
    'kind': kind.name,
    'id': id,
    'at': at.millisecondsSinceEpoch,
  };

  static NewsEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = NewsKind.values.where((value) => value.name == json['kind']);
    final id = json['id'];
    final at = json['at'];
    if (kind.isEmpty || id is! String || at is! int) return null;
    return NewsEntry(kind.first, id, DateTime.fromMillisecondsSinceEpoch(at));
  }

  @override
  bool operator ==(Object other) =>
      other is NewsEntry &&
      other.kind == kind &&
      other.id == id &&
      other.at == at;

  @override
  int get hashCode => Object.hash(kind, id, at);
}

/// What syncs brought since all was last seen, for the block on Today.
class TodayNews {
  const TodayNews({required this.since, this.entries = const []});

  /// When all was last marked seen, or the news began to be kept.
  final DateTime since;

  /// Newest first.
  final List<NewsEntry> entries;

  /// More than anyone reads on Today; older ones are let go.
  static const keep = 100;

  /// These news with what [after] has that [before] had not, come [at].
  /// As with the news after a sync, a kind [before] had nothing of is only
  /// arriving and brings nothing, and nor do messages that could not be
  /// loaded before.
  TodayNews add(AppSnapshot before, AppSnapshot after, DateTime at) {
    final known = {for (final entry in entries) (entry.kind, entry.id)};
    final added = <NewsEntry>[];
    void collect<T>(
      NewsKind kind,
      Iterable<T> old,
      Iterable<T> current,
      String Function(T item) id,
    ) {
      final had = {for (final item in old) id(item)};
      if (had.isEmpty) return;
      for (final item in current) {
        final key = id(item);
        if (had.contains(key) || known.contains((kind, key))) continue;
        added.add(NewsEntry(kind, key, at));
      }
    }

    bool homework(SchoolEvent item) => item.kind == EventKind.homework;
    collect(NewsKind.grade, before.grades, after.grades, (item) => item.id);
    if (before.messagesError == null) {
      collect(
        NewsKind.message,
        before.messages,
        after.messages,
        (item) => item.id,
      );
    }
    collect(
      NewsKind.homework,
      before.events.where(homework),
      after.events.where(homework),
      (item) => item.id,
    );
    collect(
      NewsKind.event,
      before.events.where((item) => !homework(item)),
      after.events.where((item) => !homework(item)),
      (item) => item.id,
    );
    collect(
      NewsKind.announcement,
      before.announcements,
      after.announcements,
      (item) => item.id,
    );
    collect(NewsKind.notice, before.notices, after.notices, (item) => item.id);
    if (added.isEmpty) return this;
    return TodayNews(
      since: since,
      entries: List.unmodifiable([...added, ...entries].take(keep)),
    );
  }

  /// All seen at [now]: nothing new from here on.
  TodayNews seen(DateTime now) => TodayNews(since: now);

  Map<String, Object> toJson() => {
    'since': since.millisecondsSinceEpoch,
    'entries': [for (final entry in entries) entry.toJson()],
  };

  static TodayNews? fromJson(Object? json) {
    if (json is! Map) return null;
    final since = json['since'];
    final entries = json['entries'];
    if (since is! int || entries is! List) return null;
    return TodayNews(
      since: DateTime.fromMillisecondsSinceEpoch(since),
      entries: List.unmodifiable(
        entries.map(NewsEntry.fromJson).whereType<NewsEntry>(),
      ),
    );
  }
}
