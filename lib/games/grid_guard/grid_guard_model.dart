/// Grid Guard rules: a small board, a few guards, foes that show where
/// they will hit, and a hand of movement cards. Pure Dart, no Flame.
library;

/// What a square of the board is.
enum GuardTerrain { floor, wall, pit }

/// A movement card. Each card moves one guard; moving into a foe strikes
/// it instead (except [leap]).
enum GuardCard {
  step('Step', 'Move 1 square straight. Walk into a foe to strike it.'),
  stride('Stride', 'Move 1 or 2 squares straight.'),
  slant('Slant', 'Move 1 square diagonally.'),
  leap('Leap', 'Jump in an L, over anything. Cannot strike.'),
  dash('Dash', 'Run straight until something stops you.');

  const GuardCard(this.title, this.help);

  final String title;
  final String help;

  /// Offsets (row, col) the card reaches from the guard, for the little
  /// picture on the card.
  List<(int, int)> get pattern => switch (this) {
    GuardCard.step => const [(-1, 0), (0, 1), (1, 0), (0, -1)],
    GuardCard.stride => const [
      (-1, 0),
      (-2, 0),
      (0, 1),
      (0, 2),
      (1, 0),
      (2, 0),
      (0, -1),
      (0, -2),
    ],
    GuardCard.slant => const [(-1, -1), (-1, 1), (1, 1), (1, -1)],
    GuardCard.leap => guardKnight,
    GuardCard.dash => const [
      (-1, 0),
      (-2, 0),
      (0, 1),
      (0, 2),
      (1, 0),
      (2, 0),
      (0, -1),
      (0, -2),
    ],
  };
}

/// The kinds of foes.
enum FoeKind {
  /// Steps toward the nearest guard and bites the square next to it.
  biter('Biter'),

  /// Like a biter, but strikes do not hurt it: push it into a wall, a
  /// pit, another unit or another foe's attack.
  shell('Shell'),

  /// Shoots down a line; the first unit in the line is hit.
  spitter('Spitter'),

  /// Charges down a line and strikes the first unit it runs into.
  ram('Ram');

  const FoeKind(this.title);

  final String title;
}

/// Directions as (row, col) steps: 0-3 straight (up, right, down, left),
/// 4-7 diagonal.
const List<(int, int)> guardDirs = [
  (-1, 0),
  (0, 1),
  (1, 0),
  (0, -1),
  (-1, 1),
  (1, 1),
  (1, -1),
  (-1, -1),
];

/// The eight L jumps of [GuardCard.leap].
const List<(int, int)> guardKnight = [
  (-2, -1),
  (-2, 1),
  (-1, 2),
  (1, 2),
  (2, 1),
  (2, -1),
  (1, -2),
  (-1, -2),
];

/// Hit points of a guard at the start of a level.
const int guardMaxHp = 3;

/// One foe. [dir] is the straight direction (0-3) of its next attack.
class GuardFoe {
  GuardFoe(this.kind, this.pos, {this.hp = 1, this.dir = 0, int? maxHp})
    : maxHp = maxHp ?? hp;

  final FoeKind kind;
  int pos;
  int hp;
  int dir;

  /// Hit points it started with, for drawing.
  final int maxHp;

  GuardFoe copy() => GuardFoe(kind, pos, hp: hp, dir: dir, maxHp: maxHp);
}

/// The fixed part of a level: board, terrain and the card deck.
class GuardLayout {
  const GuardLayout({
    required this.size,
    required this.terrain,
    required this.deck,
  });

  final int size;
  final List<GuardTerrain> terrain;

  /// Cards are drawn from here in order and the deck wraps around.
  final List<GuardCard> deck;

  int row(int cell) => cell ~/ size;
  int col(int cell) => cell % size;

  /// The cell one [dir] step from [cell], or -1 off the board.
  int stepFrom(int cell, int dir) => offset(cell, guardDirs[dir]);

  /// The cell [delta] away from [cell], or -1 off the board.
  int offset(int cell, (int, int) delta) {
    final r = row(cell) + delta.$1;
    final c = col(cell) + delta.$2;
    if (r < 0 || c < 0 || r >= size || c >= size) return -1;
    return r * size + c;
  }
}

/// One play: a guard ([hero]) uses the card in hand [slot] and ends on
/// [dest]. When [strikeDir] is set it strikes the foe on [target] and
/// pushes it that way. [target] is the square the player taps.
class GuardMove {
  const GuardMove({
    required this.hero,
    required this.slot,
    required this.target,
    required this.dest,
    this.strikeDir = -1,
  });

  /// Skip the move; the foes still act.
  static const GuardMove wait = GuardMove(
    hero: -1,
    slot: -1,
    target: -1,
    dest: -1,
  );

