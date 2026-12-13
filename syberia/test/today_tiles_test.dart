import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';

void main() {
  group('the tiles of a glass Today', () {
    test('keep their places, size and whether they show', () {
      final tiles = TodayTiles.defaults
          .withVisible(TodayTile.messages, false)
          .arranged([
            (
              tile: TodayTile.lucky,
              size: TileSize.small,
              spot: (column: 0, row: 0),
            ),
            (
              tile: TodayTile.grades,
              size: TileSize.small,
              spot: (column: 1, row: 1),
            ),
            (
              tile: TodayTile.attendance,
              size: TileSize.small,
              spot: (column: 1, row: 2),
            ),
          ]);
      expect(tiles.encode(), [
        'lucky:small:0:0',
        // Hidden, it keeps the place it had.
        '-messages:small:0:1',
        'grades:small:1:1',
        'attendance:small:1:2',
        // Not on Today until days off are coming: no place yet.
        'daysOff:small',
      ]);
      expect(TodayTiles.decode(tiles.encode()), tiles);
    });

    test('read what they can and fill in the rest', () {
      final tiles = TodayTiles.decode([
        'attendance:large',
        'nothing:wide',
        'lucky:large',
        '-grades',
        'attendance:small',
      ]);
      expect(tiles.encode(), [
        'attendance:large:0:0',
        // A lucky number has no large size.
        'lucky:small:0:2',
        '-grades:small',
        'messages:small:1:2',
        // Added in a later version: last, small and shown.
        'daysOff:small:0:3',
      ]);
    });

    test('saved before they had places, they stand where they stood', () {
      final tiles = TodayTiles.decode([
        'grades:wide',
        'attendance:small:right',
        'messages:small',
        'lucky:small',
      ]);
      expect(tiles.spots, {
        TodayTile.grades: (column: 0, row: 0),
        TodayTile.attendance: (column: 1, row: 1),
        TodayTile.messages: (column: 0, row: 2),
        TodayTile.lucky: (column: 1, row: 2),
        TodayTile.daysOff: (column: 0, row: 3),
      });
    });

    test('a size a tile does not come in is not taken', () {
      expect(
        TodayTiles.defaults
            .resized(TodayTile.lucky, TileSize.large)
            .sizeOf(TodayTile.lucky),
        TileSize.small,
      );
      expect(TodayTile.lucky.sizes, [TileSize.small, TileSize.wide]);
      expect(TodayTile.grades.sizes, TileSize.values);
      expect(TileSize.values.map((size) => (size.columns, size.rows)), [
        (1, 1),
        (2, 1),
        (1, 2),
        (2, 2),
      ]);
    });
  });

  group('the grid', () {
    test('tiles stand on their places; rows left empty between them stay, '
        'those above go', () {
      expect(
        arrangeTiles([
          ('a', TileSize.small, (column: 1, row: 2)),
          ('b', TileSize.small, (column: 1, row: 6)),
          ('c', TileSize.tall, (column: 0, row: 3)),
        ]),
        [
          (tile: 'a', size: TileSize.small, spot: (column: 1, row: 0)),
          (tile: 'c', size: TileSize.tall, spot: (column: 0, row: 1)),
          (tile: 'b', size: TileSize.small, spot: (column: 1, row: 4)),
        ],
      );
    });

    test('two or three tiles stand in one column, the other left free', () {
      final left = arrangeTiles([
        ('a', TileSize.small, (column: 0, row: 0)),
        ('b', TileSize.small, (column: 0, row: 1)),
        ('c', TileSize.small, (column: 0, row: 2)),
      ]);
      expect(left.map((place) => place.spot.column), [0, 0, 0]);
      final right = arrangeTiles([
        ('a', TileSize.small, (column: 1, row: 0)),
        ('b', TileSize.small, (column: 1, row: 1)),
      ]);
      expect(right.map((place) => place.spot), [
        (column: 1, row: 0),
        (column: 1, row: 1),
      ]);
    });

    test('a taken place sends a tile on to the first free one, a wide one '
        'starts on the left, one without a place comes last', () {
      expect(
        arrangeTiles([
          ('a', TileSize.small, (column: 0, row: 0)),
          ('b', TileSize.small, (column: 0, row: 0)),
          ('c', TileSize.wide, (column: 1, row: 1)),
          ('d', TileSize.small, null),
        ]),
        [
          (tile: 'a', size: TileSize.small, spot: (column: 0, row: 0)),
          (tile: 'b', size: TileSize.small, spot: (column: 1, row: 0)),
          (tile: 'c', size: TileSize.wide, spot: (column: 0, row: 1)),
          (tile: 'd', size: TileSize.small, spot: (column: 0, row: 2)),
        ],
      );
    });

    final grid = arrangeTiles([
      ('a', TileSize.small, (column: 0, row: 0)),
      ('b', TileSize.small, (column: 1, row: 0)),
      ('c', TileSize.wide, (column: 0, row: 1)),
    ]);

    test('a tile put on one of its size trades places with it', () {
      expect(placeTile(grid, 'a', (column: 1, row: 0)), [
        (tile: 'b', size: TileSize.small, spot: (column: 0, row: 0)),
        (tile: 'a', size: TileSize.small, spot: (column: 1, row: 0)),
        (tile: 'c', size: TileSize.wide, spot: (column: 0, row: 1)),
      ]);
    });

    test('one of another size makes way to the first free place', () {
      expect(placeTile(grid, 'a', (column: 0, row: 1)), [
        (tile: 'b', size: TileSize.small, spot: (column: 1, row: 0)),
        (tile: 'a', size: TileSize.small, spot: (column: 0, row: 1)),
        (tile: 'c', size: TileSize.wide, spot: (column: 0, row: 2)),
      ]);
    });

    test('a row below the last takes a tile', () {
      expect(placeTile(grid, 'b', (column: 1, row: 2)).last, (
        tile: 'b',
        size: TileSize.small,
        spot: (column: 1, row: 2),
      ));
    });

    test('a tile grown tall pushes on what it grows over', () {
      expect(placeTile(grid, 'a', (column: 0, row: 0), size: TileSize.tall), [
        (tile: 'a', size: TileSize.tall, spot: (column: 0, row: 0)),
        (tile: 'b', size: TileSize.small, spot: (column: 1, row: 0)),
        (tile: 'c', size: TileSize.wide, spot: (column: 0, row: 2)),
      ]);
    });
  });

  group('editing', () {
    late AppController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      controller = AppController(AppRepository(), updatesEnabled: false);
      await controller.bootstrap();
    });

    tearDown(() => controller.dispose());

    test('the lucky number goes and comes back with its block', () async {
      await controller.removeTodayTile(TodayTile.lucky);
      expect(controller.todayLayout.shows(TodayBlock.luckyNumber), isFalse);
      expect(controller.showsTodayTile(TodayTile.lucky), isFalse);
      await controller.addTodayTile(TodayTile.lucky);
      expect(controller.todayLayout.shows(TodayBlock.luckyNumber), isTrue);
      expect(
        controller.todayTiles.tiles
            .where((entry) => controller.showsTodayTile(entry.tile))
            .last
            .tile,
        TodayTile.lucky,
      );
    });

    test('a figure added with the summary off comes back alone', () async {
      await controller.removeTodayBlock(TodayBlock.summary);
      expect(controller.showsTodayTile(TodayTile.grades), isFalse);
      await controller.addTodayTile(TodayTile.attendance);
      expect(controller.todayLayout.shows(TodayBlock.summary), isTrue);
      expect(controller.showsTodayTile(TodayTile.attendance), isTrue);
      expect(controller.showsTodayTile(TodayTile.grades), isFalse);
      expect(controller.showsTodayTile(TodayTile.messages), isFalse);
    });

    test('changes are kept', () async {
      await controller.resizeTodayTile(TodayTile.messages, TileSize.large);
      await controller.arrangeTodayTiles(
        placeTile(
          controller.todayTiles.standing(controller.showsTodayTile),
          TodayTile.messages,
          (column: 0, row: 0),
        ),
      );
      await controller.moveTodayBlock(
        TodayBlock.events,
        before: TodayBlock.currentLesson,
      );
      expect(await AppRepository().loadTodayTiles(), controller.todayTiles);
      expect(
        (await AppRepository().loadTodayLayout())!.visible.first,
        TodayBlock.events,
      );
      expect(controller.todayTiles.tiles.first, (
        tile: TodayTile.messages,
        size: TileSize.large,
        visible: true,
      ));
    });

    test('a block added comes last and shows', () async {
      await controller.addTodayBlock(TodayBlock.grades);
      expect(controller.todayLayout.blocks.last, (
        block: TodayBlock.grades,
        visible: true,
      ));
    });
  });
}
