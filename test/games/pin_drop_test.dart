import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/pin_drop/pin_drop_game.dart';
import 'package:lorem_arcade/games/pin_drop/pin_drop_levels.dart';
import 'package:lorem_arcade/games/pin_drop/pin_drop_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

/// A tiny vault: one 3-wide room on a pin over a cart.
Vault _box(List<(int, int, Grain)> grains, {List<int> pinRows = const [3]}) {
  const cols = 5;
  const rows = 8;
  final tiles = List.filled(cols * rows, Tile.wall);
  for (var y = 1; y < rows; y++) {
    for (var x = 1; x <= 3; x++) {
      tiles[y * cols + x] = y >= rows - 1 ? Tile.cart : Tile.empty;
    }
  }
  return Vault(
    cols: cols,
    rows: rows,
    tiles: tiles,
    pins: [
      for (var i = 0; i < pinRows.length; i++)
        Pin(i, pinRows[i], 1, 3, handleRight: true),
    ],
    grains: grains,
    shaftBottom: rows - 2,
    need: 1,
  );
}

void _settle(Vault v) {
  for (var i = 0; i < 400 && !v.settled; i++) {
    v.step();
  }
}

/// Pulls [order] in [game], ticking at 60 fps until each pull settles,
/// then runs until the result card would show.
void _play(PinDropGame game, List<int> order) {
  void run() {
    for (var i = 0; i < 1200 && !game.vault.settled; i++) {
      if (game.ending != VaultEnd.none) return;
      game.tick(1 / 60);
    }
  }

  run();
  for (final id in order) {
    if (game.ending != VaultEnd.none) break;
    game.pullPin(id);
    game.tick(1 / 60);
    run();
  }
  for (var i = 0; i < 120 && game.result.value == null; i++) {
    game.tick(1 / 60);
  }
}

