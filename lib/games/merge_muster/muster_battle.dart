import 'dart:math';

import 'muster_model.dart';

/// One unit in a running battle.
class Fighter {
  Fighter({
    required this.id,
    required this.unit,
    required this.isPlayer,
    required this.cell,
    required this.x,
    required this.y,
    required this.cooldown,
  }) : hp = unit.maxHp;

  /// Index in [MusterBattle.fighters]; also the tie breaker.
  final int id;
  final Unit unit;
  final bool isPlayer;

  /// Grid cell the unit started in.
  final int cell;

  double x;
  double y;
  double hp;
  double cooldown;
  Fighter? target;
  double _retarget = 0;

  /// Seconds since the last hit taken (for the flash), large when none.
  double hitAge = 9;

  /// Seconds since the unit fell, or -1 while it stands.
  double deadAge = -1;

  bool get alive => hp > 0;
  double get radius => unit.radius;
  UnitKind get kind => unit.kind;

  double distanceTo(Fighter o) {
    final dx = o.x - x;
    final dy = o.y - y;
    return sqrt(dx * dx + dy * dy);
  }

  /// Space between the two bodies.
  double gapTo(Fighter o) => distanceTo(o) - radius - o.radius;
}

/// What the battle shows for one action.
enum FxKind { hit, arrow, heal }

/// A short effect: a melee hit, an arrow in flight or a heal.
class BattleFx {
  BattleFx(this.kind, this.fromX, this.fromY, this.toX, this.toY, this.player);

  final FxKind kind;
  final double fromX;
  final double fromY;
  final double toX;
  final double toY;

  /// True when the player's side acted.
  final bool player;
  double age = 0;

  static const double life = 0.3;
}

/// Field coordinates, in cells. Enemy rows are on top (row 0, the enemy
/// front, at y 2.5), then a [gap], then the player's rows (front at
/// y 3 + gap + 0.5).
class MusterField {
  static const double gap = 1.5;
  static const double width = MusterGrid.cols * 1.0;
  static const double height = MusterGrid.rows * 2 + gap;

  static double cellX(int cell) => MusterGrid.colOf(cell) + 0.5;

  static double playerY(int cell) =>
      MusterGrid.rows + gap + MusterGrid.rowOf(cell) + 0.5;

  static double enemyY(int cell) =>
      MusterGrid.rows - MusterGrid.rowOf(cell) - 0.5;
}

/// The fight of two grids. Fixed steps of [step] seconds, no randomness
/// but the seeded start delays, so the same armies and seed always end
/// the same way.
///
/// Every unit picks the nearest foe, except that a foe standing close
/// to an enemy shield has to pick that shield. Fighters walk until their
/// target is in reach, then act on their cooldown. Healers mend the
/// most hurt ally in reach and poke foes when nobody is hurt. All
/// actions of one step land at once, so neither side goes first.
class MusterBattle {
  MusterBattle(MusterGrid player, MusterGrid enemy, {int seed = 0}) {
    final rng = Random(seed);
    void add(MusterGrid grid, bool isPlayer) {
      for (var c = 0; c < MusterGrid.cellCount; c++) {
        final unit = grid[c];
        if (unit == null) continue;
        fighters.add(
          Fighter(
            id: fighters.length,
            unit: unit,
            isPlayer: isPlayer,
            cell: c,
            x: MusterField.cellX(c),
            y: isPlayer ? MusterField.playerY(c) : MusterField.enemyY(c),
            cooldown: unit.kind.cooldown * (0.3 + 0.4 * rng.nextDouble()),
          ),
        );
      }
    }

    add(player, true);
    add(enemy, false);
  }

  static const double step = 1 / 30;

  /// A battle that runs this long ends as a loss for the player.
  static const double timeLimit = 60;

  /// Foes this close (gap between bodies) to a shield must attack it.
  static const double tauntReach = 0.9;

  final List<Fighter> fighters = [];
  final List<BattleFx> fx = [];

  double time = 0;
  double _pending = 0;

  /// Null while the fight runs; then whether the player won.
  bool? playerWon;

  bool get isOver => playerWon != null;

  Iterable<Fighter> side(bool player) =>
      fighters.where((f) => f.isPlayer == player);

  int aliveCount(bool player) =>
      fighters.where((f) => f.isPlayer == player && f.alive).length;

  /// Cells of the player's units still standing.
  Set<int> get playerSurvivors => {
    for (final f in fighters)
      if (f.isPlayer && f.alive) f.cell,
  };

  /// Runs whole steps for [dt] seconds.
  void advance(double dt) {
    _pending += dt;
    while (_pending >= step && !isOver) {
      _pending -= step;
      tick();
    }
    if (isOver) _ageEffects(dt);
  }

  /// Runs until the battle ends. Returns whether the player won.
  bool runToEnd() {
    while (!isOver) {
      tick();
    }
    return playerWon!;
  }

