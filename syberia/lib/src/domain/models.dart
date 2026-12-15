import 'librus_error.dart';

enum EventKind { exam, homework, event }

/// A student in a Librus login: one Synergia account, which can become a
/// profile.
class LinkedSynergiaAccount {
  const LinkedSynergiaAccount({
    required this.login,
    required this.name,
    required this.selected,
    this.account = '',
    this.parent = false,
  });
  final String login;
  final String name;

  /// Whether the phone has a profile for it.
  final bool selected;

  /// The Librus login it is in, as the phone names it.
  final String account;

  /// Whether it is a parent's account rather than the student's own.
  final bool parent;

  LinkedSynergiaAccount copyWith({bool? selected}) => LinkedSynergiaAccount(
    login: login,
    name: name,
    selected: selected ?? this.selected,
    account: account,
    parent: parent,
  );
}

/// What logging in to a Librus account found: the login, as the phone
/// names it, and the students in it.
class LibrusSignIn {
  const LibrusSignIn({required this.account, required this.students});
  final String account;
  final List<LinkedSynergiaAccount> students;
}

class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.name,
    required this.school,
    required this.provider,
    this.pluginId,
  });
  final String id;
  final String name;
  final String school;
  final String provider;
  final String? pluginId;
  bool get connected => provider == 'Librus Synergia' || pluginId != null;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'school': school,
    'provider': provider,
    if (pluginId != null) 'pluginId': pluginId,
  };
  factory StudentProfile.fromJson(Map<String, Object?> json) => StudentProfile(
    id: json['id']! as String,
    name: json['name']! as String,
    school: json['school']! as String,
    provider: json['provider']! as String,
    pluginId: json['pluginId'] as String?,
  );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.subject,
    required this.teacher,
    required this.room,
    required this.start,
    required this.end,
    this.cancelled = false,
    this.substitution = false,
    this.originalSubject = '',
    this.originalTeacher = '',
    this.originalRoom = '',
    this.movedTo,
    this.lessonNumber,
    this.source,
  });
  final String id;
  final String subject;
  final String teacher;
  final String room;
  final DateTime start;
  final DateTime end;
  final bool cancelled;
  final bool substitution;
  final String originalSubject;
  final String originalTeacher;
  final String originalRoom;
  final DateTime? movedTo;

  /// The lesson's number in the school day ("3. lekcja"), when Librus gives it.
  final int? lessonNumber;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  Lesson copyWith({DateTime? end}) => withSource(source, id: id, end: end);

  /// This lesson as [source]'s, under [id].
  Lesson withSource(String? source, {required String id, DateTime? end}) =>
      Lesson(
        id: id,
        subject: subject,
        teacher: teacher,
        room: room,
        start: start,
        end: end ?? this.end,
        cancelled: cancelled,
        substitution: substitution,
        originalSubject: originalSubject,
        originalTeacher: originalTeacher,
        originalRoom: originalRoom,
        movedTo: movedTo,
        lessonNumber: lessonNumber,
        source: source,
      );
}

class Grade {
  const Grade({
    required this.id,
    required this.subject,
    required this.value,
    required this.description,
    required this.date,
    required this.weight,
    required this.semester,
    this.category = '',
    this.countsToAverage = true,
    this.assessment = 'current',
    this.previousGrades = const [],
    this.source,
  });
  final String id;
  final String subject;
  final String value;
  final String description;
  final DateTime date;
  final double weight;
  final int semester;
  final String category;
  final bool countsToAverage;
  final String assessment;

  /// Earlier grade records, ordered from oldest to newest.
  final List<Grade> previousGrades;

  bool get wasChanged => previousGrades.isNotEmpty;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  Grade copyWith({List<Grade>? previousGrades}) =>
      withSource(source, id: id, previousGrades: previousGrades);

  /// This grade as [source]'s, under [id].
  Grade withSource(
    String? source, {
    required String id,
    List<Grade>? previousGrades,
  }) => Grade(
    id: id,
    subject: subject,
    value: value,
    description: description,
    date: date,
    weight: weight,
    semester: semester,
    category: category,
    countsToAverage: countsToAverage,
    assessment: assessment,
    previousGrades: previousGrades ?? this.previousGrades,
    source: source,
  );
}

class SchoolEvent {
  const SchoolEvent({
    required this.id,
    required this.title,
    required this.subject,
    required this.date,
    required this.kind,
    this.description = '',
    this.typeLabel = '',
    this.lessonNumber,
    this.source,
  });
  final String id;
  final String title;
  final String subject;
  final DateTime date;
  final EventKind kind;
  final String description;
  final String typeLabel;

  /// The lesson of the day a test is written in, when Librus says.
  final int? lessonNumber;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  /// This event as [source]'s, under [id].
  SchoolEvent withSource(String? source, {required String id}) => SchoolEvent(
    id: id,
    title: title,
    subject: subject,
    date: date,
    kind: kind,
    description: description,
    typeLabel: typeLabel,
    lessonNumber: lessonNumber,
    source: source,
  );
}

class SchoolMessage {
  const SchoolMessage({
    required this.id,
    required this.sender,
    required this.subject,
    required this.preview,
    required this.receivedAt,
    this.unread = false,
    this.hasAttachments = false,
    this.sent = false,
    this.recipients = const [],
    this.recipientRead,
    this.source,
  });
  final String id;
  final String sender;
  final String subject;
  final String preview;

