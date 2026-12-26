import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import 'pin_drop_levels.dart';
import 'pin_drop_model.dart';
import 'pin_drop_painter.dart';

/// A short-lived effect particle (steam, sparks, blast), in cell units.
class PinPuff {
  PinPuff(this.x, this.y, this.vx, this.vy, this.life, this.size, this.color);

  double x;
  double y;
  final double vx;
  final double vy;
  final double life;
  final double size;
  final Color color;
  double age = 0;
}

/// Pin Drop: pull the pins of a vault in the right order so the gold
/// lands in the cart.
///
/// Grains fall under a fixed-step cell simulation ([Vault]). Lava that
/// reaches the cart burns it, water cools lava to stone, lava melts gold,
/// sand fills the gaps in the ramp and a bomb that touches lava blows up,
/// breaking cracked floors. The level is won once all the gold left the
/// shafts and enough of it is in the cart; stars come from the share of
/// gold collected, see [pinDropStars].
///
/// In Zen ([ArcadeSetup.zen]) a vault that goes wrong is not lost: it
/// fills up again with every pin back in, see [zenResets].
class PinDropGame extends ArcadeLevelGame with TapCallbacks {
  PinDropGame(super.setup) : level = buildPinDropLevel(setup.level) {
    vault = level.build();
    _updateStatus();
  }

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 520;

  /// Cells per second a grain moves on screen.
  static const double drawSpeed = 34;

  /// Most simulation steps per frame.
  static const int maxStepsPerFrame = 4;

  /// Seconds between the end of the play and the result card.
  static const double endDelay = 0.8;

  /// How far from a pin, in cells, a tap still pulls it.
  static const double reach = 1.45;

  static const int maxPuffs = 160;

  final PinDropLevel level;
  late Vault vault;

  /// Times Zen filled the vault up again after a play went wrong.
  int zenResets = 0;

  /// Real time since the start, for animations.
  double clock = 0;

  /// Screen shake, from 0 (still) to 1 (strong). It fades out.
  double shake = 0;

  /// Glow of the cart after gold landed, from 1 down to 0.
  double cartGlow = 0;

  final List<PinPuff> puffs = [];

  // Layout, set in onGameResize.
  Rect board = Rect.zero;
  double cell = 0;

  final PinDropPainter _painter = PinDropPainter();
  final Random _fx = Random(5);
  double _acc = 0;
  double? _endLeft;
  VaultEnd _ending = VaultEnd.none;
  int _combo = 0;
  double _lastCoin = -10;
  double _lastHiss = -10;
  double _lastMelt = -10;
  int _statusGold = -1;

  @override
  bool get isRealTime => true;

  /// A settled vault waits for the next pin.
  @override
  bool get isMoving => !vault.settled || _endLeft != null;

  @override
  bool get hasProgress => vault.pins.any((p) => p.pulled);

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// How the play ended, once it did (the card shows a moment later).
  VaultEnd get ending => _ending;

  @override
  Size get fullSize =>
      Size(maxWidth, (maxWidth - 2 * 10) / vault.cols * vault.rows + 2 * 10);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 10.0;
    final width = min(size.x, maxWidth) - pad * 2;
    final height = size.y - pad * 2;
    cell = max(1, min(width / vault.cols, height / vault.rows));
    final w = cell * vault.cols;
    final h = cell * vault.rows;
    board = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  Offset toScreen(double x, double y) =>
      Offset(board.left + x * cell, board.top + y * cell);

  /// The pin a tap at screen [point] pulls, or null.
  int? pinAt(Offset point) {
    if (cell <= 1) return null;
    final x = (point.dx - board.left) / cell;
    final y = (point.dy - board.top) / cell;
    int? best;
    var bestDy = reach;
    for (final pin in vault.pins) {
      if (pin.pulled) continue;
      final from = pin.left - (pin.handleRight ? 0.6 : 1.6);
      final to = pin.right + 1 + (pin.handleRight ? 1.6 : 0.6);
      if (x < from || x > to) continue;
      final dy = (y - (pin.row + 0.5)).abs();
      if (dy < bestDy) {
        bestDy = dy;
        best = pin.id;
      }
    }
    return best;
  }