void main() {
  group('Vault', () {
    test('a pin holds grains until it is pulled', () {
      final v = _box([(2, 2, Grain.gold)]);
      _settle(v);
      expect(v.at(2, 2)?.kind, Grain.gold);
      v.pull(0);
      _settle(v);
      expect(v.collected, 1);
      expect(v.end, VaultEnd.won);
    });

    test('water cools lava to stone', () {
      final v = _box(
        [
          for (var x = 1; x <= 3; x++) (x, 1, Grain.water),
          for (var x = 1; x <= 3; x++) (x, 4, Grain.lava),
          for (var x = 1; x <= 3; x++) (x, 5, Grain.lava),
        ],
        pinRows: [2, 6],
      );
      v.pull(0);
      _settle(v);
      expect(v.particles.where((p) => p.kind == Grain.lava), isEmpty);
      expect(v.particles.where((p) => p.kind == Grain.stone).length, 6);
      expect(v.events.map((e) => e.kind), contains(VaultEventKind.steam));
    });

    test('lava melts gold and burns the cart', () {
      final v = _box([(2, 1, Grain.lava), (2, 4, Grain.gold)], pinRows: [2, 5]);
      v.pull(0);
      _settle(v);
      expect(v.lost, 1);
      v.pull(1);
      for (var i = 0; i < 100 && v.end == VaultEnd.none; i++) {
        v.step();
      }
      expect(v.end, VaultEnd.burned);
    });

    test('a bomb blows up in lava and breaks cracked walls', () {
      final v = _box([(2, 1, Grain.lava), (2, 5, Grain.bomb)], pinRows: [2]);
      for (var x = 1; x <= 3; x++) {
        v.tiles[6 * v.cols + x] = Tile.crack;
      }
      v.pull(0);
      _settle(v);
      expect(v.tileAt(2, 6), Tile.empty);
      expect(v.particles, isEmpty);
      expect(v.events.map((e) => e.kind), contains(VaultEventKind.blast));
    });

    test('a bomb in the cart blows it up', () {
      final v = _box([(2, 2, Grain.bomb)]);
      v.pull(0);
      _settle(v);
      expect(v.end, VaultEnd.blown);
    });

    test('stars by the share of gold in the cart', () {
      expect(pinDropStars(10, 10), 3);
      expect(pinDropStars(9, 10), 3);
      expect(pinDropStars(8, 10), 2);
      expect(pinDropStars(6, 10), 1);
    });
  });

  group('Levels', () {
    test('the same level gives the same vault', () {
      final a = buildPinDropLevel(17);
      final b = buildPinDropLevel(17);
      expect(a.grains, b.grains);
      expect(a.pins, b.pins);
      expect(a.solution, b.solution);
    });

    test('the stored order wins levels 1 to 30 with 3 stars', () {
      for (var level = 1; level <= 30; level++) {
        final l = buildPinDropLevel(level);
        final run = simulatePinDrop(l, l.solution);
        expect(run.won, isTrue, reason: 'level $level: ${run.end}');
        expect(run.stars, 3, reason: 'level $level');
        expect(l.grains.length, lessThanOrEqualTo(150));
      }
    });

    test('a wrong order loses on the levels with hazards', () {
      for (var level = 3; level <= 30; level++) {
        final l = buildPinDropLevel(level);
        expect(l.wrong, isNotNull, reason: 'level $level');
        expect(
          simulatePinDrop(l, l.wrong!).won,
          isFalse,
          reason: 'level $level',
        );
      }
      final burn = buildPinDropLevel(3);
      expect(simulatePinDrop(burn, burn.wrong!).end, VaultEnd.burned);
    });

    test('rules come one at a time', () {
      bool has(int level, Grain g) =>
          buildPinDropLevel(level).grains.any((e) => e.$3 == g);
      expect(has(1, Grain.lava) || has(2, Grain.lava), isFalse);
      expect(has(3, Grain.lava) && has(3, Grain.water), isTrue);
      expect(has(4, Grain.sand), isFalse);
      expect(has(5, Grain.sand), isTrue);
      expect(has(5, Grain.bomb), isFalse);
      expect(has(6, Grain.bomb), isTrue);
      for (var level = 1; level <= 6; level++) {
        expect(buildPinDropLevel(level).hint, isNotEmpty);
      }
    });

    test('levels get bigger and need more gold', () {
      expect(needShare(30), greaterThan(needShare(1)));
      expect(
        buildPinDropLevel(25).pins.length,
        greaterThan(buildPinDropLevel(1).pins.length),
      );
    });
  });

  group('Game', () {
    test('the stored order wins in real time', () {
      for (final level in [1, 3, 5, 6, 12]) {
        final game = PinDropGame(_setup(level));
        expect(game.hasProgress, isFalse);
        _play(game, game.level.solution);
        expect(game.hasProgress, isTrue);
        expect(game.result.value?.won, isTrue, reason: 'level $level');
        expect(game.result.value?.stars, 3, reason: 'level $level');
        expect(game.status.value, startsWith('Gold '));
      }
    });

    test('lava in the cart loses', () {
      final game = PinDropGame(_setup(3));
      _play(game, game.level.wrong!);
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'Lava burned the cart');
    });

    test('a pin pulls once and plays a sound', () {
      final sounds = _FakeSounds();
      final game = PinDropGame(_setup(4, sounds));
      expect(game.pullPin(0), isTrue);
      expect(game.pullPin(0), isFalse);
      expect(sounds.events, ['tap']);
      _play(game, game.level.solution);
      expect(sounds.events.where((e) => e.startsWith('complete')), isNotEmpty);
      expect(sounds.events, contains('whoosh'));
    });

    test('taps near a pin find it', () {
      final game = PinDropGame(_setup(3))..onGameResize(Vector2(400, 760));
      final pin = game.vault.pins[1];
      final centre = game.toScreen(pin.left + 1.5, pin.row + 0.5);
      expect(game.pinAt(centre), 1);
      expect(game.pinAt(centre.translate(0, game.cell * 0.9)), 1);
      expect(game.cell * PinDropGame.reach * 2, greaterThan(48));
      expect(game.pinAt(game.toScreen(1, 1)), isNull);
    });

    testWithGame<PinDropGame>(
      'renders without errors',
      () => PinDropGame(_setup(6)),
      (game) async {
        game.onGameResize(Vector2(400, 760));
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        game.pullPin(game.level.solution.first);
        for (var i = 0; i < 20; i++) {
          game.tick(1 / 60);
        }
        game.render(canvas);
        _play(game, game.level.solution);
        game.render(canvas);
        recorder.endRecording();
      },
    );
  });

  testWidgets('a tap pulls the pin', (tester) async {
    final game = PinDropGame(_setup(1));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    final pin = game.vault.pins.first;
    await tester.tapAt(game.toScreen(pin.left + 1.5, pin.row + 0.5));
    await tester.pump(const Duration(seconds: 1));
    expect(pin.pulled, isTrue);
  });

  group('Zen', () {
    test('a vault that goes wrong fills up again and can be won', () {
      final game = PinDropGame(zenSetup(3));
      _play(game, game.level.wrong!);
      expect(game.result.value, isNull);
      expect(game.zenResets, 1);
      expect(game.vault.pins.every((p) => !p.pulled), isTrue);
      _play(game, game.level.solution);
      expect(game.result.value?.won, isTrue);
    });
  });
}

class _FakeSounds implements GameSounds {
  final List<String> events = [];

  @override
  void tap() => events.add('tap');

  @override
  void whoosh() => events.add('whoosh');

  @override
  void blocked() => events.add('blocked');

  @override
  void complete(int combo) => events.add('complete $combo');

  @override
  void win() => events.add('win');

  @override
  void fail() => events.add('fail');
}