  final int hero;
  final int slot;
  final int target;
  final int dest;
  final int strikeDir;

  bool get isWait => hero < 0;
  bool get strikes => strikeDir >= 0;

  @override
  String toString() =>
      isWait ? 'wait' : 'h$hero s$slot -> $target${strikes ? '!' : ''}';
}

/// What happened during one turn, for sounds and flashes.
class GuardReport {
  /// Foes that died this turn.
  int kills = 0;

  /// Damage the guards took this turn.
  int hurt = 0;

  /// Cells where something got hit, pushed into something or fell.
  final List<int> hits = [];
}

/// The changing part of a level. [play] runs one whole turn.
class GuardState {
  GuardState({
    required this.layout,
    required this.heroPos,
    required this.heroHp,
    required this.foes,
    required this.hand,
    this.deckIndex = 0,
    this.turn = 0,
    this.hpLost = 0,
  });

  /// A level start: hand of the first 3 cards, foes aimed (not moved).
  factory GuardState.start(
    GuardLayout layout,
    List<int> heroes,
    List<GuardFoe> foes,
  ) {
    final state = GuardState(
      layout: layout,
      heroPos: [...heroes],
      heroHp: [for (final _ in heroes) guardMaxHp],
      foes: [for (final f in foes) f.copy()],
      hand: [for (var i = 0; i < 3; i++) layout.deck[i % layout.deck.length]],
      deckIndex: 3,
    );
    state.plan(move: false);
    return state;
  }

  final GuardLayout layout;
  final List<int> heroPos;
  final List<int> heroHp;
  final List<GuardFoe> foes;
  final List<GuardCard> hand;
  int deckIndex;

  /// Turns played so far.
  int turn;

  /// Damage the guards took so far.
  int hpLost;

  GuardReport _report = GuardReport();

  GuardState clone() => GuardState(
    layout: layout,
    heroPos: [...heroPos],
    heroHp: [...heroHp],
    foes: [for (final f in foes) f.copy()],
    hand: [...hand],
    deckIndex: deckIndex,
    turn: turn,
    hpLost: hpLost,
  );

  bool get won => foes.isEmpty;
  bool get heroDown => heroHp.any((hp) => hp <= 0);

  /// Same position, same future: the hand as a set, the deck position
  /// within the deck. Turn and damage are not part of it.
  String get key {
    final b = StringBuffer();
    for (var i = 0; i < heroPos.length; i++) {
      b
        ..write(heroPos[i])
        ..write(':')
        ..write(heroHp[i])
        ..write(',');
    }
    b.write('|');
    for (final f in foes) {
      b
        ..write(f.kind.index)
        ..write(':')
        ..write(f.pos)
        ..write(':')
        ..write(f.hp)
        ..write(':')
        ..write(f.dir)
        ..write(',');
    }
    final cards = [for (final c in hand) c.index]..sort();
    b
      ..write('|')
      ..write(cards.join())
      ..write('|')
      ..write(deckIndex % layout.deck.length);
    return b.toString();
  }

  int heroAt(int cell) {
    for (var i = 0; i < heroPos.length; i++) {
      if (heroPos[i] == cell && heroHp[i] > 0) return i;
    }
    return -1;
  }

  int foeAt(int cell) {
    for (var i = 0; i < foes.length; i++) {
      if (foes[i].pos == cell && foes[i].hp > 0) return i;
    }
    return -1;
  }

  bool occupied(int cell) => heroAt(cell) >= 0 || foeAt(cell) >= 0;

  /// Floor with nobody on it.
  bool free(int cell) =>
      cell >= 0 &&
      layout.terrain[cell] == GuardTerrain.floor &&
      !occupied(cell);

  // ---------------------------------------------------------------- moves

  /// Every play of the card in [slot] by guard [hero].
  List<GuardMove> movesFor(int hero, int slot) {
    final out = <GuardMove>[];
    if (hero < 0 || hero >= heroPos.length || heroHp[hero] <= 0) return out;
    if (slot < 0 || slot >= hand.length) return out;
    final from = heroPos[hero];
    switch (hand[slot]) {
      case GuardCard.step:
        for (var d = 0; d < 4; d++) {
          _line(out, hero, slot, from, d, 1);
        }
      case GuardCard.slant:
        for (var d = 4; d < 8; d++) {
          _line(out, hero, slot, from, d, 1);
        }
      case GuardCard.stride:
        for (var d = 0; d < 4; d++) {
          _line(out, hero, slot, from, d, 2);
        }
      case GuardCard.dash:
        for (var d = 0; d < 4; d++) {
          _dash(out, hero, slot, from, d);
        }
      case GuardCard.leap:
        for (final k in guardKnight) {
          final to = layout.offset(from, k);
          if (free(to)) {
            out.add(GuardMove(hero: hero, slot: slot, target: to, dest: to));
          }
        }
    }
    return out;
  }

