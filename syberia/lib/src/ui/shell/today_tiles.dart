part of '../app_shell.dart';

/// One tile on Today: which it is, the lucky number it shows when it is
/// that one, and its size.
typedef _TileItem = ({TodayTile tile, LuckyNumber? number, TileSize size});

/// The tiles that show on Today, in the user's order. The lucky
/// number is a tile for each of [lucky]; [only] keeps just those tiles.
List<_TileItem> _shownTiles(
  AppController controller, {
  required List<LuckyNumber> lucky,
  Set<TodayTile>? only,
}) => [
  for (final entry in controller.todayTiles.tiles)
    if (only == null || only.contains(entry.tile))
      if (entry.tile == TodayTile.lucky)
        for (final number in lucky)
          (tile: entry.tile, number: number, size: entry.size)
      else if (controller.showsTodayTile(entry.tile))
        (tile: entry.tile, number: null, size: entry.size),
];

/// The figures as tiles of the sizes and on the places the user chose, in
/// two columns: the average, attendance, the unread messages and the lucky
/// number. A place left free stays empty. Every tile has a row of its own
/// with large text.
class _TileWidgets extends StatelessWidget {
  const _TileWidgets(this.controller, {required this.items});
  final AppController controller;
  final List<_TileItem> items;

  @override
  Widget build(BuildContext context) {
    final facts = _TileFacts(controller, clock.now());
    final oneColumn = _glassLargeText(context);
    final places = _tilePlaces(
      items,
      controller.todayTiles.spots,
      oneColumn: oneColumn,
    );
    return _TileGrid(
      key: const ValueKey('today-widgets'),
      oneColumn: oneColumn,
      children: [
        for (final place in places)
          _GridCell(
            spot: place.spot,
            size: place.size,
            child: _todayTile(context, facts, place.tile),
          ),
      ],
    );
  }
}

/// Where [items] stand: on their [spots], a second lucky number after the
/// others. With [oneColumn] each has a row, in the order they are read in.
List<TilePlace<_TileItem>> _tilePlaces(
  List<_TileItem> items,
  Map<TodayTile, TileSpot> spots, {
  bool oneColumn = false,
  bool compact = true,
}) {
  final seen = <TodayTile>{};
  final places = arrangeTiles([
    for (final item in items)
      (item, item.size, seen.add(item.tile) ? spots[item.tile] : null),
  ], compact: compact);
  return oneColumn ? _inOneColumn(places) : places;
}

/// [places] in the order they are read in, each on a row of its own.
List<TilePlace<T>> _inOneColumn<T>(List<TilePlace<T>> places) {
  var row = 0;
  return [
    for (final place in places)
      (
        tile: place.tile,
        size: place.size,
        spot: (column: 0, row: (row += place.size.rows) - place.size.rows),
      ),
  ];
}

const double _tileGridGap = 12;

/// Where a child of a [_TileGrid] stands.
class _TileGridData extends ContainerBoxParentData<RenderBox> {
  TileSpot spot = (column: 0, row: 0);
  TileSize size = TileSize.small;
}

/// Puts its child on [spot] of a [_TileGrid], taking the cells of [size].
class _GridCell extends ParentDataWidget<_TileGridData> {
  const _GridCell({
    required this.spot,
    required this.size,
    required super.child,
    super.key,
  });

  final TileSpot spot;
  final TileSize size;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _TileGridData;
    if (data.spot == spot && data.size == size) return;
    data
      ..spot = spot
      ..size = size;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _TileGrid;
}

/// Tiles in two columns. A row is as tall as the tallest tile of one row
/// in it, and [_tileRowHeight] at least; a tile of two rows takes both and
/// the gap between, and makes the second taller if it needs to be. With
/// [oneColumn] every tile is as wide as the grid.
class _TileGrid extends MultiChildRenderObjectWidget {
  const _TileGrid({required super.children, this.oneColumn = false, super.key});

  final bool oneColumn;

  @override
  _RenderTileGrid createRenderObject(BuildContext context) =>
      _RenderTileGrid(oneColumn);

  @override
  void updateRenderObject(BuildContext context, _RenderTileGrid renderObject) =>
      renderObject.oneColumn = oneColumn;
}

class _RenderTileGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TileGridData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TileGridData> {
  _RenderTileGrid(this._oneColumn);

  bool _oneColumn;
  bool get oneColumn => _oneColumn;
  set oneColumn(bool value) {
    if (value == _oneColumn) return;
    _oneColumn = value;
    markNeedsLayout();
  }