  /// When it was sent; for a received message, when it came.
  final DateTime receivedAt;
  final bool unread;
  final bool hasAttachments;

  /// Written by the student. Sent messages have [recipients] and no sender.
  final bool sent;
  final List<String> recipients;

  /// Whether the recipients have read a sent message, or null when Librus
  /// does not say.
  final bool? recipientRead;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  SchoolMessage copyWith({
    bool? unread,
    List<String>? recipients,
    bool? recipientRead,
  }) => SchoolMessage(
    id: id,
    sender: sender,
    subject: subject,
    preview: preview,
    receivedAt: receivedAt,
    unread: unread ?? this.unread,
    hasAttachments: hasAttachments,
    sent: sent,
    recipients: recipients ?? this.recipients,
    recipientRead: recipientRead ?? this.recipientRead,
    source: source,
  );

  /// This message as [source]'s, under [id].
  SchoolMessage withSource(String? source, {required String id}) =>
      SchoolMessage(
        id: id,
        sender: sender,
        subject: subject,
        preview: preview,
        receivedAt: receivedAt,
        unread: unread,
        hasAttachments: hasAttachments,
        sent: sent,
        recipients: recipients,
        recipientRead: recipientRead,
        source: source,
      );
}

class SchoolMessageContent {
  const SchoolMessageContent({
    required this.id,
    required this.sender,
    required this.subject,
    required this.body,
    required this.receivedAt,
    this.attachments = const [],
    this.recipients = const [],
  });
  final String id;
  final String sender;
  final String subject;
  final String body;
  final DateTime receivedAt;
  final List<MessageAttachment> attachments;

  /// Who a sent message went to; empty for received ones.
  final List<MessageReceiver> recipients;
}

/// A recipient of a sent message and whether they have read it.
class MessageReceiver {
  const MessageReceiver({required this.name, this.read, this.readAt});
  final String name;

  /// Null when Librus does not say.
  final bool? read;
  final DateTime? readAt;
}

class MessageAttachment {
  const MessageAttachment({required this.id, required this.name});
  final String id;
  final String name;
}

class MessageRecipient {
  const MessageRecipient({
    required this.id,
    required this.name,
    required this.group,
    this.groupId = '',
    this.owner,
  });
  final Object id;
  final String? owner;
  final String name;

  /// The group's name, as Librus shows it ("Nauczyciele").
  final String group;

  /// The group's code, as Librus keeps it ("teachers").
  final String groupId;
}

enum AttendanceKind {
  present,
  absent,
  absentExcused,
  late,
  lateExcused,
  released,
  other,
}

enum AttendanceChartStyle { ring, pie, bar }

/// The look of the app. [glass] needs a platform that can draw it; elsewhere
/// the app stays [classic] when it is chosen. [expressive] is Material 3
/// Expressive, Google's design, which any platform can draw.
enum AppDesign { glass, classic, expressive }

enum AppColorMode { system, light, dark, amoled }

/// How the timetable shows a day: on a time scale or as a list of lessons.
enum TimetableView { timeline, list }

/// How the grades of a subject are listed: one compact row each, or cards
/// that open to show every grade.
enum GradesView { compact, cards }

/// The configurable parts of the Today screen.
enum TodayBlock {
  currentLesson,
  freeDays,
  luckyNumber,
  summary,

  /// What syncs brought since all was last seen.
  news,
  grades,
  homework,
  events,
  messages,
  // A parent's: absences to excuse, notes, parents' meetings.
  toExcuse,
  notices,
  meetings;

  /// The blocks only a parent's Today has.
  static const parents = {toExcuse, notices, meetings};
}

/// Which Today blocks show, and in what order.
class TodayLayout {
  const TodayLayout(this.blocks);

  /// What is new takes the place of the recent grades and the unread
  /// messages; both can come back, and then the news leave them out.
  static const defaults = TodayLayout([
    (block: TodayBlock.currentLesson, visible: true),
    (block: TodayBlock.freeDays, visible: true),
    (block: TodayBlock.luckyNumber, visible: true),
    (block: TodayBlock.summary, visible: true),
    (block: TodayBlock.news, visible: true),
    (block: TodayBlock.grades, visible: false),
    (block: TodayBlock.homework, visible: true),
    (block: TodayBlock.events, visible: true),
    (block: TodayBlock.messages, visible: false),
    // Shown only on a parent's Today, so a student never sees them.
    (block: TodayBlock.toExcuse, visible: true),
    (block: TodayBlock.notices, visible: true),
    (block: TodayBlock.meetings, visible: true),
  ]);

  /// A parent's Today: what to excuse first, homework last.
  static const parentDefaults = TodayLayout([
    (block: TodayBlock.currentLesson, visible: true),
    (block: TodayBlock.freeDays, visible: true),
    (block: TodayBlock.toExcuse, visible: true),
    (block: TodayBlock.summary, visible: true),
    (block: TodayBlock.news, visible: true),
    (block: TodayBlock.grades, visible: false),
    (block: TodayBlock.notices, visible: true),
    (block: TodayBlock.meetings, visible: true),
    (block: TodayBlock.events, visible: true),
    (block: TodayBlock.messages, visible: false),
    (block: TodayBlock.homework, visible: true),
  ]);

  final List<({TodayBlock block, bool visible})> blocks;

  Iterable<TodayBlock> get visible =>
      blocks.where((entry) => entry.visible).map((entry) => entry.block);