  /// One fixed step.
  void tick() {
    if (isOver) return;
    time += step;
    _ageEffects(step);
    final actions = <(Fighter, Fighter, double)>[];
    for (final f in fighters) {
      if (!f.alive) continue;
      f.cooldown -= step;
      f._retarget -= step;
      if (f.kind == UnitKind.healer) {
        _healerStep(f, actions);
      } else {
        _fighterStep(f, actions);
      }
    }
    for (final (from, to, amount) in actions) {
      if (!to.alive) continue;
      if (amount < 0) {
        to.hp = min(to.unit.maxHp, to.hp - amount);
      } else {
        to.hp -= amount;
        to.hitAge = 0;
        if (to.hp <= 0) to.deadAge = 0;
      }
      fx.add(
        BattleFx(
          amount < 0
              ? FxKind.heal
              : (from.kind.isRanged ? FxKind.arrow : FxKind.hit),
          from.x,
          from.y,
          to.x,
          to.y,
          from.isPlayer,
        ),
      );
    }
    _separate();
    final players = aliveCount(true);
    final enemies = aliveCount(false);
    if (enemies == 0) {
      playerWon = true;
    } else if (players == 0 || time >= timeLimit) {
      playerWon = false;
    }
  }

  void _ageEffects(double dt) {
    for (final e in fx) {
      e.age += dt;
    }
    fx.removeWhere((e) => e.age >= BattleFx.life);
    for (final f in fighters) {
      f.hitAge += dt;
      if (f.deadAge >= 0) f.deadAge += dt;
    }
  }

  /// Nearest foe, but a foe close to one of its own shields must be
  /// skipped for that shield.
  Fighter? _pickFoe(Fighter f) {
    Fighter? best;
    var bestD = double.infinity;
    Fighter? taunt;
    var tauntD = double.infinity;
    for (final o in fighters) {
      if (!o.alive || o.isPlayer == f.isPlayer) continue;
      final d = f.distanceTo(o);
      if (d < bestD) {
        bestD = d;
        best = o;
      }
      if (o.kind == UnitKind.shield && f.gapTo(o) <= tauntReach && d < tauntD) {
        tauntD = d;
        taunt = o;
      }
    }
    return taunt ?? best;
  }

  void _fighterStep(Fighter f, List<(Fighter, Fighter, double)> actions) {
    var target = f.target;
    if (target == null || !target.alive || f._retarget <= 0) {
      target = f.target = _pickFoe(f);
      f._retarget = 0.4;
    }
    if (target == null) return;
    if (f.gapTo(target) <= f.kind.reach) {
      if (f.cooldown <= 0) {
        f.cooldown = f.kind.cooldown;
        actions.add((f, target, f.unit.power));
      }
    } else {
      _walk(f, target.x, target.y);
    }
  }

  void _healerStep(Fighter f, List<(Fighter, Fighter, double)> actions) {
    // Most hurt ally (by missing health share), itself included.
    Fighter? hurt;
    var worst = 0.999;
    for (final o in fighters) {
      if (!o.alive || o.isPlayer != f.isPlayer) continue;
      final share = o.hp / o.unit.maxHp;
      if (share < worst) {
        worst = share;
        hurt = o;
      }
    }
    if (hurt != null) {
      if (identical(hurt, f) || f.gapTo(hurt) <= f.kind.reach) {
        if (f.cooldown <= 0) {
          f.cooldown = f.kind.cooldown;
          actions.add((f, hurt, -f.unit.heal));
        }
      } else {
        _walk(f, hurt.x, hurt.y);
      }
      return;
    }
    // Nobody hurt: poke a foe in reach, else keep near the closest ally.
    final foe = _pickFoe(f);
    if (foe != null && f.gapTo(foe) <= f.kind.reach) {
      if (f.cooldown <= 0) {
        f.cooldown = f.kind.cooldown;
        actions.add((f, foe, f.unit.power));
      }
      return;
    }
    Fighter? friend;
    var friendD = double.infinity;
    for (final o in fighters) {
      if (!o.alive || o.isPlayer != f.isPlayer || o.kind == UnitKind.healer) {
        continue;
      }
      final d = f.distanceTo(o);
      if (d < friendD) {
        friendD = d;
        friend = o;
      }
    }
    if (friend != null && f.gapTo(friend) > 0.8) {
      _walk(f, friend.x, friend.y);
    } else if (friend == null && foe != null) {
      _walk(f, foe.x, foe.y);
    }
  }

  void _walk(Fighter f, double tx, double ty) {
    final dx = tx - f.x;
    final dy = ty - f.y;
    final d = sqrt(dx * dx + dy * dy);
    if (d < 1e-6) return;
    final s = min(d, f.kind.speed * step);
    f.x += dx / d * s;
    f.y += dy / d * s;
  }

  /// Pushes overlapping bodies apart and keeps everyone on the field.
  void _separate() {
    for (var i = 0; i < fighters.length; i++) {
      final a = fighters[i];
      if (!a.alive) continue;
      for (var j = i + 1; j < fighters.length; j++) {
        final b = fighters[j];
        if (!b.alive) continue;
        var dx = b.x - a.x;
        var dy = b.y - a.y;
        var d = sqrt(dx * dx + dy * dy);
        final min = a.radius + b.radius;
        if (d >= min) continue;
        if (d < 1e-6) {
          // Same spot: split along x, the lower id to the left.
          dx = 1;
          dy = 0;
          d = 1;
        }
        final push = (min - d) / 2;
        a.x -= dx / d * push;
        a.y -= dy / d * push;
        b.x += dx / d * push;
        b.y += dy / d * push;
      }
    }
    for (final f in fighters) {
      f.x = f.x.clamp(f.radius, MusterField.width - f.radius);
      f.y = f.y.clamp(f.radius, MusterField.height - f.radius);
    }
  }
}