  /// The top and the height of each row, as last laid out.
  List<double> _tops = const [];
  List<double> _heights = const [];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TileGridData) child.parentData = _TileGridData();
  }

  double _columnWidth(double width) =>
      oneColumn ? width : (width - _tileGridGap) / 2;

  double _widthOf(_TileGridData data, double width) =>
      oneColumn || data.size.columns == 2 ? width : _columnWidth(width);

  /// The rows' heights, each child measured by [measure].
  List<double> _rows(
    double width,
    Size Function(RenderBox child, BoxConstraints constraints) measure,
  ) {
    var count = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _TileGridData;
      count = math.max(count, data.spot.row + data.size.rows);
    }
    final heights = List<double>.filled(count, _tileRowHeight);
    BoxConstraints loose(_TileGridData data) =>
        BoxConstraints.tightFor(width: _widthOf(data, width));
    for (final rows in const [1, 2]) {
      for (var child = firstChild; child != null; child = childAfter(child)) {
        final data = child.parentData! as _TileGridData;
        if (data.size.rows != rows) continue;
        final needs = measure(child, loose(data)).height;
        final row = data.spot.row;
        if (rows == 1) {
          heights[row] = math.max(heights[row], needs);
        } else {
          final has = heights[row] + _tileGridGap + heights[row + 1];
          if (needs > has) heights[row + 1] += needs - has;
        }
      }
    }
    return heights;
  }

  static double _total(List<double> heights) => heights.isEmpty
      ? 0
      : heights.reduce((a, b) => a + b) + _tileGridGap * (heights.length - 1);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final heights = _rows(
      constraints.maxWidth,
      ChildLayoutHelper.dryLayoutChild,
    );
    return constraints.constrain(Size(constraints.maxWidth, _total(heights)));
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final heights = _rows(width, ChildLayoutHelper.layoutChild);
    final tops = <double>[];
    var top = 0.0;
    for (final height in heights) {
      tops.add(top);
      top += height + _tileGridGap;
    }
    _tops = tops;
    _heights = heights;
    final column = _columnWidth(width);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _TileGridData;
      final row = data.spot.row;
      final height = data.size.rows == 2
          ? heights[row] + _tileGridGap + heights[row + 1]
          : heights[row];
      // At least as tall as its rows, not exactly: a tile whose text grows
      // after a sync lays the grid out again, and its row grows with it.
      final tileWidth = _widthOf(data, width);
      child.layout(
        BoxConstraints(
          minWidth: tileWidth,
          maxWidth: tileWidth,
          minHeight: height,
        ),
        parentUsesSize: true,
      );
      data.offset = Offset(
        oneColumn ? 0 : data.spot.column * (column + _tileGridGap),
        tops[row],
      );
    }
    size = constraints.constrain(Size(width, _total(heights)));
  }

  /// Where [dy] falls, counted in rows: 1.5 is the middle of the second.
  /// Each row reaches half a gap up and down; below the last the rows go
  /// on, as tall as the least.
  double rowAt(double dy) {
    for (var row = 0; row < _tops.length; row++) {
      final from = _tops[row] - _tileGridGap / 2;
      final span = _heights[row] + _tileGridGap;
      if (dy < from + span) return row + ((dy - from) / span).clamp(0.0, 1.0);
    }
    final past = dy - _total(_heights) - _tileGridGap / 2;
    return _tops.length + past / (_tileRowHeight + _tileGridGap);
  }

  /// The cell [local] falls in. Below the last row the rows go on, as tall
  /// as the least.
  TileSpot cellAt(Offset local) {
    final column = oneColumn || local.dx < size.width / 2 ? 0 : 1;
    for (var row = 0; row < _tops.length; row++) {
      if (local.dy < _tops[row] + _heights[row] + _tileGridGap / 2) {
        return (column: column, row: row);
      }
    }
    final past = local.dy - _total(_heights) - _tileGridGap / 2;
    return (
      column: column,
      row: _tops.length + (past / (_tileRowHeight + _tileGridGap)).floor(),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// What the tiles show, worked out once for all of them.
class _TileFacts {
  _TileFacts(this.controller, this.now) {
    final data = controller.snapshot;
    settings = controller.gradeAverage;
    final semester = _preferredSemester(data.grades);
    grades = data.grades.where((grade) => grade.semester == semester).toList();
    average = settings.average(grades);
    final bySubject = <String, List<Grade>>{};
    for (final grade in grades) {
      (bySubject[grade.subject] ??= []).add(grade);
    }
    subjects = [
      for (final MapEntry(:key, :value) in bySubject.entries)
        if (settings.average(value) case final average?)
          (subject: key, average: average),
    ]..sort((a, b) => b.average.compareTo(a.average));
    attendance = data.attendance;
    present = attendance.where((item) => item.kind.countsAsPresence).length;
    toExcuse = _absencesToExcuse(data, now).length;
    unread = data.messages.where((item) => item.unread).toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    unreadCount = data.unreadMessages;
    senders = {for (final message in unread) message.sender}.toList();
  }

  final AppController controller;
  final DateTime now;
  late final GradeAverageSettings settings;
  late final List<Grade> grades;
  late final double? average;
  late final List<({String subject, double average})> subjects;
  late final List<AttendanceRecord> attendance;
  late final int present;
  late final int toExcuse;
  late final List<SchoolMessage> unread;
  late final int unreadCount;
  late final List<String> senders;

  double? get presence =>
      attendance.isEmpty ? null : present / attendance.length;

  /// The days with absences, the latest first: what was missed on each.
  List<({DateTime day, List<AttendanceRecord> records})> get absenceDays {
    final days = <DateTime, List<AttendanceRecord>>{};
    for (final record in attendance) {
      if (record.kind == AttendanceKind.absent ||
          record.kind == AttendanceKind.absentExcused) {
        final day = DateTime(
          record.date.year,
          record.date.month,
          record.date.day,
        );
        (days[day] ??= []).add(record);
      }
    }
    final list = [
      for (final MapEntry(:key, :value) in days.entries)
        (day: key, records: value),
    ]..sort((a, b) => b.day.compareTo(a.day));
    return list;
  }
}

/// The least height of a small or wide tile: a row of the grid. A large
/// tile takes two rows and the gap between them, whatever it has to show.
const double _tileRowHeight = 104;

/// [item] as a tile of its size. [onTap] stands in for opening the page the
/// tile is of, as in edit mode.
Widget _todayTile(
  BuildContext context,
  _TileFacts facts,
  _TileItem item, {
  VoidCallback? onTap,
  Key? key,
}) => ConstrainedBox(
  constraints: BoxConstraints(
    minHeight: item.size.rows == 2 ? _tileRowHeight * 2 + 12 : _tileRowHeight,
  ),
  child: _tileOf(context, facts, item, onTap: onTap, key: key),
);

Widget _tileOf(
  BuildContext context,
  _TileFacts facts,
  _TileItem item, {
  VoidCallback? onTap,
  Key? key,
}) {
  final controller = facts.controller;
  void open(int page) => controller.selectTab(page);
  switch (item.tile) {
    case TodayTile.grades:
      return _GradesTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-grades'),
        onTap: onTap ?? () => open(_Pages.grades),
      );
    case TodayTile.attendance:
      return _AttendanceTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-absences'),
        onTap: onTap ?? () => open(_Pages.attendance),
      );
    case TodayTile.messages:
      return _MessagesTodayTile(
        facts,
        size: item.size,
        key: key ?? const ValueKey('summary-messages'),
        onTap: onTap ?? () => open(_Pages.messages),
      );
    case TodayTile.lucky:
      return _LuckyTodayTile(
        item.number,
        size: item.size,
        key: key ?? ValueKey('today-lucky-number-${item.number?.source ?? ''}'),
        onTap: onTap,
      );
    case TodayTile.daysOff:
      return _DaysOffTodayTile(
        facts,
        key: key ?? const ValueKey('summary-days-off'),
        onTap: onTap ?? () => open(_Pages.timetable),
      );
  }
}