  /// Block names in order, hidden ones prefixed with "-".
  List<String> encode() => [
    for (final entry in blocks)
      '${entry.visible ? '' : '-'}${entry.block.name}',
  ];

  /// Reads [encode]'s output. Unknown names are skipped and blocks added in
  /// a later version are visible. The lesson card is inserted first for
  /// layouts saved before it became configurable, and the days off right
  /// after it, followed by the lucky number.
  factory TodayLayout.decode(List<String> saved) {
    final blocks = <({TodayBlock block, bool visible})>[];
    for (final item in saved) {
      final hidden = item.startsWith('-');
      final name = hidden ? item.substring(1) : item;
      final block = TodayBlock.values.where((value) => value.name == name);
      if (block.isEmpty || blocks.any((entry) => entry.block == block.first)) {
        continue;
      }
      blocks.add((block: block.first, visible: !hidden));
    }
    for (final block in TodayBlock.values) {
      if (!blocks.any((entry) => entry.block == block)) {
        if (block == TodayBlock.currentLesson) {
          blocks.insert(0, (block: block, visible: true));
        } else if (block == TodayBlock.freeDays) {
          final lesson = blocks.indexWhere(
            (entry) => entry.block == TodayBlock.currentLesson,
          );
          blocks.insert(lesson + 1, (block: block, visible: true));
        } else if (block == TodayBlock.luckyNumber) {
          final daysOff = blocks.indexWhere(
            (entry) => entry.block == TodayBlock.freeDays,
          );
          blocks.insert(daysOff + 1, (block: block, visible: true));
        } else if (block == TodayBlock.news) {
          // Right under the figures, as in the arrangement it came with.
          final summary = blocks.indexWhere(
            (entry) => entry.block == TodayBlock.summary,
          );
          blocks.insert(summary + 1, (block: block, visible: true));
        } else {
          blocks.add((block: block, visible: true));
        }
      }
    }
    return TodayLayout(List.unmodifiable(blocks));
  }

  @override
  bool operator ==(Object other) =>
      other is TodayLayout &&
      other.blocks.length == blocks.length &&
      [
        for (var index = 0; index < blocks.length; index++)
          other.blocks[index] == blocks[index],
      ].every((same) => same);

  @override
  int get hashCode => Object.hashAll(blocks);

  /// [block] shown or hidden, where it stands.
  TodayLayout withVisible(TodayBlock block, bool visible) => TodayLayout(
    List.unmodifiable([
      for (final entry in blocks)
        entry.block == block ? (block: block, visible: visible) : entry,
    ]),
  );

  /// [block] taken out and put back right before [before], or last when
  /// [before] is null.
  TodayLayout moved(TodayBlock block, {TodayBlock? before}) {
    if (block == before) return this;
    final rest = [...blocks];
    final index = rest.indexWhere((entry) => entry.block == block);
    final entry = index < 0
        ? (block: block, visible: true)
        : rest.removeAt(index);
    final at = before == null
        ? rest.length
        : rest.indexWhere((entry) => entry.block == before);
    rest.insert(at < 0 ? rest.length : at, entry);
    return TodayLayout(List.unmodifiable(rest));
  }

  bool shows(TodayBlock block) =>
      blocks.any((entry) => entry.block == block && entry.visible);
}

/// How much of the tile grid on Today a tile takes: a cell, a row,
/// two cells of a column, or two rows.
enum TileSize {
  small,
  wide,
  tall,
  large;

  /// The columns of the grid it takes, of two.
  int get columns => this == wide || this == large ? 2 : 1;

  /// The rows of the grid it takes.
  int get rows => this == tall || this == large ? 2 : 1;
}

/// The figures at the top of Today, each a tile.
enum TodayTile {
  grades,
  attendance,
  messages,
  lucky,

  /// How many days are left until the next days off.
  daysOff;

  /// The sizes the tile comes in: a lucky number and the days to the days
  /// off have nothing to fill two rows with.
  List<TileSize> get sizes => this == lucky || this == daysOff
      ? const [TileSize.small, TileSize.wide]
      : TileSize.values;
}

typedef TodayTileEntry = ({TodayTile tile, TileSize size, bool visible});

/// A cell of the tile grid: its column, of two, and its row.
typedef TileSpot = ({int column, int row});

/// A tile where it stands in the grid, by its top left cell.
typedef TilePlace<T> = ({T tile, TileSize size, TileSpot spot});

/// The order, size and place of the tiles, and which of them show.
///
/// The grid stands where [TodayBlock.summary] does. The lucky number shows
/// when [TodayBlock.luckyNumber] does, so the classic designs and the glass
/// one agree on it; its own flag here is not used.
class TodayTiles {
  const TodayTiles(this.tiles, {this.spots = const {}});

  static const defaults = TodayTiles(
    [
      (tile: TodayTile.grades, size: TileSize.small, visible: true),
      (tile: TodayTile.attendance, size: TileSize.small, visible: true),
      (tile: TodayTile.messages, size: TileSize.small, visible: true),
      (tile: TodayTile.lucky, size: TileSize.small, visible: true),
      (tile: TodayTile.daysOff, size: TileSize.small, visible: true),
    ],
    spots: {
      TodayTile.grades: (column: 0, row: 0),
      TodayTile.attendance: (column: 1, row: 0),
      TodayTile.messages: (column: 0, row: 1),
      TodayTile.lucky: (column: 1, row: 1),
      // The days to the days off come and go with them: they take the
      // first place free when they show.
    },
  );