  void _line(
    List<GuardMove> out,
    int hero,
    int slot,
    int from,
    int dir,
    int reach,
  ) {
    var at = from;
    for (var i = 0; i < reach; i++) {
      final next = layout.stepFrom(at, dir);
      if (next < 0) return;
      if (foeAt(next) >= 0) {
        out.add(
          GuardMove(
            hero: hero,
            slot: slot,
            target: next,
            dest: at,
            strikeDir: dir,
          ),
        );
        return;
      }
      if (!free(next)) return;
      out.add(GuardMove(hero: hero, slot: slot, target: next, dest: next));
      at = next;
    }
  }

  void _dash(List<GuardMove> out, int hero, int slot, int from, int dir) {
    var at = from;
    while (true) {
      final next = layout.stepFrom(at, dir);
      if (next >= 0 && foeAt(next) >= 0) {
        out.add(
          GuardMove(
            hero: hero,
            slot: slot,
            target: next,
            dest: at,
            strikeDir: dir,
          ),
        );
        return;
      }
      if (!free(next)) break;
      at = next;
    }
    if (at != from) {
      out.add(GuardMove(hero: hero, slot: slot, target: at, dest: at));
    }
  }

  /// Every play this turn, plus [GuardMove.wait]. Two copies of a card
  /// give the same plays, so only the first copy is listed.
  List<GuardMove> allMoves() {
    final out = <GuardMove>[];
    final seen = <GuardCard>{};
    for (var slot = 0; slot < hand.length; slot++) {
      if (!seen.add(hand[slot])) continue;
      for (var hero = 0; hero < heroPos.length; hero++) {
        out.addAll(movesFor(hero, slot));
      }
    }
    out.add(GuardMove.wait);
    return out;
  }

  // ----------------------------------------------------------------- turn

  /// Plays [move] and then lets the foes attack and aim again.
  GuardReport play(GuardMove move) {
    _report = GuardReport();
    turn++;
    if (!move.isWait) {
      hand[move.slot] = layout.deck[deckIndex % layout.deck.length];
      deckIndex++;
      heroPos[move.hero] = move.dest;
      if (move.strikes) _strike(move.target, move.strikeDir);
      _bury();
      if (won || heroDown) return _report;
    }
    _attack();
    _bury();
    if (won || heroDown) return _report;
    plan();
    return _report;
  }

  void _bury() {
    final before = foes.length;
    foes.removeWhere((f) => f.hp <= 0);
    _report.kills += before - foes.length;
  }

  void _hurt(int cell) {
    final h = heroAt(cell);
    if (h >= 0) {
      heroHp[h]--;
      hpLost++;
      _report.hurt++;
      _report.hits.add(cell);
      return;
    }
    final f = foeAt(cell);
    if (f >= 0) {
      foes[f].hp--;
      _report.hits.add(cell);
    }
  }

  void _fall(int unitCell) {
    final h = heroAt(unitCell);
    if (h >= 0) {
      hpLost += heroHp[h];
      _report.hurt += heroHp[h];
      heroHp[h] = 0;
    }
    final f = foeAt(unitCell);
    if (f >= 0) foes[f].hp = 0;
  }

  /// Strikes the unit on [cell]: 1 damage (shells ignore it), then a push
  /// one square in [dir] if it still stands.
  void _strike(int cell, int dir) {
    final h = heroAt(cell);
    final f = foeAt(cell);
    if (h < 0 && f < 0) return;
    if (h >= 0 || foes[f].kind != FoeKind.shell) {
      _hurt(cell);
    } else {
      _report.hits.add(cell);
    }
    if (h >= 0 ? heroHp[h] > 0 : foes[f].hp > 0) _push(cell, dir);
  }

  /// Pushes the unit on [cell] one square in [dir]. Into a wall or the
  /// edge: 1 damage. Into another unit: 1 damage to both. Into a pit: it
  /// falls.
  void _push(int cell, int dir) {
    final to = layout.stepFrom(cell, dir);
    if (to < 0 || layout.terrain[to] == GuardTerrain.wall) {
      _hurt(cell);
    } else if (occupied(to)) {
      _hurt(cell);
      _hurt(to);
    } else if (layout.terrain[to] == GuardTerrain.pit) {
      _report.hits.add(to);
      _fall(cell);
    } else {
      final h = heroAt(cell);
      if (h >= 0) {
        heroPos[h] = to;
      } else {
        foes[foeAt(cell)].pos = to;
      }
    }
  }