/// How many days are left until the next days off; with none to come, a
/// dash. Days off under way are the lesson card's to tell.
class _DaysOffTodayTile extends StatelessWidget {
  const _DaysOffTodayTile(this.facts, {this.onTap, super.key});
  final _TileFacts facts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final now = facts.now;
    final today = DateTime(now.year, now.month, now.day);
    final day =
        (facts.controller.snapshot.freeDays
                .where((day) => day.wholeDays && day.from.isAfter(today))
                .toList()
              ..sort((a, b) => a.from.compareTo(b.from)))
            .firstOrNull;
    final tone = SubjectColors.tone(46, Theme.of(context).brightness);
    final icon = AppIcon(
      Icons.beach_access_rounded,
      size: 28,
      color: tone.accent,
    );
    if (day == null) {
      return _SmallTile(
        label: context.tr('tileDaysOff'),
        value: '–',
        trailing: icon,
        caption: context.tr('widgetNoBreaks'),
        onTap: onTap,
      );
    }
    final name = day.name.isEmpty
        ? context.tr(
            day.kind == FreeDayKind.school ? 'freeDaySchool' : 'freeDayClass',
          )
        : _capitalize(day.name);
    return _SmallTile(
      label: context.tr('tileDaysOff'),
      mark: day.source,
      value: _plural(context, calendarDaysBetween(today, day.from), 'days'),
      trailing: icon,
      caption: name,
      onTap: onTap,
    );
  }
}

