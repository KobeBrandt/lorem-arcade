import 'dart:math';

import '../../arcade/level_cache.dart';
import 'town_model.dart';

/// First level with rocks.
const int rocksFrom = 3;

/// First level with Lamps.
const int lampFrom = 5;

/// First level with Parks.
const int parkFrom = 7;

/// First level with ponds.
const int waterFrom = 9;

/// First level with Markets.
const int marketFrom = 12;

/// First level with Mills.
const int millFrom = 15;

/// First level with Towers.
const int towerFrom = 18;

/// First level with glowing lots.
const int glowFrom = 22;

/// Share of the best score the beam search found that earns 1 star.
const double oneStarShare = 0.8;

/// The share for 1 star on the first levels, before the Lamps.
const double firstLevelsOneStarShare = 0.7;

/// Share of the best score found that earns 2 stars. The best score
/// itself earns 3.
const double twoStarShare = 0.9;

/// Towns the level builder keeps after each placement while it looks
/// for the best score.
const int builderBeamWidth = 48;

/// Fewest buildings of a kind on the level that brings it in.
const int _newKindCount = 3;

/// One Glow Town level: the grid, the tray and the scores for 1, 2 and
/// 3 stars.
class TownLevel {
  const TownLevel({
    required this.level,
    required this.layout,
    required this.tray,
    required this.goals,
    required this.best,
    this.hint,
  });

  final int level;
  final TownLayout layout;

  /// How many of each [TownPiece] the tray holds, by index.
  final List<int> tray;

  /// Scores for 1, 2 and 3 stars, low to high.
  final List<int> goals;

  /// The best way to build the town the level builder found; its score
  /// is the 3-star goal.
  final List<TownMove> best;

  /// A tip on the levels that bring in something new.
  final String? hint;

  /// The score that wins the level.
  int get goal => goals.first;

  TownState start() => TownState(layout, tray);
}

/// First level on the 4 by 4 grid.
const int size4From = 2;

/// First level on the 6 by 6 grid.
const int size6From = 20;

/// Grid side: 3 on level 1, 4 from level [size4From], 5 from
/// the Lamps on and 6 from level [size6From].
int townSizeForLevel(int level) => level < size4From
    ? 3
    : level < lampFrom
    ? 4
    : level < size6From
    ? 5
    : 6;

/// The building kinds of [level], one new kind at a time.
List<TownPiece> townKindsForLevel(int level) => [
  TownPiece.home,
  TownPiece.garden,
  if (level >= lampFrom) TownPiece.lamp,
  if (level >= parkFrom) TownPiece.park,
  if (level >= marketFrom) TownPiece.market,
  if (level >= millFrom) TownPiece.mill,
  if (level >= towerFrom) TownPiece.tower,
];

/// From this level on the grid gets no fuller, so there is always room
/// for a town.
const int crowdedUntil = 50;

/// Rocks on the grid of [level].
int townRocksForLevel(int level) =>
    level < rocksFrom ? 0 : 1 + (min(level, crowdedUntil) - rocksFrom) ~/ 8;

/// Pond lots on the grid of [level].
int townWaterForLevel(int level) =>
    level < waterFrom ? 0 : 2 + min(level, crowdedUntil) ~/ 12;

/// Glowing lots on the grid of [level].
int townGlowForLevel(int level) => level < glowFrom ? 0 : 2;

/// Free lots left over once the whole tray is built, so where to leave
/// a gap is a choice too.
int townSlackForLevel(int level) =>
    level < rocksFrom ? 0 : 1 + min(level, crowdedUntil) ~/ 12;

/// The tip of a level that brings in something new, else null.
String? townHintForLevel(int level) => switch (level) {
  1 => 'Homes like Homes. Gardens like Homes, so build them last.',
  rocksFrom => 'Nothing can be built on rocks.',
  lampFrom => 'A Lamp counts the buildings in the 8 lots around it.',
  parkFrom => 'A Park likes free lots next to it, so build it early.',
  waterFrom => 'Ponds: Gardens like them, and you cannot build on them.',
  marketFrom => 'A Market likes many kinds of buildings next to it.',
  millFrom => 'A Mill likes ponds and hates Homes next to it.',
  towerFrom => 'A Tower counts every building in its row and column.',
  glowFrom => 'A glowing lot doubles the points of what you build there.',
  _ => null,
};

