import 'dart:math';

import 'grid_guard_model.dart';

/// One Grid Guard level: the board, where everyone starts, a winning
/// [plan] the solver found and the turn limits that follow from it.
class GuardLevel {
  const GuardLevel({
    required this.level,
    required this.layout,
    required this.heroes,
    required this.foes,
    required this.plan,
    required this.turnLimit,
    this.hint,
  });

  final int level;
  final GuardLayout layout;
  final List<int> heroes;
  final List<GuardFoe> foes;

  /// Fewest turns to clear the room without taking a hit; its length is
  /// the par.
  final List<GuardMove> plan;

  /// The room must be clear after this many turns.
  final int turnLimit;

  /// A tip shown on the levels that bring in something new.
  final String? hint;

  int get par => plan.length;

  GuardState start() => GuardState.start(layout, heroes, foes);
}

/// Stars: one mistake per point of damage taken and per turn over par.
/// No mistakes: 3 stars, up to 2: 2 stars, else 1.
int guardStars({required int turns, required int par, required int hpLost}) {
  final mistakes = hpLost + max(0, turns - par);
  if (mistakes == 0) return 3;
  if (mistakes <= 2) return 2;
  return 1;
}

/// Board side: 5 at first, 6 from level 16.
int guardSizeForLevel(int level) => level < 16 ? 5 : 6;

/// Guards to command: 1, then 2 from level 10, then 3 from level 22.
int guardHeroesForLevel(int level) => level < 10
    ? 1
    : level < 22
    ? 2
    : 3;

/// The cards in the deck of [level], one new card at a time.
List<GuardCard> guardCardsForLevel(int level) => [
  GuardCard.step,
  if (level >= 2) GuardCard.stride,
  if (level >= 5) GuardCard.slant,
  if (level >= 7) GuardCard.leap,
  if (level >= 9) GuardCard.dash,
];

/// The foe kinds of [level], one new kind at a time.
List<FoeKind> guardFoeKindsForLevel(int level) => [
  FoeKind.biter,
  if (level >= 3) FoeKind.shell,
  if (level >= 4) FoeKind.spitter,
  if (level >= 6) FoeKind.ram,
];

/// The card that is new on [level], or null.
GuardCard? _newCard(int level) => switch (level) {
  2 => GuardCard.stride,
  5 => GuardCard.slant,
  7 => GuardCard.leap,
  9 => GuardCard.dash,
  _ => null,
};

/// The fixed foe line-up of the first levels.
const Map<int, List<FoeKind>> _introFoes = {
  1: [FoeKind.biter],
  2: [FoeKind.biter, FoeKind.biter],
  3: [FoeKind.shell],
  4: [FoeKind.spitter, FoeKind.biter],
  5: [FoeKind.biter, FoeKind.shell],
  6: [FoeKind.ram, FoeKind.biter],
  7: [FoeKind.ram, FoeKind.spitter],
  8: [FoeKind.shell, FoeKind.spitter, FoeKind.biter],
  9: [FoeKind.ram, FoeKind.shell, FoeKind.biter],
  10: [FoeKind.biter, FoeKind.spitter],
};

const Map<int, String> _hints = {
  1: 'Tap a card, then a lit square. Walk into the Biter to strike it.',
  2: 'Red squares get hit when your turn ends. Do not stop on one.',
  3: 'Strikes do not hurt a Shell. Push it into a pit, a wall or a foe.',
  4: 'A Spitter shoots the first thing in its line, its friends too.',
  5: 'New card: Slant moves one square diagonally.',
  6: 'A Ram charges down its line and shoves what it hits. Pits stop it.',
  7: 'New card: Leap jumps in an L, over anything.',
  9: 'New card: Dash runs until something stops it.',
  10: 'Two guards now. Tap a guard to pick who moves.',
  16: 'A bigger room.',
  22: 'Three guards. Keep every one of them standing.',
};

/// Most walls a level gets on top of its random one or two, so the board
/// always has room for everyone.
const int maxExtraWalls = 4;

/// Fewest turns a generated level should need.
int guardMinPar(int level) => level <= 2 ? 2 : min(2 + level ~/ 5, 6);

/// Searches the fewest turns that clear the room without any guard taking
/// damage. Returns the plays, or null when there is none within
/// [maxTurns] or the search visits more than [budget] positions.
List<GuardMove>? solveGuard(
  GuardState start, {
  required int maxTurns,
  int budget = 40000,
}) {
  if (start.won) return const [];
  final states = <GuardState>[start];
  final parents = <int>[-1];
  final moves = <GuardMove>[GuardMove.wait];
  final seen = <String>{start.key};
  var frontier = <int>[0];
  for (var depth = 1; depth <= maxTurns; depth++) {
    final next = <int>[];
    for (final index in frontier) {
      final state = states[index];
      for (final move in state.allMoves()) {
        final after = state.clone()..play(move);
        if (after.hpLost > 0 || after.heroDown) continue;
        if (after.won) {
          final plan = <GuardMove>[move];
          for (var at = index; parents[at] >= 0; at = parents[at]) {
            plan.add(moves[at]);
          }
          return plan.reversed.toList();
        }
        if (!seen.add(after.key)) continue;
        if (states.length >= budget) return null;
        states.add(after);
        parents.add(index);
        moves.add(move);
        next.add(states.length - 1);
      }
    }
    if (next.isEmpty) return null;
    frontier = next;
  }
  return null;
}