/// The card under a tile, of [tone] or of the screen's colours, in the
/// design's look.
class _TileCard extends StatelessWidget {
  const _TileCard({required this.child, this.tone, this.onTap});
  final Widget child;
  final _TileTone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) =>
      _TileLook.of(context).card(tone: tone, onTap: onTap, child: child);
}

/// A wide tile's two halves side by side, or a tall one's one above the
/// other. With [narrowFirst] the first half is as wide as it needs, within
/// bounds, rather than five elevenths.
Widget _split(
  TileSize size, {
  required Widget first,
  required Widget second,
  _TileTone? tone,
  VoidCallback? onTap,
  bool narrowFirst = false,
}) => _TileCard(
  tone: tone,
  onTap: onTap,
  child: size == TileSize.tall
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [first, const SizedBox(height: 14), second],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (narrowFirst)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96, maxWidth: 140),
                child: first,
              )
            else
              Expanded(flex: 5, child: first),
            const SizedBox(width: 16),
            Expanded(flex: 6, child: second),
          ],
        ),
);

/// The colour of a tile's figures, and of its quieter lines.
Color _tileText(BuildContext context) =>
    _TileInk.of(context)?.text ?? Theme.of(context).colorScheme.onSurface;

Color _tileMuted(BuildContext context) =>
    _TileInk.of(context)?.muted ??
    Theme.of(context).colorScheme.onSurfaceVariant;

/// The small line naming what a tile shows.
/// Smaller rather than broken inside a word on a narrow tile.
Widget _tileLabel(BuildContext context, String text, {Color? color}) =>
    _WholeWords(
      text,
      maxLines: 2,
      style: _TileLook.of(context)
          .label(color ?? _tileMuted(context))
          ?.copyWith(overflow: TextOverflow.ellipsis),
    );

/// A figure that counts its way to a new value: the number and how it is
/// written.
typedef _Count = ({double value, String Function(double value) format});

/// A tile's big figure. In the Material designs, a figure with a [count]
/// counts its way to a new value after a sync, as the old summary's did.
Widget _tileValue(
  BuildContext context,
  String text, {
  double size = 28,
  _Count? count,
  Color? color,
}) {
  final look = _TileLook.of(context);
  final style = look.value(color ?? _tileText(context), size: size);
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: count == null || look.glass
        ? Text(text, style: style)
        : TweenAnimationBuilder<double>(
            tween: Tween(end: count.value),
            duration: _motion(context, const Duration(milliseconds: 700)),
            curve: look.expressive
                ? Easing.emphasizedDecelerate
                : Curves.easeOutCubic,
            builder: (context, shown, _) => Text(
              shown == count.value ? text : count.format(shown),
              style: style,
            ),
          ),
  );
}

Widget _tileCaption(BuildContext context, String text) => _WholeWords(
  text,
  maxLines: 2,
  style: _TileLook.of(context)
      .caption(_tileMuted(context))
      ?.copyWith(overflow: TextOverflow.ellipsis),
);

/// The heading of a large tile: what it shows and its figure, a note at the
/// end of the row.
Widget _largeHeading(
  BuildContext context,
  String label,
  String value, {
  String? note,
  _Count? count,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.end,
  children: [
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tileLabel(context, label),
          const SizedBox(height: 4),
          _tileValue(context, value, count: count),
        ],
      ),
    ),
    if (note != null) ...[
      const SizedBox(width: 12),
      Flexible(child: _tileCaption(context, note)),
    ],
  ],
);

/// A small tile: what it shows, its figure with [trailing] beside it, and
/// a line under it.
class _SmallTile extends StatelessWidget {
  const _SmallTile({
    required this.label,
    required this.value,
    this.trailing,
    this.below,
    this.caption,
    this.mark,
    this.tone,
    this.count,
    this.onTap,
  });

  final String label;
  final String value;
  final _Count? count;
  final Widget? trailing;
  final Widget? below;
  final String? caption;