  /// In the order they are read in, row by row.
  final List<TodayTileEntry> tiles;

  /// Where each tile stands, by its top left cell. Two may claim the same
  /// cells, and one put back may find its place taken: [arrangeTiles] says
  /// where they end up.
  final Map<TodayTile, TileSpot> spots;

  /// "name:size:column:row" in order, hidden ones prefixed with "-".
  List<String> encode() => [
    for (final entry in tiles)
      '${entry.visible ? '' : '-'}${entry.tile.name}:${entry.size.name}'
          '${switch (spots[entry.tile]) {
            final spot? => ':${spot.column}:${spot.row}',
            null => '',
          }}',
  ];

  /// Reads [encode]'s output. Unknown names are skipped, a size the tile
  /// does not come in is small, and tiles added in a later version come last,
  /// small and shown. Saved before tiles had places, they get the places
  /// they stood in then: two small ones to a row in their order, one marked
  /// "right" alone in the right half of a row it started.
  factory TodayTiles.decode(List<String> saved) {
    final tiles = <TodayTileEntry>[];
    final spots = <TodayTile, TileSpot>{};
    final right = <TodayTile>{};
    for (final item in saved) {
      final hidden = item.startsWith('-');
      final parts = (hidden ? item.substring(1) : item).split(':');
      final tile = TodayTile.values.where((value) => value.name == parts[0]);
      if (tile.isEmpty || tiles.any((entry) => entry.tile == tile.first)) {
        continue;
      }
      final size = TileSize.values.where(
        (value) => parts.length > 1 && value.name == parts[1],
      );
      tiles.add((
        tile: tile.first,
        size: size.isNotEmpty && tile.first.sizes.contains(size.first)
            ? size.first
            : TileSize.small,
        visible: !hidden,
      ));
      if (parts.length > 2 && parts[2] == 'right') right.add(tile.first);
      if (parts.length > 3) {
        final column = int.tryParse(parts[2]);
        final row = int.tryParse(parts[3]);
        if (column != null && row != null && column >= 0 && row >= 0) {
          spots[tile.first] = (column: column.clamp(0, 1), row: row);
        }
      }
    }
    final placed = spots.isNotEmpty;
    for (final tile in TodayTile.values) {
      if (!tiles.any((entry) => entry.tile == tile)) {
        tiles.add((tile: tile, size: TileSize.small, visible: true));
      }
    }
    if (!placed) {
      spots.addAll({
        for (final place in _packed([
          for (final entry in tiles)
            if (entry.visible) (entry.tile, entry.size),
        ], right: right.contains))
          place.tile: place.spot,
      });
    }
    return TodayTiles(List.unmodifiable(tiles), spots: Map.unmodifiable(spots));
  }

  TileSize sizeOf(TodayTile tile) =>
      tiles.firstWhere((entry) => entry.tile == tile).size;

  bool flagOf(TodayTile tile) =>
      tiles.firstWhere((entry) => entry.tile == tile).visible;

  /// The shown tiles where they stand. Unless not [compact], rows above
  /// the first are taken out.
  List<TilePlace<TodayTile>> standing(
    bool Function(TodayTile tile) shows, {
    bool compact = true,
  }) => arrangeTiles([
    for (final entry in tiles)
      if (shows(entry.tile)) (entry.tile, entry.size, spots[entry.tile]),
  ], compact: compact);

  TodayTiles _map(TodayTile tile, TodayTileEntry Function(TodayTileEntry) to) =>
      TodayTiles(
        List.unmodifiable([
          for (final entry in tiles) entry.tile == tile ? to(entry) : entry,
        ]),
        spots: spots,
      );

  /// [tile] in [size], on its place. With [shows], the tiles it grows over
  /// make room as [placeTile] has them.
  TodayTiles resized(
    TodayTile tile,
    TileSize size, {
    bool Function(TodayTile tile)? shows,
  }) {
    final to = tile.sizes.contains(size) ? size : sizeOf(tile);
    final next = _map(
      tile,
      (entry) => (tile: tile, size: to, visible: entry.visible),
    );
    if (shows == null || !shows(tile)) return next;
    final grid = standing(shows, compact: false);
    final at = grid.where((place) => place.tile == tile).firstOrNull;
    if (at == null) return next;
    return next.arranged(placeTile(grid, tile, at.spot, size: to));
  }

  TodayTiles withVisible(TodayTile tile, bool visible) =>
      _map(tile, (entry) => (tile: tile, size: entry.size, visible: visible));

  /// The tiles of [grid] on its places, rows above the first taken out, in
  /// the order they are read in. Tiles not in it keep theirs.
  TodayTiles arranged(List<TilePlace<TodayTile>> grid) {
    final compact = arrangeTiles([
      for (final place in grid) (place.tile, place.size, place.spot),
    ]);
    final next = {
      ...spots,
      for (final place in compact) place.tile: place.spot,
    };
    int order(TodayTileEntry entry) => switch (next[entry.tile]) {
      final spot? => spot.row * 2 + spot.column,
      null => 1 << 30,
    };
    final sorted = [...tiles]
      ..sort((a, b) {
        final by = order(a).compareTo(order(b));
        return by != 0 ? by : tiles.indexOf(a).compareTo(tiles.indexOf(b));
      });
    return TodayTiles(List.unmodifiable(sorted), spots: Map.unmodifiable(next));
  }

  /// [tile] put after the tiles [shows] says show, in the first place free
  /// from there.
  TodayTiles appended(TodayTile tile, bool Function(TodayTile tile) shows) {
    final grid = standing((other) => other != tile && shows(other));
    final last = grid.isEmpty
        ? -1
        : grid
              .map((place) => place.spot.row * 2 + place.spot.column)
              .reduce((a, b) => a > b ? a : b);
    final from = last + 1;
    return arranged([
      ...grid,
      (
        tile: tile,
        size: sizeOf(tile),
        spot: _firstFree(grid, sizeOf(tile), (
          column: from % 2,
          row: from ~/ 2,
        )),
      ),
    ]);
  }

  /// The tiles [shows] says show in [order], two small ones to a row: how
  /// a tile carried with large text, where every tile has a row, is let go.
  TodayTiles reordered(
    List<TodayTile> order,
    bool Function(TodayTile tile) shows,
  ) => arranged(
    _packed([
      for (final tile in order)
        if (shows(tile)) (tile, sizeOf(tile)),
    ]),
  );

  @override
  bool operator ==(Object other) =>
      other is TodayTiles &&
      other.tiles.length == tiles.length &&
      [
        for (var index = 0; index < tiles.length; index++)
          other.tiles[index] == tiles[index],
      ].every((same) => same) &&
      other.spots.length == spots.length &&
      spots.entries.every((entry) => other.spots[entry.key] == entry.value);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(tiles),
    Object.hashAllUnordered([
      for (final entry in spots.entries) (entry.key, entry.value),
    ]),
  );
}