/// Builds [level]. The same level number always gives the same level, and
/// every level has a winning plan the solver checked.
///
/// The search is slow on high levels, so the last levels are kept: a
/// restart does not search again.
GuardLevel generateGuardLevel(int level) {
  final lvl = max(1, level);
  final cached = _cache[lvl];
  if (cached != null) return cached;
  if (_cache.length >= _cacheSize) _cache.clear();
  return _cache[lvl] = _searchGuardLevel(lvl);
}

const int _cacheSize = 8;
final Map<int, GuardLevel> _cache = {};

GuardLevel _searchGuardLevel(int lvl) {
  final minPar = guardMinPar(lvl);
  for (var attempt = 0; attempt < 300; attempt++) {
    final random = Random(lvl * 7919 + attempt * 104729);
    final low = attempt < 150 ? minPar : 1;
    final high = min(minPar + 2, 7);
    final candidate = _candidate(lvl, random);
    final plan = solveGuard(
      GuardState.start(candidate.$1, candidate.$2, candidate.$3),
      maxTurns: high,
      budget: 25000,
    );
    if (plan == null || plan.length < low) continue;
    return GuardLevel(
      level: lvl,
      layout: candidate.$1,
      heroes: candidate.$2,
      foes: candidate.$3,
      plan: plan,
      turnLimit: plan.length + (lvl <= 9 ? 3 : 2),
      hint: _hints[lvl],
    );
  }
  return _fallback(lvl);
}

/// A plain room that is always winnable: one guard below one biter.
GuardLevel _fallback(int level) {
  const size = 5;
  final layout = GuardLayout(
    size: size,
    terrain: List.filled(size * size, GuardTerrain.floor),
    deck: const [GuardCard.step],
  );
  final heroes = [4 * size + 2];
  final foes = [GuardFoe(FoeKind.biter, 1 * size + 2)];
  final plan = solveGuard(GuardState.start(layout, heroes, foes), maxTurns: 6)!;
  return GuardLevel(
    level: level,
    layout: layout,
    heroes: heroes,
    foes: foes,
    plan: plan,
    turnLimit: plan.length + 2,
  );
}

(GuardLayout, List<int>, List<GuardFoe>) _candidate(int level, Random random) {
  final size = guardSizeForLevel(level);
  final cells = size * size;
  final terrain = List.filled(cells, GuardTerrain.floor);
  final taken = <int>{};

  int pick(int fromRow, int toRow) {
    while (true) {
      final cell =
          (fromRow + random.nextInt(toRow - fromRow + 1)) * size +
          random.nextInt(size);
      if (taken.add(cell)) return cell;
    }
  }

  final heroes = [
    for (var i = 0; i < guardHeroesForLevel(level); i++)
      pick(size - 2, size - 1),
  ];

  final kinds =
      _introFoes[level] ??
      [
        for (var i = 0; i < min(2 + (level - 8) ~/ 5, size - 1); i++)
          _pickKind(guardFoeKindsForLevel(level), random),
      ];
  final foes = <GuardFoe>[
    for (final kind in kinds)
      GuardFoe(
        kind,
        pick(0, size - 3),
        hp: kind == FoeKind.biter && level >= 12 && random.nextInt(10) < 3
            ? 2
            : 1,
      ),
  ];

  if (level >= 3) {
    final walls = 1 + random.nextInt(2) + min(level ~/ 15, maxExtraWalls);
    final pits = 1 + random.nextInt(2) + level ~/ 12;
    for (var i = 0; i < walls; i++) {
      terrain[pick(0, size - 1)] = GuardTerrain.wall;
    }
    for (var i = 0; i < min(pits, 4); i++) {
      terrain[pick(0, size - 1)] = GuardTerrain.pit;
    }
  }

  final layout = GuardLayout(
    size: size,
    terrain: terrain,
    deck: _deck(level, random),
  );
  return (layout, heroes, foes);
}

FoeKind _pickKind(List<FoeKind> kinds, Random random) =>
    kinds[random.nextInt(kinds.length)];

/// A deck of 10 cards from the cards of [level]: at least two Steps, and
/// a newly added card is in the first hand.
List<GuardCard> _deck(int level, Random random) {
  final cards = guardCardsForLevel(level);
  final deck = <GuardCard>[
    GuardCard.step,
    GuardCard.step,
    for (var i = 0; i < 8; i++) cards[random.nextInt(cards.length)],
  ]..shuffle(random);
  final fresh = _newCard(level);
  if (fresh != null && !deck.take(3).contains(fresh)) deck[1] = fresh;
  return deck;
}