  /// The profile it is of, in the view together.
  final String? mark;
  final _TileTone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final colors = look.colors;
    final text = tone?.text ?? colors.onSurface;
    final muted = tone?.muted ?? colors.onSurfaceVariant;
    final labelText = _WholeWords(
      label,
      maxLines: 2,
      style: look.label(muted)?.copyWith(overflow: TextOverflow.ellipsis),
    );
    return look.card(
      tone: tone,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mark != null) _MarkedTitle(labelText, mark) else labelText,
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _tileValue(context, value, count: count, color: text),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          if (below != null) ...[const SizedBox(height: 6), below!],
          if (caption != null) ...[
            const SizedBox(height: 6),
            _WholeWords(
              caption!,
              maxLines: 2,
              style: look
                  .caption(muted)
                  ?.copyWith(overflow: TextOverflow.ellipsis),
            ),
          ],
        ],
      ),
    );
  }
}

/// How the grades spread, from the lowest to the highest: a bar of each
/// grade's colour, as long as there are of it.
class _GradeSpread extends StatelessWidget {
  const _GradeSpread(this.grades, {required this.settings});
  final List<Grade> grades;
  final GradeAverageSettings settings;

  @override
  Widget build(BuildContext context) {
    final counts = <int, int>{};
    for (final grade in grades) {
      final value = settings.valueOf(grade.value);
      if (value == null) continue;
      final whole = value.round().clamp(1, 6);
      counts[whole] = (counts[whole] ?? 0) + 1;
    }
    if (counts.isEmpty) return const SizedBox.shrink();
    final look = _TileLook.of(context);
    final brightness = Theme.of(context).brightness;
    final values = counts.keys.toList()..sort();
    return ExcludeSemantics(
      child: SizedBox(
        height: look.bar,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, value) in values.indexed) ...[
              if (index > 0) SizedBox(width: look.expressive ? 3 : 2),
              Expanded(
                flex: counts[value]!,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: SubjectColors.grade(
                      value.toDouble(),
                      brightness,
                    ).accent,
                    borderRadius: BorderRadius.circular(look.barRadius),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A ring filled as far as [value], from 0 to 1, in the colour of how good
/// that is.
class _TileRing extends StatelessWidget {
  const _TileRing(this.value);
  final double value;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final color = look.status(value);
    if (look.glass) {
      return ExcludeSemantics(
        child: SizedBox.square(
          dimension: 34,
          child: CircularProgressIndicator(
            value: value.clamp(0.0, 1.0),
            strokeWidth: 5,
            strokeCap: StrokeCap.round,
            color: color,
            backgroundColor: color.withValues(alpha: 0.18),
          ),
        ),
      );
    }
    // Material 3's ring of 2024: rounded ends, a gap before its track.
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 36,
        child: CustomPaint(
          painter: _RingPainter(
            value: value.clamp(0.0, 1.0),
            width: look.expressive ? 5 : 4,
            color: color,
            track: _tileText(context).withValues(alpha: 0.14),
          ),
        ),
      ),
    );
  }
}

/// A ring as Material 3 draws it since 2024: the filled part from the top
/// with rounded ends, and the track after a gap.
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.width,
    required this.color,
    required this.track,
  });

  final double value;
  final double width;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final radius = rect.width / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    // The gap between the two, as an angle, beside the round ends.
    final gap = value <= 0 || value >= 1 ? 0.0 : (4 + width) / radius;
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * value;
    final rest = 2 * math.pi - sweep - 2 * gap;
    if (rest > 0) {
      canvas.drawArc(
        rect,
        start + sweep + gap,
        rest,
        false,
        paint..color = track,
      );
    }
    if (sweep > 0) {
      canvas.drawArc(rect, start, sweep, false, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.width != width ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

/// Who the unread messages are from, their initials overlapping.
class _TileAvatars extends StatelessWidget {
  const _TileAvatars(this.senders);
  final Iterable<String> senders;

  @override
  Widget build(BuildContext context) {
    final list = senders.toList();
    const size = 30.0;
    const step = 20.0;
    final edge = _TileInk.of(context)?.background ?? _glassCardColor(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: size + step * (list.length - 1),
        height: size,
        child: Stack(
          children: [
            for (final (index, sender) in list.indexed)
              PositionedDirectional(
                start: step * index,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: edge, width: 2),
                  ),
                  child: _SenderAvatar(sender, radius: size / 2 - 2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GradesTodayTile extends StatelessWidget {
  const _GradesTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = _TileLook.of(context).toneOf(context, TodayTile.grades);
    final value = facts.average == null
        ? '–'
        : _decimal(context, facts.average!);
    final count = facts.grades.isEmpty
        ? null
        : _plural(context, facts.grades.length, 'grades');
    final label = context.tr('averageGrade');
    final average = facts.average;
    final _Count? counting = average == null
        ? null
        : (value: average, format: (shown) => _decimal(context, shown));
    switch (size) {
      case TileSize.small:
        return _SmallTile(
          label: label,
          value: value,
          count: counting,
          below: _GradeSpread(facts.grades, settings: facts.settings),
          caption: count,
          tone: tone,
          onTap: onTap,
        );
      case TileSize.wide:
      case TileSize.tall:
        final subjects = facts.subjects;
        // The two best and the weakest.
        final shown = subjects.length <= 3
            ? subjects
            : [subjects[0], subjects[1], subjects.last];
        return _split(
          size,
          tone: tone,
          onTap: onTap,
          first: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tileLabel(context, label),
              const SizedBox(height: 6),
              _tileValue(context, value, count: counting),
              const SizedBox(height: 6),
              _GradeSpread(facts.grades, settings: facts.settings),
            ],
          ),
          second: shown.isEmpty
              ? _tileCaption(context, count ?? context.tr('tileNoGrades'))
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (index, item) in shown.indexed) ...[
                      if (index > 0) const SizedBox(height: 7),
                      _SubjectLine(item.subject, item.average),
                    ],
                  ],
                ),
        );
      case TileSize.large:
        return _TileCard(
          tone: tone,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _largeHeading(
                context,
                label,
                value,
                note: count,
                count: counting,
              ),
              const SizedBox(height: 10),
              if (facts.subjects.isEmpty)
                _tileCaption(context, context.tr('tileNoGrades'))
              else
                for (final (index, item) in facts.subjects.take(6).indexed) ...[
                  if (index > 0) const SizedBox(height: 9),
                  _SubjectLine(item.subject, item.average, bar: true),
                ],
            ],
          ),
        );
    }
  }
}

