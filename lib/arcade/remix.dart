/// Remix bonus levels: now and then a level borrows one twist from
/// another game, built inside the host game's own rules.
///
/// A remix level keeps its level number, counts for stars and progress
/// like any other level and is proven winnable by the tests of its game.
/// Pure Dart, so the level generators can use it.
library;

/// A remix level comes every this many levels.
const int remixEvery = 10;

/// True when [level] is a remix level of a game whose first remix level
/// is [from]: every [remixEvery]th level from there on.
bool isRemixLevel(int level, {int from = remixEvery}) =>
    level >= from && level % remixEvery == 0;