Iterable<(int, int)> _cells(TileSpot spot, TileSize size) sync* {
  for (var row = 0; row < size.rows; row++) {
    for (var column = 0; column < size.columns; column++) {
      yield (spot.column + column, spot.row + row);
    }
  }
}

/// Where a tile of [size] goes when it cannot go to [spot]: the first place
/// from there, read row by row, where it overlaps none of [grid].
TileSpot _firstFree<T>(List<TilePlace<T>> grid, TileSize size, TileSpot spot) {
  final taken = {for (final place in grid) ..._cells(place.spot, place.size)};
  var column = size.columns == 2 ? 0 : spot.column.clamp(0, 1);
  var row = spot.row < 0 ? 0 : spot.row;
  while (true) {
    final at = (column: column, row: row);
    if (_cells(at, size).every((cell) => !taken.contains(cell))) return at;
    if (column == 0 && size.columns == 1) {
      column = 1;
    } else {
      column = 0;
      row++;
    }
  }
}

/// [tiles] in their order, two small ones to a row, the way they stood
/// before tiles had places: each on the first free place after the one
/// before it. One [right] says stands right takes the right half of a row
/// it would start.
List<TilePlace<T>> _packed<T>(
  List<(T, TileSize)> tiles, {
  bool Function(T tile)? right,
}) {
  final places = <TilePlace<T>>[];
  var next = (column: 0, row: 0);
  for (final (tile, size) in tiles) {
    if (next.column == 0 && size.columns == 1 && (right?.call(tile) ?? false)) {
      next = (column: 1, row: next.row);
    }
    final spot = _firstFree(places, size, next);
    places.add((tile: tile, size: size, spot: spot));
    final after = spot.row * 2 + spot.column + size.columns;
    next = (column: after % 2, row: after ~/ 2);
  }
  return arrangeTiles([
    for (final place in places) (place.tile, place.size, place.spot),
  ]);
}

/// Lays [tiles] out in the grid of two columns: each on its place, or when
/// that is taken or has no place, on the first free one after it, read row
/// by row. Those without a place come after the others, in their order. A
/// wide or large tile starts in the left column. Rows left empty between
/// tiles stay; those above the first are taken out, unless not [compact].
List<TilePlace<T>> arrangeTiles<T>(
  List<(T, TileSize, TileSpot?)> tiles, {
  bool compact = true,
}) {
  int order(TileSpot spot) => spot.row * 2 + spot.column;
  final placed =
      [
        for (final (index, (tile, size, spot)) in tiles.indexed)
          if (spot != null) (index, tile, size, spot),
      ]..sort((a, b) {
        final by = order(a.$4).compareTo(order(b.$4));
        return by != 0 ? by : a.$1.compareTo(b.$1);
      });
  final grid = <TilePlace<T>>[];
  for (final (_, tile, size, spot) in placed) {
    grid.add((tile: tile, size: size, spot: _firstFree(grid, size, spot)));
  }
  for (final (tile, size, spot) in tiles) {
    if (spot != null) continue;
    final last = grid.isEmpty
        ? -1
        : grid
              .map((place) => order(place.spot))
              .reduce((a, b) => a > b ? a : b);
    final from = (column: (last + 1) % 2, row: (last + 1) ~/ 2);
    grid.add((tile: tile, size: size, spot: _firstFree(grid, size, from)));
  }
  var result = grid;
  if (compact && grid.isNotEmpty) {
    final top = grid
        .map((place) => place.spot.row)
        .reduce((a, b) => a < b ? a : b);
    result = [
      for (final place in grid)
        (
          tile: place.tile,
          size: place.size,
          spot: (column: place.spot.column, row: place.spot.row - top),
        ),
    ];
  }
  return result..sort((a, b) => order(a.spot).compareTo(order(b.spot)));
}