/// A subject and its average, with a bar as long as the average is high.
class _SubjectLine extends StatelessWidget {
  const _SubjectLine(this.subject, this.average, {this.bar = false});
  final String subject;
  final double average;
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final ink = _TileInk.of(context);
    final style = look.line(color: ink?.text);
    final figure = Text(
      _decimal(context, average),
      style: style?.copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: _tabular,
      ),
    );
    final name = Text(
      subject,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!bar) {
      return Row(
        children: [
          Expanded(child: name),
          const SizedBox(width: 8),
          figure,
        ],
      );
    }
    // On a tile of its own colour, the bars in it; else each in the colour
    // of its average, as the grades have them.
    final color =
        ink?.accent ??
        SubjectColors.grade(average, look.theme.brightness).accent;
    return Row(
      children: [
        SizedBox(width: 96, child: name),
        const SizedBox(width: 10),
        Expanded(
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(look.barRadius),
              child: LinearProgressIndicator(
                value: (average / 6).clamp(0.0, 1.0),
                minHeight: look.bar,
                color: color,
                backgroundColor: _tileText(context)
                    .withValues(alpha: look.glass ? 0.08 : 0.12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 40,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: figure,
          ),
        ),
      ],
    );
  }
}

class _AttendanceTodayTile extends StatelessWidget {
  const _AttendanceTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final tone = look.toneOf(context, TodayTile.attendance);
    final presence = facts.presence;
    final value = presence == null ? '–' : _percent(context, presence * 100);
    final _Count? counting = presence == null
        ? null
        : (value: presence * 100, format: (shown) => _percent(context, shown));
    final note = facts.toExcuse == 0
        ? null
        : '${context.tr('todayToExcuse')}: ${facts.toExcuse}';
    switch (size) {
      case TileSize.small:
        return _SmallTile(
          label: context.tr('attendanceRate'),
          value: value,
          count: counting,
          trailing: presence == null ? null : _TileRing(presence),
          caption: note,
          tone: tone,
          onTap: onTap,
        );
      case TileSize.wide:
      case TileSize.tall:
        final days = facts.absenceDays.take(2).toList();
        return _split(
          size,
          tone: tone,
          onTap: onTap,
          first: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tileLabel(context, context.tr('attendanceRate')),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(child: _tileValue(context, value, count: counting)),
                  if (presence != null) ...[
                    const SizedBox(width: 8),
                    _TileRing(presence),
                  ],
                ],
              ),
              if (note != null) ...[
                const SizedBox(height: 6),
                _tileCaption(context, note),
              ],
            ],
          ),
          second: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('tileLastAbsences'),
                  style: look
                      .caption(_tileMuted(context))
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 7),
                if (days.isEmpty)
                  _tileCaption(context, context.tr('tileNoAbsences'))
                else
                  for (final (index, day) in days.indexed) ...[
                    if (index > 0) const SizedBox(height: 7),
                    Text(
                      '${_shortWeekday(context, day.day)} '
                      '${_shortDate(context, day.day)} · '
                      '${day.records.length == 1 ? day.records.first.subject : _lessonCount(context, day.records.length)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: look.line(color: _TileInk.of(context)?.text),
                    ),
                  ],
              ],
            ),
          ),
        );
      case TileSize.large:
        return _TileCard(
          tone: tone,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _largeHeading(
                context,
                context.tr('attendanceThisWeek'),
                value,
                note: note,
                count: counting,
              ),
              const SizedBox(height: 12),
              _AttendanceWeek(facts),
            ],
          ),
        );
    }
  }
}