  /// Every foe, in order, does the attack it showed.
  void _attack() {
    for (final foe in foes) {
      if (foe.hp <= 0) continue;
      switch (foe.kind) {
        case FoeKind.biter:
        case FoeKind.shell:
          final to = layout.stepFrom(foe.pos, foe.dir);
          if (to >= 0) _hurt(to);
        case FoeKind.spitter:
          final hit = _shotEnd(foe);
          if (hit >= 0 && occupied(hit)) _hurt(hit);
        case FoeKind.ram:
          _charge(foe);
      }
    }
  }

  /// The cell a spitter's shot stops on: the first unit or the last
  /// square before a wall or the edge; -1 if it stops right away.
  int _shotEnd(GuardFoe foe) {
    var at = foe.pos;
    while (true) {
      final next = layout.stepFrom(at, foe.dir);
      if (next < 0 || layout.terrain[next] == GuardTerrain.wall) {
        return at == foe.pos ? -1 : at;
      }
      if (occupied(next)) return next;
      at = next;
    }
  }

  void _charge(GuardFoe foe) {
    while (true) {
      final next = layout.stepFrom(foe.pos, foe.dir);
      if (next < 0 || layout.terrain[next] == GuardTerrain.wall) return;
      if (occupied(next)) {
        _strike(next, foe.dir);
        return;
      }
      foe.pos = next;
      if (layout.terrain[next] == GuardTerrain.pit) {
        foe.hp = 0;
        _report.hits.add(next);
        return;
      }
    }
  }

  /// The squares [foe] will hit if the turn ended now, for drawing.
  List<int> threatCells(GuardFoe foe) {
    switch (foe.kind) {
      case FoeKind.biter:
      case FoeKind.shell:
        final to = layout.stepFrom(foe.pos, foe.dir);
        if (to < 0 || layout.terrain[to] == GuardTerrain.wall) return [];
        return [to];
      case FoeKind.spitter:
      case FoeKind.ram:
        final cells = <int>[];
        var at = foe.pos;
        while (true) {
          final next = layout.stepFrom(at, foe.dir);
          if (next < 0 || layout.terrain[next] == GuardTerrain.wall) break;
          cells.add(next);
          if (occupied(next)) break;
          if (foe.kind == FoeKind.ram &&
              layout.terrain[next] == GuardTerrain.pit) {
            break;
          }
          at = next;
        }
        return cells;
    }
  }

  // ------------------------------------------------------------- foe aim

  int _distance(int a, int b) =>
      (layout.row(a) - layout.row(b)).abs() +
      (layout.col(a) - layout.col(b)).abs();

  bool _aligned(int a, int b) =>
      layout.row(a) == layout.row(b) || layout.col(a) == layout.col(b);

  /// The nearest standing guard; ties go to the lower guard number.
  int _nearestHero(int cell) {
    var best = -1;
    var bestDistance = 1 << 30;
    for (var i = 0; i < heroPos.length; i++) {
      if (heroHp[i] <= 0) continue;
      final d = _distance(cell, heroPos[i]);
      if (d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  /// Straight direction from [from] toward [to], along the longer axis
  /// (rows on a tie).
  int _toward(int from, int to) {
    final dr = layout.row(to) - layout.row(from);
    final dc = layout.col(to) - layout.col(from);
    if (dr != 0 && dr.abs() >= dc.abs()) return dr < 0 ? 0 : 2;
    return dc < 0 ? 3 : 1;
  }

  /// Foes move (when [move]) and pick their next attack. Biters and
  /// shells step toward the nearest guard; spitters and rams step to line
  /// up with it. Each then aims at that guard.
  void plan({bool move = true}) {
    for (final foe in foes) {
      if (foe.hp <= 0) continue;
      final hero = _nearestHero(foe.pos);
      if (hero < 0) return;
      final target = heroPos[hero];
      if (move) _approach(foe, target);
      foe.dir = _toward(foe.pos, target);
    }
  }

  void _approach(GuardFoe foe, int target) {
    final lines = foe.kind == FoeKind.spitter || foe.kind == FoeKind.ram;
    if (lines) {
      if (_aligned(foe.pos, target)) return;
      for (var d = 0; d < 4; d++) {
        final to = layout.stepFrom(foe.pos, d);
        if (free(to) && _aligned(to, target)) {
          foe.pos = to;
          return;
        }
      }
    }
    final now = _distance(foe.pos, target);
    if (now <= 1) return;
    var best = -1;
    var bestDistance = now;
    for (var d = 0; d < 4; d++) {
      final to = layout.stepFrom(foe.pos, d);
      if (!free(to)) continue;
      final distance = _distance(to, target);
      if (distance < bestDistance) {
        best = to;
        bestDistance = distance;
      }
    }
    if (best >= 0) foe.pos = best;
  }
}