/// [grid] with [tile] put at [spot], in [size] when given. A tile of the
/// same size standing there trades places with it; any other it covers
/// goes to the first free place after its own. Rows are kept as they are.
List<TilePlace<T>> placeTile<T>(
  List<TilePlace<T>> grid,
  T tile,
  TileSpot spot, {
  TileSize? size,
}) {
  final moving = grid.firstWhere((place) => place.tile == tile);
  final to = size ?? moving.size;
  final at = (
    column: to.columns == 2 ? 0 : spot.column.clamp(0, 1),
    row: spot.row < 0 ? 0 : spot.row,
  );
  final covered = _cells(at, to).toSet();
  final others = [
    for (final place in grid)
      if (place.tile != tile) place,
  ];
  final hit = [
    for (final place in others)
      if (_cells(place.spot, place.size).any(covered.contains)) place,
  ];
  final kept = [
    for (final place in others)
      if (!hit.contains(place)) place,
  ];
  final result = [...kept, (tile: tile, size: to, spot: at)];
  if (hit.length == 1 &&
      hit.single.size == to &&
      size == null &&
      !_cells(moving.spot, to).any(covered.contains)) {
    // The two trade places.
    result.add((
      tile: hit.single.tile,
      size: hit.single.size,
      spot: moving.spot,
    ));
  } else {
    for (final place in hit) {
      result.add((
        tile: place.tile,
        size: place.size,
        spot: _firstFree(result, place.size, place.spot),
      ));
    }
  }
  return arrangeTiles([
    for (final place in result) (place.tile, place.size, place.spot),
  ], compact: false);
}

/// How grades turn into numbers for the average: what a "+" adds, what a
/// "-" takes away, and whether each grade counts by its weight.
class GradeAverageSettings {
  const GradeAverageSettings({
    this.plus = 0.5,
    this.minus = 0.25,
    this.weighted = false,
  });

  static const modifierOptions = [0.25, 0.5, 0.75];

  final double plus;
  final double minus;
  final bool weighted;

  GradeAverageSettings copyWith({
    double? plus,
    double? minus,
    bool? weighted,
  }) => GradeAverageSettings(
    plus: plus ?? this.plus,
    minus: minus ?? this.minus,
    weighted: weighted ?? this.weighted,
  );

  double? valueOf(String label) {
    final value = label.trim().toLowerCase();
    final numeric = double.tryParse(value.replaceFirst(',', '.'));
    // Only the scale from 1 to 6 is a grade: a "0" marks work not handed in,
    // and points are not grades, so neither counts.
    if (numeric != null) return numeric >= 1 && numeric <= 6 ? numeric : null;
    final match = RegExp(r'^([1-6])([+-])$').firstMatch(value);
    if (match != null) {
      final base = double.parse(match.group(1)!);
      return match.group(2) == '+' ? base + plus : base - minus;
    }
    return const {
      'niedostateczny': 1.0,
      'f': 1.0,
      'dopuszczający': 2.0,
      'e': 2.0,
      'dostateczny': 3.0,
      'd': 3.0,
      'dobry': 4.0,
      'c': 4.0,
      'bardzo dobry': 5.0,
      'b': 5.0,
      'celujący': 6.0,
      'a': 6.0,
    }[value];
  }

  /// Grades that do not count towards the average have weight 0 and are
  /// left out, as are grades without a numeric value.
  double? average(Iterable<Grade> grades) {
    final (:sum, :total) = totals(grades);
    return total == 0 ? null : sum / total;
  }

  /// The sum of the counted grades' values, each times its weight when the
  /// average is weighted, and the sum of those weights.
  ({double sum, double total}) totals(Iterable<Grade> grades) {
    var sum = 0.0;
    var total = 0.0;
    for (final grade in grades) {
      if (grade.weight <= 0 ||
          !grade.countsToAverage ||
          grade.assessment != 'current') {
        continue;
      }
      final value = valueOf(grade.value);
      if (value == null) continue;
      final weight = weighted ? grade.weight : 1.0;
      sum += value * weight;
      total += weight;
    }
    return (sum: sum, total: total);
  }

  @override
  bool operator ==(Object other) =>
      other is GradeAverageSettings &&
      other.plus == plus &&
      other.minus == minus &&
      other.weighted == weighted;

  @override
  int get hashCode => Object.hash(plus, minus, weighted);
}

extension AttendanceKindDetails on AttendanceKind {
  bool get countsAsPresence => switch (this) {
    AttendanceKind.present ||
    AttendanceKind.late ||
    AttendanceKind.lateExcused ||
    AttendanceKind.released ||
    AttendanceKind.other => true,
    AttendanceKind.absent || AttendanceKind.absentExcused => false,
  };

  bool get isExcused =>
      this == AttendanceKind.absentExcused ||
      this == AttendanceKind.lateExcused;
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.date,
    required this.lessonNumber,
    required this.subject,
    required this.type,
    required this.symbol,
    required this.kind,
    this.semester = 1,
    this.source,
  });
  final String id;
  final DateTime date;
  final int lessonNumber;
  final String subject;
  final String type;
  final String symbol;
  final AttendanceKind kind;
  final int semester;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  bool get isPresence => kind.countsAsPresence;
  bool get isExcused => kind.isExcused;

  /// This record as [source]'s, under [id].
  AttendanceRecord withSource(String? source, {required String id}) =>
      AttendanceRecord(
        id: id,
        date: date,
        lessonNumber: lessonNumber,
        subject: subject,
        type: type,
        symbol: symbol,
        kind: kind,
        semester: semester,
        source: source,
      );
}