/// This week from Monday to Friday, a dot for each lesson in the colour of
/// how it was attended, and what the colours mean.
class _AttendanceWeek extends StatelessWidget {
  const _AttendanceWeek(this.facts);
  final _TileFacts facts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = _TileLook.of(context);
    final (:present, :absent, :late) = look.attendance;
    final other = _tileText(context).withValues(alpha: 0.25);
    final mutedColor = _tileMuted(context);
    Color colorOf(AttendanceKind kind) => switch (kind) {
      AttendanceKind.present => present,
      AttendanceKind.absent || AttendanceKind.absentExcused => absent,
      AttendanceKind.late || AttendanceKind.lateExcused => late,
      _ => other,
    };
    final now = facts.now;
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: mutedColor,
    );
    Widget dot(Color color, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    Widget legend(Color color, String key) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot(color, 8),
        const SizedBox(width: 5),
        Text(context.tr(key), style: look.caption(mutedColor)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < 5; index++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final day = DateTime(
                        monday.year,
                        monday.month,
                        monday.day + index,
                      );
                      final records =
                          facts.attendance
                              .where((record) => _sameDay(record.date, day))
                              .toList()
                            ..sort(
                              (a, b) =>
                                  a.lessonNumber.compareTo(b.lessonNumber),
                            );
                      return Column(
                        children: [
                          Text(
                            _shortWeekday(context, day).toUpperCase(),
                            style: muted,
                          ),
                          const SizedBox(height: 5),
                          if (records.isEmpty)
                            Text('–', style: muted)
                          else
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 4,
                              runSpacing: 5,
                              children: [
                                for (final record in records)
                                  dot(colorOf(record.kind), 14),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            legend(present, 'tilePresent'),
            legend(absent, 'tileAbsent'),
            legend(late, 'tileLate'),
          ],
        ),
      ],
    );
  }
}

class _MessagesTodayTile extends StatelessWidget {
  const _MessagesTodayTile(
    this.facts, {
    required this.size,
    this.onTap,
    super.key,
  });
  final _TileFacts facts;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final tone = look.toneOf(context, TodayTile.messages);
    final senders = facts.senders;
    final label = context.tr('messagesUnread');
    final value = '${facts.unreadCount}';
    switch (size) {
      case TileSize.small:
        return _SmallTile(
          label: label,
          value: value,
          trailing: senders.isEmpty ? null : _TileAvatars(senders.take(3)),
          caption: senders.isEmpty
              ? context.tr('messagesAllRead')
              : senders.length == 1
              ? context.trArgs('todayUnreadFrom', {'sender': senders.first})
              : context.trArgs('todayUnreadFromMore', {
                  'sender': senders.first,
                  'more': '${senders.length - 1}',
                }),
          tone: tone,
          onTap: onTap,
        );
      case TileSize.wide:
      case TileSize.tall:
        final shown = facts.unread.take(2).toList();
        return _split(
          size,
          tone: tone,
          onTap: onTap,
          // As wide as its label, which is one long word in some languages
          // and must not break inside it.
          narrowFirst: true,
          first: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tileLabel(context, label),
              const SizedBox(height: 6),
              _tileValue(context, value),
            ],
          ),
          second: Builder(
            builder: (context) => shown.isEmpty
                ? _tileCaption(context, context.tr('messagesAllRead'))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (index, message) in shown.indexed) ...[
                        if (index > 0) const SizedBox(height: 8),
                        _tileCaption(context, _from(context, message)),
                        _subject(context, message),
                      ],
                    ],
                  ),
          ),
        );
      case TileSize.large:
        final shown = facts.unread.take(3).toList();
        return _TileCard(
          tone: tone,
          onTap: onTap,
          child: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _tileLabel(context, label)),
                    Text(value, style: _count(context)),
                  ],
                ),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  _tileCaption(context, context.tr('messagesAllRead'))
                else
                  for (final (index, message) in shown.indexed) ...[
                    if (index > 0) const SizedBox(height: 10),
                    Row(
                      children: [
                        _SenderAvatar(message.sender, radius: 16),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _subject(context, message),
                              _tileCaption(context, _from(context, message)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
              ],
            ),
          ),
        );
    }
  }

  /// The count at the end of a large tile's first row.
  TextStyle? _count(BuildContext context) {
    final look = _TileLook.of(context);
    final color = _TileInk.of(context)?.text;
    return switch (look.look) {
      _TodayLook.glass => look.theme.textTheme.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        fontFeatures: _tabular,
      ),
      _TodayLook.classic => look.theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: color,
        fontFeatures: _tabular,
      ),
      _TodayLook.expressive => look.emphasized.titleLarge?.copyWith(
        color: color,
        fontFeatures: _tabular,
      ),
    };
  }

  String _from(BuildContext context, SchoolMessage message) =>
      '${message.sender} · ${_messageTime(context, message.receivedAt, facts.now)}';

  Widget _subject(BuildContext context, SchoolMessage message) {
    final look = _TileLook.of(context);
    return Text(
      message.subject,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: look.glass
          ? look.theme.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            )
          : look.theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: _TileInk.of(context)?.text,
            ),
    );
  }
}

