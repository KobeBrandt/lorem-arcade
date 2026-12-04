import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/bolt_out/bolt_out_game.dart';
import 'package:lorem_arcade/games/bolt_out/bolt_out_generator.dart';
import 'package:lorem_arcade/games/bolt_out/bolt_out_model.dart';
import 'package:lorem_arcade/games/bolt_out/bolt_out_solver.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

BoltOutGame _game(int level) => BoltOutGame(
  ArcadeSetup(
    level: level,
    style: const BlockStyle(palette: AppColors.blocks),
    haptics: false,
  ),
);

/// A tiny hand-made level: plate 1 lies over bolt 0 of plate 0.
BoltOutLevel _tiny() => const BoltOutLevel(
  cols: 3,
  rows: 3,
  plates: [
    BoltPlate(x0: 0, y0: 0, x1: 2, y1: 0, tint: 0),
    BoltPlate(x0: 0, y0: 0, x1: 0, y1: 2, tint: 1),
  ],
  bolts: [
    BoltSpec(plate: 0, x: 0, y: 0, color: 0),
    BoltSpec(plate: 0, x: 2, y: 0, color: 1),
    BoltSpec(plate: 0, x: 1, y: 0, color: 1),
    BoltSpec(plate: 1, x: 0, y: 1, color: 0),
    BoltSpec(plate: 1, x: 0, y: 2, color: 0),
  ],
  boxes: [0, 1],
  plan: [],
);

void _run(BoltOutGame game, [double seconds = 3]) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    game.tick(1 / 60);
  }
}

