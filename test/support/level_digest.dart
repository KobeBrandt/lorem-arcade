import 'package:lorem_arcade/games/arrow_out/arrow_out_generator.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_levels.dart';
import 'package:lorem_arcade/games/glow_town/town_levels.dart';

/// One number for everything a player sees of a level. Small enough steps
/// to be exact in a browser too.
int _digest(Iterable<int> values) =>
    values.fold(7, (hash, value) => (hash * 31 + value) % 0x7fffffff);

int _all(int levels, Iterable<int> Function(int level) valuesOf) =>
    _digest([for (var level = 1; level <= levels; level++) ...valuesOf(level)]);

int arrowOutDigest(int levels) => _all(levels, (level) {
  final puzzle = generateArrowOutPuzzle(level);
  return [
    puzzle.size,
    ...puzzle.stones,
    for (final b in puzzle.blocks) ...[
      b.row,
      b.col,
      b.dir.index,
      b.length,
      b.kind.index,
      b.value,
    ],
  ];
});

int digFlowDigest(int levels) => _all(levels, (number) {
  final level = buildDigFlowLevel(number);
  final run = runFlowPaths(level.grid, level.paths);
  return [
    ...level.grid.cells,
    level.budget,
    level.par,
    ...level.need,
    level.great,
    ...run.grid.cells,
  ];
});

int glowTownDigest(int levels) => _all(levels, (number) {
  final level = generateTownLevel(number);
  return [
    for (final ground in level.layout.ground) ground.index,
    ...level.tray,
    ...level.goals,
  ];
});
