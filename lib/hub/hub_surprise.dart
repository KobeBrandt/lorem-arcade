import 'dart:math';

import 'hub_game.dart';

/// Weight of a game never played, and the most a played game can reach:
/// one point per day since it was last opened, plus one.
const int surpriseMaxWeight = 15;

/// How likely "Surprise me" is to pick a game last opened at
/// [lastPlayed]: games not played for a while weigh more, from 1
/// (played today) up to [surpriseMaxWeight] (two weeks or more, or
/// never).
int surpriseWeight(DateTime? lastPlayed, DateTime now) {
  if (lastPlayed == null) return surpriseMaxWeight;
  final days = now.difference(lastPlayed).inDays;
  return (days + 1).clamp(1, surpriseMaxWeight);
}

/// Picks a random game of [shown] for "Surprise me", weighted by
/// [surpriseWeight]. Never [previous] again, unless it is the only game
/// shown. Null when [shown] is empty.
HubGame? pickSurprise(
  List<HubGame> shown, {
  required DateTime? Function(HubGame game) lastPlayed,
  required DateTime now,
  required Random random,
  HubGame? previous,
}) {
  final pool = shown.length > 1
      ? [
          for (final game in shown)
            if (game != previous) game,
        ]
      : shown;
  if (pool.isEmpty) return null;
  final weights = [for (final g in pool) surpriseWeight(lastPlayed(g), now)];
  var roll = random.nextInt(weights.fold(0, (a, b) => a + b));
  for (var i = 0; i < pool.length; i++) {
    roll -= weights[i];
    if (roll < 0) return pool[i];
  }
  return pool.last;
}