/// Today's lucky number, warm. With no number today, as in edit mode, a
/// dash.
class _LuckyTodayTile extends StatelessWidget {
  const _LuckyTodayTile(
    this.number, {
    required this.size,
    this.onTap,
    super.key,
  });
  final LuckyNumber? number;
  final TileSize size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = _TileLook.of(context);
    final tone = look.toneOf(context, TodayTile.lucky)!;
    final warm = _luckyScheme(look.theme.brightness);
    final value = number == null ? '–' : '${number!.number}';
    if (size == TileSize.small) {
      return _SmallTile(
        label: context.tr('luckyNumbers'),
        mark: number?.source,
        value: value,
        // A die; in the Expressive design on a shape of its own.
        trailing: look.expressive
            ? ShapeBadge(
                shape: ExpressiveShapes.cookie4,
                size: 40,
                color: tone.accent,
                child: AppIcon(Icons.casino_outlined, color: warm.onPrimary),
              )
            : AppIcon(Icons.casino_outlined, size: 28, color: tone.accent),
        caption: context.tr(
          number == null ? 'tileLuckyNone' : 'luckyNumberToday',
        ),
        tone: tone,
        onTap: onTap,
      );
    }
    final theme = look.theme;
    final figure = switch (look.look) {
      _TodayLook.glass => SizedBox(
        width: 64,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: theme.textTheme.displaySmall?.copyWith(
              fontSize: 52,
              height: 60 / 52,
              fontWeight: FontWeight.w800,
              color: tone.text,
              fontFeatures: _tabular,
            ),
          ),
        ),
      ),
      _TodayLook.classic => SizedBox(
        width: 64,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tone.text,
              fontFeatures: _tabular,
            ),
          ),
        ),
      ),
      // The number on a sunny shape, as a prize.
      _TodayLook.expressive => ShapeBadge(
        key: const ValueKey('today-lucky-shape'),
        shape: ExpressiveShapes.sunny,
        size: 72,
        color: tone.accent,
        child: Text(
          value,
          style: _weighted(
            look.emphasized.headlineMedium,
            FontWeight.w700,
          )?.copyWith(color: warm.onPrimary, fontFeatures: _tabular),
        ),
      ),
    };
    return _TileCard(
      tone: tone,
      onTap: onTap,
      child: Row(
        children: [
          figure,
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MarkedTitle(
                  Text(
                    context.tr('luckyNumbers'),
                    style: look.glass
                        ? theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: tone.text,
                          )
                        : (look.expressive
                                  ? look.emphasized.titleMedium
                                  : theme.textTheme.titleMedium)
                              ?.copyWith(color: tone.text),
                  ),
                  number?.source,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    number == null ? 'tileLuckyNone' : 'luckyNumberWide',
                  ),
                  style: look.glass
                      ? theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          height: 18 / 13,
                          color: tone.text,
                        )
                      : theme.textTheme.bodyMedium?.copyWith(color: tone.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
