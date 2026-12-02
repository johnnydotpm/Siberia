import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';

void main() {
  group('the tiles of a glass Today', () {
    test('keep their order, size and whether they show', () {
      final tiles = TodayTiles.defaults
          .resized(TodayTile.grades, TileSize.wide)
          .withVisible(TodayTile.messages, false)
          .moved(TodayTile.lucky, before: TodayTile.grades);
      expect(tiles.encode(), [
        'lucky:small',
        'grades:wide',
        'attendance:small',
        '-messages:small',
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
        'attendance:large',
        // A lucky number has no large size.
        'lucky:small',
        '-grades:small',
        'messages:small',
      ]);
    });

    test('a tile put on the right is saved so, and forgets it when it is '
        'moved or grows', () {
      final right = TodayTiles.defaults.moved(
        TodayTile.attendance,
        before: TodayTile.messages,
        right: true,
      );
      expect(right.right, {TodayTile.attendance});
      expect(TodayTiles.decode(right.encode()), right);
      expect(right.encode(), contains('attendance:small:right'));
      expect(right, isNot(TodayTiles.defaults));
      expect(right.moved(TodayTile.attendance).right, isEmpty);
      expect(right.resized(TodayTile.attendance, TileSize.small).right, {
        TodayTile.attendance,
      });
      expect(right.resized(TodayTile.attendance, TileSize.wide).right, isEmpty);
    });

    test('a size a tile does not come in is not taken', () {
      expect(
        TodayTiles.defaults
            .resized(TodayTile.lucky, TileSize.large)
            .sizeOf(TodayTile.lucky),
        TileSize.small,
      );
      expect(TodayTile.lucky.sizes, isNot(contains(TileSize.large)));
      expect(TodayTile.grades.sizes, TileSize.values);
    });
  });

  group('the grid', () {
    test('pairs small tiles and gives wide and large ones a row', () {
      final rows = packTiles([
        ('a', TileSize.small),
        ('b', TileSize.small),
        ('c', TileSize.wide),
        ('d', TileSize.small),
        ('e', TileSize.large),
        ('f', TileSize.small),
      ]);
      expect(rows, [
        (first: 'a', second: 'b', size: TileSize.small, right: false),
        (first: 'c', second: null, size: TileSize.wide, right: false),
        // Alone before a wider tile: half its row stays empty.
        (first: 'd', second: null, size: TileSize.small, right: false),
        (first: 'e', second: null, size: TileSize.large, right: false),
        (first: 'f', second: null, size: TileSize.small, right: false),
      ]);
    });

    test('a small tile put on the right takes the right half of a row it '
        'starts, and pairs up as the second of one it does not', () {
      final rows = packTiles([
        ('a', TileSize.small),
        ('b', TileSize.small),
        ('c', TileSize.small),
        ('d', TileSize.small),
      ], right: (tile) => tile == 'a' || tile == 'd');
      expect(rows, [
        (first: 'a', second: null, size: TileSize.small, right: true),
        (first: 'b', second: 'c', size: TileSize.small, right: false),
        (first: 'd', second: null, size: TileSize.small, right: true),
      ]);
      final paired = packTiles([
        ('a', TileSize.small),
        ('b', TileSize.small),
      ], right: (tile) => tile == 'b');
      expect(paired.single.second, 'b');
      final column = packTiles(
        [('a', TileSize.small)],
        oneColumn: true,
        right: (_) => true,
      );
      expect(column.single.right, isFalse);
    });

    test('in one column, every tile has a row', () {
      final rows = packTiles([
        ('a', TileSize.small),
        ('b', TileSize.small),
      ], oneColumn: true);
      expect(rows.map((row) => row.second), [null, null]);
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
      expect(controller.todayTiles.tiles.last.tile, TodayTile.lucky);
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
      await controller.moveTodayTile(
        TodayTile.messages,
        before: TodayTile.grades,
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