void main() {
  group('Rules', () {
    test('a covered bolt stays in until the plate above is gone', () {
      final board = BoltOutBoard(_tiny());
      expect(board.covered(0), isTrue);
      expect(board.tap(0), BoltTap.blocked);
      expect(board.tap(3), BoltTap.out);
      expect(board.tap(4), BoltTap.out);
      expect(board.plateGone(1), isTrue);
      expect(board.covered(0), isFalse);
    });

    test('a full box leaves and the next takes tray bolts', () {
      final rack = BoxRack([0, 1, 2]);
      final events = <BoltEvent>[];
      rack.deposit(10, 2, events);
      expect(events.single, isA<BoltToTray>());
      expect(rack.trayCount, 1);
      for (var i = 0; i < 3; i++) {
        rack.deposit(i, 0, events);
      }
      expect(events.whereType<BoxDone>().single.color, 0);
      expect(rack.open[0]!.color, 2);
      expect(rack.open[0]!.bolts, [10]);
      expect(rack.trayCount, 0);
      expect(rack.trayPeak, 1);
    });

    test('the tray filling up loses', () {
      final rack = BoxRack([0, 0, 1, 1]);
      for (var i = 0; i < traySlots; i++) {
        expect(rack.lost, isFalse);
        rack.deposit(i, 3, []);
      }
      expect(rack.lost, isTrue);
    });

    test('a pivot plate on its last bolt stops covering', () {
      const level = BoltOutLevel(
        cols: 3,
        rows: 2,
        plates: [
          BoltPlate(x0: 1, y0: 1, x1: 2, y1: 1, tint: 0),
          BoltPlate(x0: 0, y0: 0, x1: 2, y1: 1, tint: 1, pivot: true),
        ],
        bolts: [
          BoltSpec(plate: 0, x: 1, y: 1, color: 0),
          BoltSpec(plate: 0, x: 2, y: 1, color: 0),
          BoltSpec(plate: 1, x: 0, y: 0, color: 0),
          BoltSpec(plate: 1, x: 2, y: 0, color: 1),
          BoltSpec(plate: 1, x: 0, y: 1, color: 1),
          BoltSpec(plate: 1, x: 1, y: 0, color: 1),
        ],
        boxes: [0, 1],
        plan: [],
      );
      final board = BoltOutBoard(level);
      expect(board.tap(0), BoltTap.blocked);
      board.tap(3);
      board.tap(4);
      final events = <BoltEvent>[];
      board.tap(5, events);
      expect(events.whereType<PlateSwing>().single.bolt, 2);
      expect(board.hanging(1), isTrue);
      expect(board.tap(0), BoltTap.out);
    });

    test('locked bolts open with the key bolt', () {
      const level = BoltOutLevel(
        cols: 3,
        rows: 1,
        plates: [BoltPlate(x0: 0, y0: 0, x1: 2, y1: 0, tint: 0)],
        bolts: [
          BoltSpec(plate: 0, x: 0, y: 0, color: 0, locked: true),
          BoltSpec(plate: 0, x: 1, y: 0, color: 0, key: true),
          BoltSpec(plate: 0, x: 2, y: 0, color: 0),
        ],
        boxes: [0],
        plan: [],
      );
      final board = BoltOutBoard(level);
      expect(board.tap(0), BoltTap.locked);
      final events = <BoltEvent>[];
      board.tap(1, events);
      expect(events.whereType<LocksOpened>(), hasLength(1));
      expect(board.tap(0), BoltTap.out);
      expect(board.tap(2), BoltTap.out);
      expect(board.won, isTrue);
    });

    test('stars come from the fullest tray', () {
      expect(boltOutStars(0), 3);
      expect(boltOutStars(2), 3);
      expect(boltOutStars(3), 2);
      expect(boltOutStars(4), 1);
    });
  });

  group('Levels', () {
    test('are the same for the same level number', () {
      final a = buildBoltOutLevel(12);
      final b = buildBoltOutLevel(12);
      expect(a.plan, b.plan);
      expect(a.boxes, b.boxes);
      expect(
        [for (final x in a.bolts) x.color],
        [for (final x in b.bolts) x.color],
      );
    });

    test('levels 1 to 30 win by plan for 3 stars and by the solver', () {
      for (var l = 1; l <= 30; l++) {
        final level = buildBoltOutLevel(l);
        expect(level.bolts.length % boltsPerBox, 0, reason: 'level $l');
        expect(level.boxes.length * boltsPerBox, level.bolts.length);
        final points = {for (final b in level.bolts) (b.x, b.y)};
        expect(points.length, level.bolts.length, reason: 'level $l');
        for (var p = 0; p < level.plates.length; p++) {
          final count = level.bolts.where((b) => b.plate == p).length;
          expect(count, inInclusiveRange(1, 3), reason: 'level $l');
        }
        final byPlan = playBoltOutPlan(level, level.plan);
        expect(byPlan.won, isTrue, reason: 'level $l plan');
        expect(boltOutStars(byPlan.rack.trayPeak), 3, reason: 'level $l');
        expect(byPlan.rack.open.every((b) => b == null), isTrue);

        final solved = solveBoltOut(level);
        expect(solved, isNotNull, reason: 'level $l solver');
        expect(playBoltOutPlan(level, solved!).won, isTrue);
      }
    });

    test('rules join one at a time and levels grow', () {
      bool hasPivot(BoltOutLevel l) => l.plates.any((p) => p.pivot);
      bool hasLock(BoltOutLevel l) => l.bolts.any((b) => b.locked);
      bool hasGlass(BoltOutLevel l) => l.plates.any((p) => p.glass);
      for (var l = 1; l <= 5; l++) {
        final level = buildBoltOutLevel(l);
        expect(hasPivot(level) || hasLock(level) || hasGlass(level), isFalse);
      }
      expect(
        playBoltOutPlan(
          buildBoltOutLevel(1),
          buildBoltOutLevel(1).plan,
        ).rack.trayPeak,
        0,
      );
      final six = buildBoltOutLevel(6);
      expect(hasPivot(six), isTrue);
      expect(hasLock(six) || hasGlass(six), isFalse);
      final ten = buildBoltOutLevel(10);
      expect(hasLock(ten), isTrue);
      expect(hasGlass(ten), isFalse);
      expect(hasGlass(buildBoltOutLevel(14)), isTrue);
      expect(
        buildBoltOutLevel(30).plates.length,
        greaterThan(buildBoltOutLevel(1).plates.length),
      );
      expect(boltOutParams(30).colors, greaterThan(boltOutParams(1).colors));
    });
  });

  group('Game', () {
    test('playing the plan wins with 3 stars after the animations', () {
      final game = _game(8);
      game.onGameResize(Vector2(415, 820));
      expect(game.hasProgress, isFalse);
      for (final id in game.level.plan) {
        expect(game.tapBolt(id), BoltTap.out);
        _run(game, 0.1);
      }
      expect(game.hasProgress, isTrue);
      expect(game.result.value, isNull);
      _run(game);
      expect(game.result.value?.stars, 3);
      expect(game.flights, isEmpty);
      expect(game.trayView.every((b) => b == null), isTrue);
    });

    test('a covered bolt is blocked and the status counts bolts', () {
      final game = _game(3);
      final board = game.board;
      final covered = [
        for (var i = 0; i < game.level.bolts.length; i++)
          if (board.covered(i)) i,
      ];
      expect(covered, isNotEmpty);
      expect(game.tapBolt(covered.first), BoltTap.blocked);
      expect(
        game.status.value,
        'Bolts 0/${game.level.bolts.length} · Tray 0/5',
      );
    });

    test('a full tray loses', () {
      final game = _game(20);
      final board = game.board;
      while (game.result.value == null && !board.over) {
        // Always pick a bolt no open box takes, while there is one.
        final free = [
          for (var i = 0; i < game.level.bolts.length; i++)
            if (board.canRemove(i)) i,
        ];
        final bad = free.where(
          (i) => !board.rack.takes(game.level.bolts[i].color),
        );
        game.tapBolt(bad.isNotEmpty ? bad.first : free.first);
      }
      _run(game);
      expect(board.lost, isTrue);
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'The spare tray is full');
    });

    test('taps land on bolts and the painter draws', () {
      final game = _game(14);
      game.onGameResize(Vector2(415, 820));
      final id = game.level.plan.first;
      final b = game.level.bolts[id];
      final at = game.pointAt(b.x, b.y);
      expect(game.unit, greaterThanOrEqualTo(48));
      game.tapBolt(id);
      _run(game, 0.15);
      final recorder = PictureRecorder();
      game.render(Canvas(recorder));
      recorder.endRecording();
      expect(at.dy, greaterThan(game.trayRow.bottom));
    });
  });
}
