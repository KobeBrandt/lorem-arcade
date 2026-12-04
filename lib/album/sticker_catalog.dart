import 'package:flutter/material.dart';

import '../hub/hub_game.dart';
import 'sticker_pen.dart';

part 'sticker_set_feats.dart';
part 'sticker_sets_games_1.dart';
part 'sticker_sets_games_2.dart';
part 'sticker_sets_games_3.dart';

/// What a sticker counts to unlock.
enum StickerGoal {
  /// Stars earned in the set's own game.
  setStars,

  /// Games with at least one won level.
  gamesWon,

  /// Stars from every game together.
  totalStars,

  /// Longest daily puzzle streak.
  dailyStreak,
}

/// One sticker: unlocked once [goal] reaches [target].
class StickerDef {
  const StickerDef({
    required this.id,
    required this.name,
    required this.setId,
    required this.goal,
    required this.target,
    required this.draw,
  });

  /// Saved in the seen list, so it must never change.
  final String id;
  final String name;
  final String setId;
  final StickerGoal goal;
  final int target;
  final StickerDraw draw;
}

/// A page of the album. Completing it gives a foil frame and
/// [masterTitle].
class StickerSet {
  const StickerSet({
    required this.id,
    required this.title,
    required this.masterTitle,
    required this.tint,
    required this.stickers,
    this.game,
  });

  final String id;
  final String title;
  final String masterTitle;
  final Color tint;
  final List<StickerDef> stickers;

  /// The game whose stars unlock this set, or null for the feats set.
  final HubGame? game;

  bool get isGameSet => game != null;
}

/// Stars in a game that unlock its stickers, one per sticker. Spread
/// over the first 30 levels (90 stars).
const List<int> stickerStarThresholds = [3, 9, 18, 30, 45, 60];

StickerSet _gameSet(
  HubGame game,
  String masterTitle,
  Color tint,
  List<(String, StickerDraw)> art,
) => StickerSet(
  id: game.id,
  title: game.title,
  masterTitle: masterTitle,
  tint: tint,
  game: game,
  stickers: [
    for (final (i, (name, draw)) in art.indexed)
      StickerDef(
        id: '${game.id}_$i',
        name: name,
        setId: game.id,
        goal: StickerGoal.setStars,
        target: stickerStarThresholds[i],
        draw: draw,
      ),
  ],
);

/// Every set: one per hub game (Moo Munch, the secret game, has none),
/// then the cross-game feats.
final List<StickerSet> stickerSets = [
  ..._gameSetsA,
  ..._gameSetsB,
  ..._gameSetsC,
  _featsSet,
];

/// The set with [id], or null.
StickerSet? stickerSetById(String id) {
  for (final set in stickerSets) {
    if (set.id == id) return set;
  }
  return null;
}

/// Every sticker of every set.
Iterable<StickerDef> get allStickers => stickerSets.expand((s) => s.stickers);