  @override
  void onTapDown(TapDownEvent event) {
    final id = pinAt(event.canvasPosition.toOffset());
    if (id != null) pullPin(id);
  }

  /// Pulls pin [id]. False when the play is over or the pin is out.
  bool pullPin(int id) {
    if (_ending != VaultEnd.none || result.value != null) return false;
    if (!vault.pull(id, clock)) return false;
    setup.sounds.tap();
    if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    return true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds: fixed simulation steps, effects and the end.
  /// Frames longer than 50 ms count as 50 ms.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, 0.05);
    clock += frame;
    shake = max(0, shake - frame * 2.5);
    cartGlow = max(0, cartGlow - frame * 2);
    if (_ending == VaultEnd.none) {
      _acc += frame;
      const stepTime = 1 / Vault.stepsPerSecond;
      var n = 0;
      while (_acc >= stepTime && n++ < maxStepsPerFrame) {
        _acc -= stepTime;
        vault.step();
        _handleEvents();
        _ending = vault.end;
        if (_ending != VaultEnd.none) {
          _endLeft = endDelay;
          break;
        }
      }
      if (_acc > stepTime) _acc = stepTime;
    }
    _glide(frame);
    _updatePuffs(frame);
    _updateStatus();
    final left = _endLeft;
    if (left != null && result.value == null) {
      _endLeft = left - frame;
      if (_endLeft! <= 0) _finish();
    }
  }

  void _finish() {
    if (setup.zen && _ending != VaultEnd.won) {
      _zenReset();
      return;
    }
    switch (_ending) {
      case VaultEnd.won:
        finish(ArcadeResult.won(vault.stars));
      case VaultEnd.burned:
        finish(const ArcadeResult.lost('Lava burned the cart'));
      case VaultEnd.blown:
        finish(const ArcadeResult.lost('A bomb blew up the cart'));
      case VaultEnd.short:
        finish(const ArcadeResult.lost('Too little gold reached the cart'));
      case VaultEnd.none:
        break;
    }
  }

  /// Zen instead of a lost level: the vault fills up again.
  void _zenReset() {
    zenResets++;
    vault = level.build();
    _ending = VaultEnd.none;
    _endLeft = null;
    _acc = 0;
    _combo = 0;
    _statusGold = -1;
    puffs.clear();
    setup.sounds.whoosh();
  }

  void _glide(double frame) {
    final reachStep = drawSpeed * frame;
    double toward(double from, int to) {
      final d = to - from;
      if (d.abs() <= reachStep || d.abs() > 4) return to.toDouble();
      return from + d.sign * reachStep;
    }

    for (final p in vault.particles) {
      p.px = toward(p.px, p.x);
      p.py = toward(p.py, p.y);
    }
  }

  void _handleEvents() {
    for (final e in vault.events) {
      switch (e.kind) {
        case VaultEventKind.collect:
          cartGlow = 1;
          _puff(e.x + 0.5, e.y, 4, PinDropPainter.gold, 2.5, 0.5);
          if (clock - _lastCoin > 0.5) _combo = 0;
          if (clock - _lastCoin > 0.07) {
            _combo = min(_combo + 1, 6);
            setup.sounds.complete(_combo);
            _lastCoin = clock;
          }
        case VaultEventKind.steam:
          _puff(e.x + 0.5, e.y + 0.5, 5, PinDropPainter.steam, 1.6, 0.9);
          if (clock - _lastHiss > 0.3) {
            setup.sounds.whoosh();
            _lastHiss = clock;
          }
        case VaultEventKind.melt:
          _puff(e.x + 0.5, e.y + 0.5, 6, PinDropPainter.lavaCore, 3, 0.5);
          if (clock - _lastMelt > 0.2) {
            setup.sounds.blocked();
            _lastMelt = clock;
          }
        case VaultEventKind.blast:
          _puff(e.x + 0.5, e.y + 0.5, 36, PinDropPainter.lavaCore, 7, 0.7);
          _puff(e.x + 0.5, e.y + 0.5, 14, PinDropPainter.steam, 3, 1.1);
          shake = 1;
          setup.sounds.whoosh();
          if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
        case VaultEventKind.burn || VaultEventKind.boom:
          _puff(e.x + 0.5, e.y, 30, PinDropPainter.lavaMid, 6, 0.9);
          shake = 1;
          if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
        case VaultEventKind.splash:
          _puff(e.x + 0.5, e.y, 2, PinDropPainter.waterLight, 2, 0.4);
      }
    }
    vault.events.clear();
  }

