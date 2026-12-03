part of '../app_shell.dart';

/// Whether the glass Today is being arranged. It holds no switch where
/// Today cannot be arranged: in the other designs and on a wide screen.
class _TodayEditScope extends InheritedNotifier<ValueNotifier<bool>> {
  const _TodayEditScope({
    required ValueNotifier<bool>? editing,
    required super.child,
  }) : super(notifier: editing);

  /// Whether Today is being arranged; a widget that asks rebuilds with it.
  static bool editingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_TodayEditScope>()
          ?.notifier
          ?.value ??
      false;

  /// The switch of edit mode, without listening to it; null where Today
  /// cannot be arranged.
  static ValueNotifier<bool>? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_TodayEditScope>()?.notifier;
}

String _todayTileLabel(TodayTile tile) => switch (tile) {
  TodayTile.grades => 'averageGrade',
  TodayTile.attendance => 'attendanceRate',
  TodayTile.messages => 'messagesUnread',
  TodayTile.lucky => 'luckyNumbers',
};

String _tileSizeLabel(TileSize size) => switch (size) {
  TileSize.small => 'tileSmall',
  TileSize.wide => 'tileWide',
  TileSize.tall => 'tileTall',
  TileSize.large => 'tileLarge',
};

/// The colour of a block's square, as on its heading.
(Color, Color) _todayBlockTone(TodayBlock block) => switch (block) {
  TodayBlock.currentLesson => (
    const Color(0xFF2F7DF6),
    const Color(0xFF3B8BFF),
  ),
  TodayBlock.freeDays => (const Color(0xFF32ADE6), const Color(0xFF64D2FF)),
  TodayBlock.luckyNumber => (const Color(0xFFFFCC00), const Color(0xFFFFD60A)),
  TodayBlock.summary => (const Color(0xFF8E8E93), const Color(0xFF98989D)),
  TodayBlock.news => _GlassTones.news,
  TodayBlock.grades => _GlassTones.grades,
  TodayBlock.homework => _GlassTones.homework,
  TodayBlock.events => _GlassTones.events,
  TodayBlock.messages => _GlassTones.messages,
  TodayBlock.toExcuse => _GlassTones.excuse,
  TodayBlock.notices => _GlassTones.notices,
  TodayBlock.meetings => _GlassTones.meetings,
};

/// Today's lucky number, the first of them, if there is one.
LuckyNumber? _todayLuckyNumber(AppController controller, DateTime now) {
  for (final number in controller.snapshot.luckyNumbers) {
    if (number.isFor(now)) return number;
  }
  return null;
}

const double _tileRadius = 22;
const double _barRadius = 18;
const double _tileGap = 12;

/// The glass Today being arranged, as Control Center is: every tile and
/// block with a «−» to take it away, the tiles with a corner to change
/// their size, the large blocks folded into bars. A tile or a bar held for
/// a moment follows the finger to its new place.
class _TodayEditor extends StatefulWidget {
  const _TodayEditor(this.controller);
  final AppController controller;

  @override
  State<_TodayEditor> createState() => _TodayEditorState();
}

class _TodayEditorState extends State<_TodayEditor> {
  /// What positions are measured against, to move things smoothly.
  final _area = GlobalKey(debugLabel: 'today-edit-area');
  final _grid = GlobalKey(debugLabel: 'today-edit-grid');
  final _cells = GlobalKey(debugLabel: 'today-edit-cells');
  final _keys = <Object, GlobalKey>{};
  final _handles = <TodayTile, GlobalKey>{};

  /// While a block is carried: the order it would leave behind.
  List<TodayBlock>? _blocks;

  /// While a tile is carried: the places it would leave the tiles on.
  List<TilePlace<TodayTile>>? _places;
  Object? _carried;
  Size? _carriedSize;

  /// While a tile is stretched by its corner.
  _Stretch? _stretch;

  /// Places swapped a moment ago settle before the next swap.
  final _sinceSwap = Stopwatch();

  /// The rows shown while a tile is carried: one below it from the start,
  /// one more each time it comes to the middle of the last, up to
  /// [_maxRows]; they go again as it goes back up.
  int _reach = 0;

  /// A move of the carried tile held back by [_swapNow], made once it may
  /// be, or when the tile is let go.
  DragTargetDetails<Object>? _heldMove;
  Timer? _heldTimer;

  @override
  void dispose() {
    _heldTimer?.cancel();
    super.dispose();
  }

  AppController get controller => widget.controller;

  /// Whether the «−» and the corners show: not while anything moves.
  bool get _still => _carried == null && _stretch == null;

  GlobalKey _key(Object item) =>
      _keys[item] ??= GlobalKey(debugLabel: 'today-edit-$item');