/// What gives a day off.
enum FreeDayKind {
  /// The whole school: holidays and days off.
  school,

  /// The student's class only, sometimes for some lessons only.
  classDay,

  /// A teacher's absence.
  teacher,
}

/// One or more days without (some) lessons: a school holiday, a day off for
/// the class, or a teacher's absence.
class FreeDay {
  const FreeDay({
    required this.id,
    required this.kind,
    required this.name,
    required this.from,
    required this.to,
    this.teacher = '',
    this.lessonFrom,
    this.lessonTo,
    this.timeFrom,
    this.timeTo,
    this.source,
  });

  final String id;
  final FreeDayKind kind;

  /// "Ferie zimowe", the kind of the class's day off or of the absence. May
  /// be empty.
  final String name;

  /// The first and the last day, both whole.
  final DateTime from;
  final DateTime to;

  /// Who is absent, for [FreeDayKind.teacher].
  final String teacher;

  /// The lessons a class's day off covers, when not all of them.
  final int? lessonFrom;
  final int? lessonTo;

  /// The part of a day a teacher is absent for, in minutes after midnight.
  final int? timeFrom;
  final int? timeTo;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  /// These days as [source]'s, under [id].
  FreeDay withSource(String? source, {required String id}) => FreeDay(
    id: id,
    kind: kind,
    name: name,
    from: from,
    to: to,
    teacher: teacher,
    lessonFrom: lessonFrom,
    lessonTo: lessonTo,
    timeFrom: timeFrom,
    timeTo: timeTo,
    source: source,
  );

  /// Whether [day] is one of these days.
  bool covers(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return !date.isBefore(DateTime(from.year, from.month, from.day)) &&
        !date.isAfter(DateTime(to.year, to.month, to.day));
  }

  /// No lessons at all for the student on these days.
  bool get wholeDays =>
      kind != FreeDayKind.teacher && lessonFrom == null && lessonTo == null;

  /// Whether this is [lesson]'s teacher being absent while it is on. A
  /// teacher of another profile's school is someone else.
  bool absentFor(Lesson lesson) {
    if (kind != FreeDayKind.teacher ||
        lesson.source != source ||
        teacher.isEmpty ||
        lesson.teacher != teacher ||
        !covers(lesson.start)) {
      return false;
    }
    final start = lesson.start.hour * 60 + lesson.start.minute;
    final end = lesson.end.hour * 60 + lesson.end.minute;
    return (timeFrom == null || timeFrom! < end) &&
        (timeTo == null || timeTo! > start);
  }
}

class SchoolAnnouncement {
  const SchoolAnnouncement({
    required this.id,
    required this.title,
    required this.content,
    required this.author,
    required this.createdAt,
    required this.validUntil,
    required this.read,
    this.source,
  });
  final String id;
  final String title;
  final String content;
  final String author;
  final DateTime createdAt;
  final DateTime? validUntil;
  final bool read;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  /// This announcement as [source]'s, under [id].
  SchoolAnnouncement withSource(String? source, {required String id}) =>
      SchoolAnnouncement(
        id: id,
        title: title,
        content: content,
        author: author,
        createdAt: createdAt,
        validUntil: validUntil,
        read: read,
        source: source,
      );
}

enum NoticeTone { positive, neutral, negative }

class StudentNotice {
  const StudentNotice({
    required this.id,
    required this.text,
    required this.category,
    required this.teacher,
    required this.date,
    required this.tone,
    this.source,
  });
  final String id;
  final String text;
  final String category;
  final String teacher;
  final DateTime date;
  final NoticeTone tone;

  /// The profile it comes from when every profile is shown together, its
  /// id then begun with that profile's; null in a single profile's view.
  final String? source;

  /// This notice as [source]'s, under [id].
  StudentNotice withSource(String? source, {required String id}) =>
      StudentNotice(
        id: id,
        text: text,
        category: category,
        teacher: teacher,
        date: date,
        tone: tone,
        source: source,
      );
}

/// A school's draw for a calendar date, scoped to its profile when combined.
/// A date is deliberately stored without UTC conversion: it is not an instant.
class LuckyNumber {
  const LuckyNumber({required this.number, required this.day, this.source});
  final int number;
  final DateTime day;
  final String? source;

  bool isFor(DateTime date) =>
      day.year == date.year && day.month == date.month && day.day == date.day;

  LuckyNumber withSource(String profileId) =>
      LuckyNumber(number: number, day: day, source: profileId);

  Map<String, Object?> toJson() => {
    'number': number,
    'day':
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
    if (source != null) 'source': source,
  };

  static LuckyNumber? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final value = raw['number'];
    final number = value is int
        ? value
        : value is String
        ? int.tryParse(value)
        : null;
    final date = raw['day'];
    if (number == null ||
        number <= 0 ||
        date is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
      return null;
    }
    final day = DateTime.tryParse(date);
    if (day == null ||
        day.year < 1 ||
        day.year != int.parse(date.substring(0, 4)) ||
        day.month != int.parse(date.substring(5, 7)) ||
        day.day != int.parse(date.substring(8, 10))) {
      return null;
    }
    return LuckyNumber(
      number: number,
      day: day,
      source: raw['source'] is String ? raw['source'] as String : null,
    );
  }
}