  void _puff(
    double x,
    double y,
    int count,
    Color color,
    double speed,
    double life,
  ) {
    for (var k = 0; k < count; k++) {
      if (puffs.length >= maxPuffs) puffs.removeAt(0);
      final angle = _fx.nextDouble() * pi * 2;
      final push = speed * (0.3 + _fx.nextDouble() * 0.7);
      puffs.add(
        PinPuff(
          x,
          y,
          cos(angle) * push,
          sin(angle) * push - (color == PinDropPainter.steam ? 1.5 : 0),
          life * (0.6 + _fx.nextDouble() * 0.4),
          0.15 + _fx.nextDouble() * 0.2,
          color,
        ),
      );
    }
  }

  void _updatePuffs(double frame) {
    for (final p in puffs) {
      p.age += frame;
      p.x += p.vx * frame;
      p.y += p.vy * frame;
    }
    puffs.removeWhere((p) => p.age >= p.life);
  }

  @override
  String get semanticsSummary => [
    'Gold ${vault.collected} of ${vault.totalGold} in the cart',
    'need ${vault.need}',
    plural(vault.pinsLeft, 'pin'),
  ].join(', ');

  /// One node per pin still in, over the pin; a tap pulls it. The label
  /// says what rests on it.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final pins = [...vault.pins]..sort((a, b) => a.row.compareTo(b.row));
    return [
      for (final pin in pins)
        if (!pin.pulled)
          ArcadeSemanticsNode(
            rect: Rect.fromLTRB(
              board.left + pin.left * cell,
              board.top + pin.row * cell,
              board.left + (pin.right + 1) * cell,
              board.top + (pin.row + 1) * cell,
            ),
            label: _pinLabel(pin, pins.indexOf(pin)),
            onTap: () => pullPin(pin.id),
          ),
    ];
  }

  String _pinLabel(Pin pin, int order) {
    // Grains in the open cells right above the pin, up to the first wall.
    final counts = <Grain, int>{};
    for (var x = pin.left; x <= pin.right; x++) {
      for (var y = pin.row - 1; y >= 0 && !vault.solidAt(x, y); y--) {
        final grain = vault.at(x, y)?.kind;
        if (grain != null) counts[grain] = (counts[grain] ?? 0) + 1;
      }
    }
    final holds = [for (final e in counts.entries) plural(e.value, e.key.name)];
    return [
      'Pin ${order + 1} from the top',
      'row ${pin.row + 1}, columns ${pin.left + 1} to ${pin.right + 1}',
      holds.isEmpty ? 'holds nothing' : 'holds ${holds.join(', ')}',
    ].join(', ');
  }

  void _updateStatus() {
    if (_statusGold == vault.collected) return;
    _statusGold = vault.collected;
    status.value =
        'Gold ${vault.collected}/${vault.totalGold} · Need ${vault.need}';
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 7;
        canvas.translate(sin(clock * 91) * amount, cos(clock * 77) * amount);
        _painter.render(canvas, this);
        canvas.restore();
      } else {
        _painter.render(canvas, this);
      }
    }
    super.render(canvas);
  }
}