  Rect? _rectOf(Object item) {
    final box = _key(item).currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Size? _sizeOf(Object item) {
    final box = _key(item).currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box.size : null;
  }

  void _done() => _TodayEditScope.read(context)?.value = false;

  /// The block the tiles stand in place of, or null when no tile shows.
  TodayBlock? get _anchor {
    if (controller.together) return null;
    if (!TodayTile.values.any(controller.showsTodayTile)) return null;
    final layout = controller.todayLayout;
    if (layout.shows(TodayBlock.summary)) return TodayBlock.summary;
    if (layout.shows(TodayBlock.luckyNumber)) return TodayBlock.luckyNumber;
    return null;
  }

  List<TodayBlock> _shownBlocks(TodayBlock? anchor) {
    final tiles = !controller.together;
    final shown = [
      for (final block in controller.todayLayout.visible)
        if (controller.isParent || !TodayBlock.parents.contains(block))
          if (!tiles ||
              block == anchor ||
              (block != TodayBlock.summary && block != TodayBlock.luckyNumber))
            block,
    ];
    final carried = _blocks;
    if (carried == null) return shown;
    return [
      for (final block in carried)
        if (shown.contains(block)) block,
    ];
  }

  /// What is shown for [tile] in [size], the lucky one with [number].
  _TileItem _itemOf(TodayTile tile, TileSize size, LuckyNumber? number) =>
      (tile: tile, number: tile == TodayTile.lucky ? number : null, size: size);

  /// Where the shown tiles stand, as they would be let go while one is
  /// carried or stretched. With [oneColumn] each has a row.
  List<TilePlace<TodayTile>> _placesNow(bool oneColumn) {
    if (_places case final carried?) return carried;
    final List<TilePlace<TodayTile>> grid;
    if (_stretch case final stretch?) {
      final at = stretch.grid.where((place) => place.tile == stretch.tile);
      grid = stretch.to == stretch.from || at.isEmpty
          ? stretch.grid
          : placeTile(
              stretch.grid,
              stretch.tile,
              at.first.spot,
              size: stretch.to,
            );
    } else {
      grid = controller.todayTiles.standing(controller.showsTodayTile);
    }
    return oneColumn ? _inOneColumn(grid) : grid;
  }

  // Carrying.

  void _carry(
    Object item, {
    List<TodayBlock>? blocks,
    List<TilePlace<TodayTile>>? places,
  }) {
    // A new carry waits on no swap of the last one.
    _sinceSwap
      ..stop()
      ..reset();
    setState(() {
      _carried = item;
      _carriedSize = _sizeOf(item);
      _blocks = blocks;
      _places = places;
      final own = places?.where((place) => place.tile == item).firstOrNull;
      _reach = own == null
          ? 0
          : math.min(
              own.spot.row + own.size.rows + 1,
              _rowLimit(places!, own.tile),
            );
    });
  }

  bool _swapNow() {
    if (_sinceSwap.isRunning && _sinceSwap.elapsedMilliseconds < 200) {
      return false;
    }
    _sinceSwap
      ..reset()
      ..start();
    return true;
  }

  /// The carried tile to the cell under the middle of its first cell,
  /// wherever the finger holds it; a row below the others is there to take
  /// it. With large text, where every tile has a row, it goes before or
  /// after the one there.
  void _moveTileTo(DragTargetDetails<Object> details, {bool now = false}) {
    final carried = details.data;
    final places = _places;
    final size = _carriedSize;
    final cells = _cells.currentContext?.findRenderObject();
    if (carried is! TodayTile || places == null || size == null) return;
    if (cells is! _RenderTileGrid || !cells.hasSize) return;
    final column = cells.oneColumn
        ? cells.size.width
        : (cells.size.width - _tileGap) / 2;
    final span =
        places.where((place) => place.tile == carried).firstOrNull?.size.rows ??
        1;
    // The middle of its first cell: of the tile, unless it is two rows tall.
    final first = span == 2 ? (size.height - _tileGap) / 2 : size.height;
    final point =
        cells.globalToLocal(details.offset) +
        Offset(math.min(size.width, column) / 2, first / 2);
    final cell = cells.cellAt(point);
    var spot = cell;
    final List<TilePlace<TodayTile>> next;
    if (!cells.oneColumn) {
      // More rows show as the tile nears the last; they go again only
      // once it is a row back up, so none comes and goes at an edge.
      final at = cells.rowAt(point.dy);
      final reach = math.min(
        math.max(
          math.min(_reach, at.floor() + span + 1),
          (at + 1.5).floor() + span - 1,
        ),
        _rowLimit(places, carried),
      );
      if (reach != _reach) setState(() => _reach = reach);
      spot = (column: cell.column, row: cell.row.clamp(0, reach - span));
    }
    if (cells.oneColumn) {
      final moving = places.firstWhere((place) => place.tile == carried);
      final over = places.indexWhere(
        (place) => spot.row < place.spot.row + place.size.rows,
      );
      final rest = [...places]..remove(moving);
      rest.insert(
        (over < 0 ? places.length - 1 : over).clamp(0, rest.length),
        moving,
      );
      next = _inOneColumn(rest);
    } else {
      next = placeTile(places, carried, spot);
    }
    if (listEquals(next, places)) {
      _heldMove = null;
      return;
    }
    if (!now && !_swapNow()) {
      _heldMove = details;
      _heldTimer ??= Timer(const Duration(milliseconds: 200), () {
        _heldTimer = null;
        final held = _heldMove;
        _heldMove = null;
        if (mounted && held != null && _places != null) _moveTileTo(held);
      });
      return;
    }
    _heldMove = null;
    HapticFeedback.selectionClick();
    setState(() => _places = next);
  }

  /// The carried block before or after [over]. It goes past a tall one
  /// once it is well into it, and back the same way.
  void _moveBlock(TodayBlock over, DragTargetDetails<Object> details) {
    final carried = details.data;
    final order = _blocks;
    final size = _carriedSize;
    final rect = _rectOf(over);
    if (carried is! TodayBlock || order == null || carried == over) return;
    if (size == null || rect == null) return;
    final centre = details.offset.dy + size.height / 2;
    final reach = math.min(rect.height / 2, size.height);
    final wasBefore = order.indexOf(carried) < order.indexOf(over);
    final before = wasBefore
        ? centre <= rect.top + reach
        : centre < rect.bottom - reach;
    final next = [...order]..remove(carried);
    next.insert(next.indexOf(over) + (before ? 0 : 1), carried);
    if (listEquals(next, order) || !_swapNow()) return;
    HapticFeedback.selectionClick();
    setState(() => _blocks = next);
  }

  void _drop() {
    if (_heldMove case final held? when _places != null) {
      _moveTileTo(held, now: true);
    }
    _heldTimer?.cancel();
    _heldTimer = null;
    _heldMove = null;
    final carried = _carried;
    final places = _places;
    final blocks = _blocks;
    if (carried is TodayTile && places != null) {
      unawaited(
        _glassLargeText(context)
            ? controller.reorderTodayTiles([
                for (final place in places) place.tile,
              ])
            : controller.arrangeTodayTiles(places),
      );
    }
    if (carried is TodayBlock && blocks != null) {
      final at = blocks.indexOf(carried);
      unawaited(
        controller.moveTodayBlock(
          carried,
          before: at + 1 < blocks.length ? blocks[at + 1] : null,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _carried = null;
      _carriedSize = null;
      _blocks = null;
      _places = null;
      _reach = 0;
    });
  }

  // Stretching.

  void _stretchStart(TodayTile tile, TileSize size) {
    final grid = _grid.currentContext?.findRenderObject();
    final cell = _key(tile).currentContext?.findRenderObject();
    if (grid is! RenderBox || cell is! RenderBox) return;
    final topLeft = cell.localToGlobal(Offset.zero, ancestor: grid);
    HapticFeedback.selectionClick();
    setState(
      () => _stretch = _Stretch(
        tile: tile,
        from: size,
        start: topLeft & cell.size,
        width: grid.size.width,
        grid: controller.todayTiles.standing(controller.showsTodayTile),
      ),
    );
  }

  void _stretchMove(DragUpdateDetails details) {
    final stretch = _stretch;
    if (stretch == null || stretch.released) return;
    stretch.delta += details.delta;
    final to = stretch.sizeFor(stretch.delta);
    if (to != stretch.to) HapticFeedback.lightImpact();
    setState(() => stretch.to = to);
  }

  void _stretchEnd() {
    final stretch = _stretch;
    if (stretch == null || stretch.released) return;
    if (stretch.delta.distance < 4) {
      // Only touched: the sizes to choose from.
      setState(() => _stretch = null);
      _showTileSizeSheet(context, controller, stretch.tile);
      return;
    }
    if (stretch.to != stretch.from) {
      unawaited(controller.resizeTodayTile(stretch.tile, stretch.to));
    }
    // The card lands on its place before the tile takes it.
    setState(() => stretch.released = true);
  }

  void _landed() {
    if (!mounted || _stretch?.released != true) return;
    setState(() => _stretch = null);
  }

  /// Where the stretched tile's place is in the grid, once it is laid out.
  void _measureSlot(Duration _) {
    final stretch = _stretch;
    if (!mounted || stretch == null) return;
    final grid = _grid.currentContext?.findRenderObject();
    final cell = _key(stretch.tile).currentContext?.findRenderObject();
    if (grid is! RenderBox || cell is! RenderBox) return;
    if (!cell.attached || !cell.hasSize) return;
    final slot = cell.localToGlobal(Offset.zero, ancestor: grid) & cell.size;
    final was = stretch.slot;
    if ((slot.topLeft - was.topLeft).distance < 0.5 &&
        (slot.bottomRight - was.bottomRight).distance < 0.5) {
      return;
    }
    setState(() => stretch.slot = slot);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final anchor = _anchor;
    final blocks = _shownBlocks(anchor);
    final insets = MediaQuery.paddingOf(context);
    final entries = [
      for (final block in blocks)
        if (block == anchor)
          _gridEntry(context, anchor!, blocks, now)
        else
          _blockEntry(context, block, blocks),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: GlassBlinkScope(
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              // A tap on nothing in particular is done, as on the Home
              // Screen.
              behavior: HitTestBehavior.opaque,
              onTap: _done,
              child: _PageList(
                padding: const EdgeInsets.fromLTRB(
                  _Space.page,
                  _Space.page,
                  _Space.page,
                  _Space.page + 74,
                ),
                children: [
                  Text(
                    context.tr('todayEditHint'),
                    key: const ValueKey('today-edit-hint'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    key: _area,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _spaced(entries, 14),
                  ),
                ],
              ),
            ),
            Positioned(
              left: _Space.page,
              right: _Space.page,
              bottom: insets.bottom + 12,
              child: Center(
                child: GlassCapsuleButton(
                  key: const ValueKey('today-add'),
                  label: context.tr('todayAdd'),
                  onPressed: () => _showTodayGallery(context, controller),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _removeButton(String id, String name, VoidCallback onPressed) =>
      Positioned(
        left: -8 - GlassCircleButton.hitPad,
        top: -8 - GlassCircleButton.hitPad,
        child: GlassCircleButton(
          key: ValueKey('today-remove-$id'),
          icon: Icons.remove_rounded,
          label: context.trArgs('todayRemoveItem', {'name': name}),
          // Most of it lies on the card, and the rest on a page of nearly
          // the same colour, so it need not read the page: dozens of them
          // sit on the screen at once.
          over: _glassCardColor(context),
          onPressed: () {
            HapticFeedback.lightImpact();
            onPressed();
          },
        ),
      );

  /// A large block folded into a bar.
  Widget _blockEntry(
    BuildContext context,
    TodayBlock block,
    List<TodayBlock> order,
  ) {
    final name = context.tr(_todayBlockLabel(block));
    final bar = _FoldedBlock(
      block,
      key: ValueKey('today-edit-block-${block.name}'),
    );
    final adorned = Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        bar,
        const GlassBlinkRim(radius: _barRadius),
        if (_still)
          _removeButton(
            'block-${block.name}',
            name,
            () => controller.removeTodayBlock(block),
          ),
      ],
    );
    return _Flip(
      key: _key(block),
      area: _area,
      child: DragTarget<Object>(
        onWillAcceptWithDetails: (details) => details.data is TodayBlock,
        onMove: (details) => _moveBlock(block, details),
        builder: (context, _, _) => LongPressDraggable<TodayBlock>(
          data: block,
          axis: Axis.vertical,
          delay: const Duration(milliseconds: 200),
          feedback: _Lifted(
            size: () => _carriedSize,
            radius: _barRadius,
            tilt: false,
            child: _FoldedBlock(block),
          ),
          childWhenDragging: _Left(radius: _barRadius, child: bar),
          onDragStarted: () => _carry(block, blocks: [...order]),
          onDragEnd: (_) => _drop(),
          // Holding a bar is not done.
          child: GestureDetector(onTap: () {}, child: adorned),
        ),
      ),
    );
  }

  /// The tiles, in their grid, at the place of [anchor]. The cells left
  /// free say so, and while a tile is carried a row more is free below.
  Widget _gridEntry(
    BuildContext context,
    TodayBlock anchor,
    List<TodayBlock> order,
    DateTime now,
  ) {
    final facts = _TileFacts(controller, now);
    final number = _todayLuckyNumber(controller, now);
    final oneColumn = _glassLargeText(context);
    final places = _placesNow(oneColumn);
    final taken = {
      for (final place in places)
        for (var row = 0; row < place.size.rows; row++)
          for (var column = 0; column < place.size.columns; column++)
            (place.spot.column + column, place.spot.row + row),
    };
    final rows = math.max(
      _rowsOf(places),
      _carried is TodayTile && !oneColumn ? _reach : 0,
    );
    final grid = _TileGrid(
      key: _cells,
      oneColumn: oneColumn,
      children: [
        if (!oneColumn)
          for (var row = 0; row < rows; row++)
            for (var column = 0; column < 2; column++)
              if (!taken.contains((column, row)))
                _GridCell(
                  key: ValueKey('free-$column-$row'),
                  spot: (column: column, row: row),
                  size: TileSize.small,
                  child: _Appear(
                    child: _FreeWell(
                      key: ValueKey('today-free-$column-$row'),
                      label: _still ? context.tr('todayFree') : null,
                      onTap: () => _showTodayGallery(context, controller),
                    ),
                  ),
                ),
        for (final place in places)
          _GridCell(
            key: ValueKey(place.tile),
            spot: place.spot,
            size: place.size,
            child: _tileCell(
              context,
              facts,
              _itemOf(place.tile, place.size, number),
              oneColumn: oneColumn,
            ),
          ),
      ],
    );
    final stretch = _stretch;
    final stretched = stretch == null
        ? null
        : places.where((place) => place.tile == stretch.tile).firstOrNull;
    if (stretch != null) {
      WidgetsBinding.instance.addPostFrameCallback(_measureSlot);
    }
    return _Flip(
      key: _key(anchor),
      area: _area,
      child: DragTarget<Object>(
        onWillAcceptWithDetails: (details) =>
            details.data is TodayBlock || details.data is TodayTile,
        onMove: (details) => details.data is TodayTile
            ? _moveTileTo(details)
            : _moveBlock(anchor, details),
        builder: (context, _, _) => Stack(
          key: _grid,
          clipBehavior: Clip.none,
          children: [
            grid,
            if (stretch != null && stretched != null) ...[
              _stretching(
                context,
                facts,
                stretch,
                _itemOf(stretched.tile, stretched.size, number),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: stretch.start.top - 52,
                child: Center(child: _SizeChip(stretch.tile, stretch.to)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tileCell(
    BuildContext context,
    _TileFacts facts,
    _TileItem item, {
    required bool oneColumn,
  }) {
    final tile = item.tile;
    final name = context.tr(_todayTileLabel(tile));
    final stretch = _stretch;
    final Widget body;
    if (stretch?.tile == tile) {
      // Where the stretched tile will stand when it is let go. The card
      // over it shows the size.
      body = SizedBox(height: stretch!.heightOf(stretch.to));
    } else {
      final card = _todayTile(
        context,
        facts,
        item,
        key: ValueKey('today-edit-tile-${tile.name}'),
        onTap: () => _showTileSizeSheet(context, controller, tile),
      );
      final adorned = Stack(
        clipBehavior: Clip.none,
        fit: StackFit.passthrough,
        children: [
          card,
          const GlassBlinkRim(radius: _tileRadius),
          if (_still) ...[
            _removeButton(
              'tile-${tile.name}',
              name,
              () => controller.removeTodayTile(tile),
            ),
            // With large text every tile is as wide as the grid, so only
            // the list of sizes changes one.
            if (tile.sizes.length > 1 && !oneColumn)
              Positioned(
                right: -GlassCornerHandle.overhang,
                bottom: -GlassCornerHandle.overhang,
                child: _handle(tile, item.size, name),
              ),
          ],
        ],
      );
      body = LongPressDraggable<TodayTile>(
        data: tile,
        delay: const Duration(milliseconds: 200),
        feedback: _Lifted(
          size: () => _carriedSize,
          radius: _tileRadius,
          child: _todayTile(
            context,
            facts,
            item,
            key: const ValueKey('today-lifted'),
            onTap: () {},
          ),
        ),
        childWhenDragging: _Left(radius: _tileRadius, child: card),
        onDragStarted: () => _carry(tile, places: _placesNow(oneColumn)),
        onDragEnd: (_) => _drop(),
        child: adorned,
      );
    }
    return _Flip(key: _key(tile), area: _area, child: body);
  }

  /// The corner a tile is stretched by. It keeps its place in the tree
  /// while it moves to the stretched copy and back, or the finger on it
  /// would be dropped.
  Widget _handle(
    TodayTile tile,
    TileSize size,
    String name, {
    bool active = false,
  }) => KeyedSubtree(
    key: _handles[tile] ??= GlobalKey(debugLabel: 'today-handle-$tile'),
    child: Semantics(
      button: true,
      label: context.trArgs('todayResizeItem', {'name': name}),
      excludeSemantics: true,
      onTap: () => _showTileSizeSheet(context, controller, tile),
      child: RawGestureDetector(
        key: ValueKey('today-resize-${tile.name}'),
        behavior: HitTestBehavior.opaque,
        gestures: {
          _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
            _EagerPan.new,
            (recognizer) => recognizer
              ..onStart = ((_) => _stretchStart(tile, size))
              ..onUpdate = _stretchMove
              ..onEnd = ((_) => _stretchEnd())
              ..onCancel = _stretchEnd,
          ),
        },
        child: GlassCornerHandle(
          active: active,
          over: _glassCardColor(context),
        ),
      ),
    ),
  );

  /// The tile under the finger, as it is being stretched: it stands in one
  /// of its sizes and springs to the next once the corner is pulled past
  /// the middle, showing what the tile shows at that size.
  Widget _stretching(
    BuildContext context,
    _TileFacts facts,
    _Stretch stretch,
    _TileItem item,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final calm = MediaQuery.disableAnimationsOf(context);
    final shown = stretch.sizeOf(stretch.to);
    return _SpringRect(
      rect: stretch.card,
      onRest: stretch.released ? _landed : null,
      child: IgnorePointer(
        child: Stack(
          key: const ValueKey('today-stretching'),
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: _glassCardColor(context),
                borderRadius: BorderRadius.circular(_tileRadius),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.55 : 0.14),
                    blurRadius: 30,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(_tileRadius),
              child: AnimatedSwitcher(
                duration: calm
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: OverflowBox(
                  key: ValueKey(stretch.to),
                  alignment: AlignmentDirectional.topStart,
                  minWidth: shown.width,
                  maxWidth: shown.width,
                  minHeight: shown.height,
                  maxHeight: shown.height,
                  child: _todayTile(
                    context,
                    facts,
                    (tile: item.tile, number: item.number, size: stretch.to),
                    key: const ValueKey('today-stretched'),
                    onTap: () {},
                  ),
                ),
              ),
            ),
            const GlassBlinkRim(radius: _tileRadius),
            Positioned(
              right: -GlassCornerHandle.overhang,
              bottom: -GlassCornerHandle.overhang,
              child: _handle(
                item.tile,
                stretch.from,
                context.tr(_todayTileLabel(item.tile)),
                active: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tile being stretched by its corner.
class _Stretch {
  _Stretch({
    required this.tile,
    required this.from,
    required this.start,
    required this.width,
    required this.grid,
  }) : to = from,
       slot = start;

  final TodayTile tile;
  final TileSize from;

  /// Where the tile was, in the grid.
  final Rect start;

  /// The places of the tiles when it was taken.
  final List<TilePlace<TodayTile>> grid;

  /// Where the tile of size [to] stands in the grid.
  Rect slot;

  /// Let go: the card lands on [slot].
  bool released = false;

  /// The grid's width.
  final double width;

  /// How far the corner has been pulled.
  Offset delta = Offset.zero;

  /// The size the tile takes when it is let go.
  TileSize to;

  /// The height of one row.
  double get row =>
      from.rows == 2 ? (start.height - _tileGap) / 2 : start.height;

  double get column => (width - _tileGap) / 2;

  double heightOf(TileSize size) => size.rows == 2 ? row * 2 + _tileGap : row;

  Size sizeOf(TileSize size) =>
      Size(size.columns == 2 ? width : column, heightOf(size));

  /// Where the card stands: on the place of its size, pulled a little
  /// towards the finger, as if on elastic.
  Rect get card {
    if (released) return slot;
    double pull(double by) => (by * 0.2).clamp(-14.0, 14.0);
    return Rect.fromLTRB(
      slot.left,
      slot.top,
      slot.right + pull(start.right + delta.dx - slot.right),
      slot.bottom + pull(start.bottom + delta.dy - slot.bottom),
    );
  }

  /// The allowed size nearest to the tile pulled by [delta]: out to the
  /// right it is wide, down it is tall, both is large.
  TileSize sizeFor(Offset delta) {
    final full = start.width + delta.dx > (column + width) / 2;
    final tall = start.height + delta.dy > row * 1.5 + _tileGap / 2;
    final size = switch ((full, tall)) {
      (false, false) => TileSize.small,
      (true, false) => TileSize.wide,
      (false, true) => TileSize.tall,
      (true, true) => TileSize.large,
    };
    final sizes = tile.sizes;
    if (sizes.contains(size)) return size;
    final flat = full ? TileSize.wide : TileSize.small;
    return sizes.contains(flat) ? flat : sizes.first;
  }
}

/// A pan that takes the finger at once: a corner pulled down must not
/// scroll the page instead.
class _EagerPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolvePointer(event.pointer, GestureDisposition.accepted);
  }
}

/// Puts its child at [rect] in a [Stack], and moves it there on a spring
/// when [rect] changes, keeping its speed when it changes on the way.
class _SpringRect extends StatefulWidget {
  const _SpringRect({required this.rect, required this.child, this.onRest});

  final Rect rect;
  final Widget child;

  /// Called once it stands at [rect] and does not move.
  final VoidCallback? onRest;

  @override
  State<_SpringRect> createState() => _SpringRectState();
}

class _SpringRectState extends State<_SpringRect>
    with TickerProviderStateMixin {
  static const _arrived = Tolerance(distance: 0.1, velocity: 1);

  static List<double> _sides(Rect rect) => [
    rect.left,
    rect.top,
    rect.width,
    rect.height,
  ];

  late List<double> _targets;
  late final List<AnimationController> _values;
  late final Listenable _moved;

  bool get _moving => _values.any((value) => value.isAnimating);

  @override
  void initState() {
    super.initState();
    _targets = _sides(widget.rect);
    _values = [
      for (final side in _targets)
        AnimationController.unbounded(vsync: this, value: side),
    ];
    _moved = Listenable.merge(_values);
  }

  @override
  void didUpdateWidget(_SpringRect oldWidget) {
    super.didUpdateWidget(oldWidget);
    final calm = MediaQuery.disableAnimationsOf(context);
    final targets = _sides(widget.rect);
    for (var i = 0; i < targets.length; i++) {
      final value = _values[i];
      final target = targets[i];
      if (target == _targets[i]) continue;
      if (calm) {
        value.value = target;
        continue;
      }
      value
          .animateWith(
            SpringSimulation(
              GlassSprings.settle,
              value.value,
              target,
              value.velocity,
              tolerance: _arrived,
            ),
          )
          // A run that was not cut off by a new target ends exactly where
          // it was going.
          .then((_) {
            if (!mounted || _targets[i] != target) return;
            value.value = target;
            _rest();
          });
    }
    _targets = targets;
    if (widget.onRest != null && !_moving) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _rest();
      });
    }
  }

  void _rest() {
    if (!_moving) widget.onRest?.call();
  }

  @override
  void dispose() {
    for (final value in _values) {
      value.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _moved,
    child: widget.child,
    builder: (context, child) => Positioned(
      left: _values[0].value,
      top: _values[1].value,
      width: math.max(0, _values[2].value),
      height: math.max(0, _values[3].value),
      child: child!,
    ),
  );
}

/// Moves its child smoothly from where it stood to where a change of order
/// puts it. Places are measured against [area], so scrolling moves nothing.
/// The rows [places] take.
int _rowsOf(Iterable<TilePlace<TodayTile>> places) => places.fold(
  0,
  (most, place) => math.max(most, place.spot.row + place.size.rows),
);

/// As many rows as a carried tile may show: [_maxRows], or more where the
/// other tiles already take more.
int _rowLimit(List<TilePlace<TodayTile>> places, TodayTile carried) =>
    math.max(_maxRows, _rowsOf(places.where((place) => place.tile != carried)));

const _maxRows = 5;

/// [child] fading and growing in when it first shows.
class _Appear extends StatefulWidget {
  const _Appear({required this.child});

  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.2, 1, curve: Curves.easeOutCubic),
  );
  late final _scale = Tween(begin: 0.9, end: 1.0).animate(_curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_controller.isDismissed) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: ScaleTransition(scale: _scale, child: widget.child),
  );
}

class _Flip extends StatefulWidget {
  const _Flip({required this.area, required this.child, super.key});

  final GlobalKey area;
  final Widget child;

  @override
  State<_Flip> createState() => _FlipState();
}

class _FlipState extends State<_Flip> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  Offset? _last;
  Offset _from = Offset.zero;

  Offset get _shift => _from * (1 - _curve.value);

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _measure(Duration _) {
    if (!mounted) return;
    final box = context.findRenderObject();
    final area = widget.area.currentContext?.findRenderObject();
    if (box is! RenderBox || area is! RenderBox) return;
    if (!box.attached || !box.hasSize) return;
    final now = box.localToGlobal(Offset.zero, ancestor: area);
    final last = _last;
    _last = now;
    if (last == null || (last - now).distance < 0.5) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _from = _shift + last - now;
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) =>
          Transform.translate(offset: _shift, child: child),
      child: widget.child,
    );
  }
}

/// What is carried, lifted under the finger.
class _Lifted extends StatelessWidget {
  const _Lifted({
    required this.size,
    required this.radius,
    required this.child,
    this.tilt = true,
  });

  /// The size of what was picked up, known once it is.
  final Size? Function() size;
  final double radius;
  final bool tilt;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      type: MaterialType.transparency,
      child: Transform.rotate(
        angle: tilt ? 3 * math.pi / 180 : 0,
        child: Transform.scale(
          scale: 1.06,
          child: SizedBox.fromSize(
            size: size(),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.6 : 0.22),
                    blurRadius: 44,
                    offset: const Offset(0, 22),
                  ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.passthrough,
                children: [
                  child,
                  GlassBlinkRim(radius: radius),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The faint place a carried thing was taken from, its size kept.
class _Left extends StatelessWidget {
  const _Left({required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Opacity(opacity: 0, child: IgnorePointer(child: child)),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _wellColor(context),
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
    ],
  );
}

Color _wellColor(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05);

/// An empty place in the grid: free half a row, or where a tile will stand.
class _FreeWell extends StatelessWidget {
  const _FreeWell({this.label, this.onTap, super.key});

  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final label = this.label;
    final well = Container(
      decoration: BoxDecoration(
        color: _wellColor(context),
        borderRadius: BorderRadius.circular(_tileRadius),
      ),
      child: label == null
          ? null
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: AppIcon(Icons.add_rounded, size: 18, color: color),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
    if (onTap == null || label == null) return well;
    return Semantics(
      button: true,
      child: GestureDetector(onTap: onTap, child: well),
    );
  }
}

/// A large block folded into a bar while Today is arranged.
class _FoldedBlock extends StatelessWidget {
  const _FoldedBlock(this.block, {super.key});
  final TodayBlock block;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _glassCardColor(context),
        borderRadius: BorderRadius.circular(_barRadius),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _GlassTones.of(context, _todayBlockTone(block)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: AppIcon(
              _todayBlockIcon(block),
              size: 16,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              context.tr(_todayBlockLabel(block)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The sizes of a tile as small figures, [selected] in the accent colour.
class _SizeIcons extends StatelessWidget {
  const _SizeIcons(this.sizes, {required this.selected});
  final List<TileSize> sizes;
  final TileSize selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.28);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (index, size) in sizes.indexed) ...[
          if (index > 0) const SizedBox(width: 5),
          _SizeFigure(
            size,
            color: size == selected ? theme.colorScheme.primary : muted,
          ),
        ],
      ],
    );
  }
}

class _SizeFigure extends StatelessWidget {
  const _SizeFigure(this.size, {required this.color, this.unit = 12});
  final TileSize size;
  final Color color;
  final double unit;

  @override
  Widget build(BuildContext context) => Container(
    width: unit * size.columns,
    height: unit * size.rows,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(unit / 3),
    ),
  );
}

/// Over a tile being stretched: the size it will take, of those it has.
class _SizeChip extends StatelessWidget {
  const _SizeChip(this.tile, this.size);
  final TodayTile tile;
  final TileSize size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sizes = tile.sizes;
    return GlassPanel(
      key: const ValueKey('today-size-chip'),
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SizeIcons(sizes, selected: size),
            const SizedBox(width: 10),
            Text(
              context.tr(_tileSizeLabel(size)),
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              context.trArgs('tileSizeOf', {
                'n': '${sizes.indexOf(size) + 1}',
                'count': '${sizes.length}',
              }),
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sizes a tile comes in, each with what it shows, and a way to take
/// the tile off Today.
Future<void> _showTileSizeSheet(
  BuildContext context,
  AppController controller,
  TodayTile tile,
) => showAppSheet<void>(
  context: context,
  compact: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => ListenableBuilder(
    listenable: controller,
    builder: (sheetContext, _) {
      final theme = Theme.of(sheetContext);
      final current = controller.todayTiles.sizeOf(tile);
      void close() => Navigator.of(sheetContext).pop();
      return SafeArea(
        child: Padding(
          key: const ValueKey('today-size-sheet'),
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  sheetContext.tr(_todayTileLabel(tile)),
                  style: _sheetTitleStyle(sheetContext),
                ),
              ),
              for (final size in tile.sizes)
                ListTile(
                  key: ValueKey('tile-size-${size.name}'),
                  leading: SizedBox(
                    width: 36,
                    child: Center(
                      child: _SizeFigure(
                        size,
                        unit: 15,
                        color: size == current
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.28,
                              ),
                      ),
                    ),
                  ),
                  title: Text(sheetContext.tr(_tileSizeLabel(size))),
                  subtitle: Text(
                    sheetContext.tr('tileAbout_${tile.name}_${size.name}'),
                  ),
                  trailing: size == current
                      ? AppIcon(
                          Icons.check_rounded,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                  selected: size == current,
                  onTap: () {
                    unawaited(controller.resizeTodayTile(tile, size));
                    close();
                  },
                ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                key: const ValueKey('tile-remove'),
                leading: AppIcon(
                  Icons.remove_rounded,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  sheetContext.tr('todayRemoveFromScreen'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                onTap: () {
                  unawaited(controller.removeTodayTile(tile));
                  close();
                },
              ),
            ],
          ),
        ),
      );
    },
  ),
);

/// What can be put on Today: the tiles and the blocks it does not show.
Future<void> _showTodayGallery(
  BuildContext context,
  AppController controller,
) => showAppSheet<void>(
  context: context,
  compact: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => _TodayGallery(controller),
);

class _TodayGallery extends StatefulWidget {
  const _TodayGallery(this.controller);
  final AppController controller;

  @override
  State<_TodayGallery> createState() => _TodayGalleryState();
}

class _TodayGalleryState extends State<_TodayGallery> {
  String _query = '';

  AppController get controller => widget.controller;

  bool _matches(String name) =>
      _query.isEmpty || name.toLowerCase().contains(_query.toLowerCase());

  void _add(Future<void> Function() add) {
    unawaited(add());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final now = DateTime.now();
      final tiles = !controller.together;
      final shown = [
        if (tiles)
          for (final tile in TodayTile.values)
            if (controller.showsTodayTile(tile)) tile,
      ];
      final hiddenTiles = [
        if (tiles)
          for (final tile in TodayTile.values)
            if (!shown.contains(tile) &&
                _matches(context.tr(_todayTileLabel(tile))))
              tile,
      ];
      final hiddenBlocks = [
        for (final entry in controller.todayLayout.blocks)
          if (!entry.visible &&
              (controller.isParent ||
                  !TodayBlock.parents.contains(entry.block)) &&
              (!tiles ||
                  (entry.block != TodayBlock.summary &&
                      entry.block != TodayBlock.luckyNumber)) &&
              _matches(context.tr(_todayBlockLabel(entry.block))))
            entry.block,
      ];
      final facts = _TileFacts(controller, now);
      final number = _todayLuckyNumber(controller, now);
      final muted = theme.colorScheme.onSurfaceVariant;
      final heading = theme.textTheme.labelMedium?.copyWith(
        color: muted,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
      );
      return SafeArea(
        child: Padding(
          key: const ValueKey('today-gallery'),
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('today-gallery-search'),
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  hintText: context.tr('todayGallerySearch'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  primary: false,
                  children: [
                    if (tiles) ...[
                      Text(context.tr('todayTiles'), style: heading),
                      const SizedBox(height: 8),
                      if (hiddenTiles.isNotEmpty)
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final tile in hiddenTiles)
                              _GalleryTile(
                                tile,
                                child: _todayTile(
                                  context,
                                  facts,
                                  (
                                    tile: tile,
                                    number: tile == TodayTile.lucky
                                        ? number
                                        : null,
                                    size: TileSize.small,
                                  ),
                                  key: ValueKey(
                                    'today-gallery-tile-${tile.name}',
                                  ),
                                  onTap: () =>
                                      _add(() => controller.addTodayTile(tile)),
                                ),
                              ),
                          ],
                        ),
                      if (shown.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            context.trArgs('todayOnScreen', {
                              'names': [
                                for (final tile in shown)
                                  context.tr(_todayTileLabel(tile)),
                              ].join(', '),
                            }),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                    ],
                    if (hiddenBlocks.isNotEmpty) ...[
                      Text(context.tr('todayBlocks'), style: heading),
                      const SizedBox(height: 8),
                      Material(
                        color: _glassCardColor(context),
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final (index, block)
                                in hiddenBlocks.indexed) ...[
                              if (index > 0)
                                const Divider(height: 1, indent: 54),
                              _GalleryBlock(
                                block,
                                onTap: () =>
                                    _add(() => controller.addTodayBlock(block)),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (hiddenTiles.isEmpty && hiddenBlocks.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.tr('todayGalleryEmpty'),
                          key: const ValueKey('today-gallery-empty'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                      )
                    else
                      Text(
                        context.tr('todayGalleryNote'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A tile in the gallery as it would look, with the sizes it comes in.
class _GalleryTile extends StatelessWidget {
  const _GalleryTile(this.tile, {required this.child});
  final TodayTile tile;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: _glassLargeText(context)
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            const SizedBox(height: 6),
            Text(
              [for (final size in tile.sizes) context.tr(_tileSizeLabel(size))]
                  .join(' · '),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A block in the gallery, with a green «+» to put it back.
class _GalleryBlock extends StatelessWidget {
  const _GalleryBlock(this.block, {required this.onTap});
  final TodayBlock block;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('today-gallery-block-${block.name}'),
    onTap: onTap,
    leading: Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _GlassTones.of(context, _todayBlockTone(block)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: AppIcon(_todayBlockIcon(block), size: 16, color: Colors.white),
    ),
    title: Text(context.tr(_todayBlockLabel(block))),
    trailing: Container(
      width: 24,
      height: 24,
      decoration: const BoxDecoration(
        color: Color(0xFF34C759),
        shape: BoxShape.circle,
      ),
      child: const AppIcon(Icons.add_rounded, size: 18, color: Colors.white),
    ),
  );
}