class AppSnapshot {
  const AppSnapshot({
    required this.profile,
    required this.lessons,
    required this.grades,
    required this.events,
    required this.messages,
    required this.attendance,
    required this.announcements,
    required this.notices,
    required this.lastSync,
    this.messagesError,
    this.providerData = const {},
    this.moduleErrors = const {},
    this.attendanceComplete = true,
    this.sentMessages = const [],
    this.freeDays = const [],
    this.luckyNumbers = const [],
  });
  final StudentProfile profile;
  final Map<String, Object?> providerData;
  final Map<String, String> moduleErrors;
  final bool attendanceComplete;
  final List<Lesson> lessons;
  final List<Grade> grades;
  final List<SchoolEvent> events;
  final List<SchoolMessage> messages;
  final AppError? messagesError;

  /// Loaded when the Sent folder is opened; a sync leaves them as they are.
  final List<SchoolMessage> sentMessages;
  final List<AttendanceRecord> attendance;
  final List<SchoolAnnouncement> announcements;
  final List<StudentNotice> notices;

  /// Holidays, the class's days off and teachers' absences.
  final List<FreeDay> freeDays;
  final List<LuckyNumber> luckyNumbers;
  final DateTime lastSync;
  int get unreadMessages => messages.where((item) => item.unread).length;
  int get absences => attendance
      .where(
        (item) =>
            item.kind == AttendanceKind.absent ||
            item.kind == AttendanceKind.absentExcused,
      )
      .length;
  AppSnapshot copyWith({
    List<Lesson>? lessons,
    List<SchoolEvent>? events,
    List<SchoolMessage>? messages,
    List<SchoolMessage>? sentMessages,
    List<FreeDay>? freeDays,
    List<LuckyNumber>? luckyNumbers,
    DateTime? lastSync,
  }) => AppSnapshot(
    profile: profile,
    providerData: providerData,
    moduleErrors: moduleErrors,
    attendanceComplete: attendanceComplete,
    lessons: lessons ?? this.lessons,
    grades: grades,
    events: events ?? this.events,
    messages: messages ?? this.messages,
    messagesError: messagesError,
    sentMessages: sentMessages ?? this.sentMessages,
    attendance: attendance,
    announcements: announcements,
    notices: notices,
    freeDays: freeDays ?? this.freeDays,
    luckyNumbers: luckyNumbers ?? this.luckyNumbers,
    lastSync: lastSync ?? this.lastSync,
  );

  /// [message] just sent, at the top of the Sent folder.
  AppSnapshot withoutMessage(SchoolMessage message) => copyWith(
    messages: message.sent
        ? messages
        : messages.where((item) => item.id != message.id).toList(),
    sentMessages: message.sent
        ? sentMessages.where((item) => item.id != message.id).toList()
        : sentMessages,
  );

  AppSnapshot withSent(SchoolMessage message) => copyWith(
    sentMessages: [
      message,
      ...sentMessages.where((item) => item.id != message.id),
    ],
  );

  /// After [message] was opened: a received one is read now, and a sent one
  /// learns all its recipients and whether they have read it.
  AppSnapshot withOpened(SchoolMessage message, SchoolMessageContent content) {
    if (!message.sent) {
      return copyWith(
        messages: [
          for (final item in messages)
            item.id == message.id ? item.copyWith(unread: false) : item,
        ],
      );
    }
    if (content.recipients.isEmpty) return this;
    final states = content.recipients.map((item) => item.read);
    final read = states.contains(null)
        ? null
        : states.every((value) => value == true);
    return copyWith(
      sentMessages: [
        for (final item in sentMessages)
          item.id == message.id
              ? item.copyWith(
                  recipients: [
                    for (final recipient in content.recipients) recipient.name,
                  ],
                  // An unknown state leaves what the list said.
                  recipientRead: read,
                )
              : item,
      ],
    );
  }
}

/// How the school answered an excuse note sent through the diary's own
/// e-Usprawiedliwienia module.
enum JustificationState { pending, accepted, rejected, unknown }

/// The state a diary's status word stands for, whichever language it is in;
/// [JustificationState.unknown] for a word not known yet.
JustificationState justificationState(String status) {
  final word = status.toLowerCase();
  bool any(List<String> parts) => parts.any(word.contains);
  if (any(['accept', 'approv', 'zaakcept', 'zatwierdz', 'uwzgl'])) {
    return JustificationState.accepted;
  }
  if (any(['reject', 'denied', 'decline', 'odrzu', 'odmow', 'odmów'])) {
    return JustificationState.rejected;
  }
  if (any([
    'pend',
    'wait',
    'new',
    'send',
    'sent',
    'oczek',
    'nowe',
    'wysł',
    'wysl',
  ])) {
    return JustificationState.pending;
  }
  return JustificationState.unknown;
}

/// An excuse note the diary's own module keeps: sent from the diary's site
/// or app, with the school's answer.
class SchoolJustification {
  const SchoolJustification({
    required this.id,
    required this.message,
    required this.status,
    this.postedAt,
    this.from,
    this.to,
    this.justified = 0,
    this.teachers = const [],
    this.lessons = 0,
  });

  final String id;
  final String message;

  /// The status as the diary words it.
  final String status;
  final DateTime? postedAt;
  final DateTime? from;
  final DateTime? to;

  /// How many absences it excused.
  final int justified;

  /// The teachers told of it, by name when the diary gives one.
  final List<String> teachers;
  final int lessons;

  JustificationState get state => justificationState(status);
}