/// Builds level [level]. The same number always gives the same level.
TownLevel generateTownLevel(int level) {
  final rng = Random(level * 7919 + 13);
  final layout = _layoutFor(level, rng);
  final buildable = [
    for (var i = 0; i < layout.cellCount; i++)
      if (layout.isBuildable(i)) i,
  ].length;
  final tray = _trayFor(level, buildable - townSlackForLevel(level), rng);
  final best = searchTown(TownState(layout, tray), width: builderBeamWidth);
  return TownLevel(
    level: level,
    layout: layout,
    tray: tray,
    goals: townGoals(best.score, level),
    best: best.moves,
    hint: townHintForLevel(level),
  );
}

/// Scores for 1, 2 and 3 stars on [level] from the [best] score found,
/// each at least one above the one before.
List<int> townGoals(int best, int level) {
  final three = max(best, 3);
  final share = level < lampFrom ? firstLevelsOneStarShare : oneStarShare;
  final two = min((three * twoStarShare).ceil(), three - 1);
  final one = min((three * share).ceil(), two - 1);
  return [one, two, three];
}

TownLayout _layoutFor(int level, Random rng) {
  final size = townSizeForLevel(level);
  final ground = List.filled(size * size, TownGround.open);
  _placePond(ground, size, townWaterForLevel(level), rng);
  _scatter(ground, townRocksForLevel(level), TownGround.rock, rng);
  _scatter(ground, townGlowForLevel(level), TownGround.glow, rng);
  return TownLayout(size: size, ground: ground);
}

/// Grows one pond of [count] lots from a random start.
void _placePond(List<TownGround> ground, int size, int count, Random rng) {
  if (count == 0) return;
  final pond = <int>[rng.nextInt(ground.length)];
  while (pond.length < count) {
    final from = pond[rng.nextInt(pond.length)];
    final layout = TownLayout(size: size, ground: ground);
    final next = layout.sideNeighbors(from);
    final cell = next[rng.nextInt(next.length)];
    if (!pond.contains(cell)) pond.add(cell);
  }
  for (final cell in pond) {
    ground[cell] = TownGround.water;
  }
}

/// Turns [count] random open lots into [kind].
void _scatter(List<TownGround> ground, int count, TownGround kind, Random rng) {
  var placed = 0;
  while (placed < count) {
    final cell = rng.nextInt(ground.length);
    if (ground[cell] != TownGround.open) continue;
    ground[cell] = kind;
    placed++;
  }
}

/// A tray of [total] buildings: about two in five Homes, the rest spread
/// over the other kinds of [level], and a few of the newest kind.
List<int> _trayFor(int level, int total, Random rng) {
  final kinds = townKindsForLevel(level);
  final tray = List.filled(TownPiece.values.length, 0);
  final newest = kinds.last;
  if (kinds.length > 2 && _isIntroLevel(level)) {
    tray[newest.index] = _newKindCount;
  }
  tray[TownPiece.home.index] = (total * 2 / 5).round();
  tray[TownPiece.garden.index] = max(1, total ~/ 6);
  var placed = tray.fold(0, (a, b) => a + b);
  final others = kinds.where((k) => k != TownPiece.home).toList();
  while (placed < total) {
    tray[others[rng.nextInt(others.length)].index]++;
    placed++;
  }
  return tray;
}

bool _isIntroLevel(int level) =>
    const {lampFrom, parkFrom, marketFrom, millFrom, towerFrom}.contains(level);

/// Built levels, shared by restarts and built ahead in the background.
final LevelCache<int, TownLevel> townLevels = LevelCache(generateTownLevel);
