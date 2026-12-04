part of 'sticker_catalog.dart';

StickerDef _feat(
  int i,
  String name,
  StickerGoal goal,
  int target,
  StickerDraw draw,
) => StickerDef(
  id: 'feats_$i',
  name: name,
  setId: 'feats',
  goal: goal,
  target: target,
  draw: draw,
);

/// The cross-game feats set, last in the album.
final StickerSet _featsSet = StickerSet(
  id: 'feats',
  title: 'Arcade Feats',
  masterTitle: 'Arcade Legend',
  tint: const Color(0xFFFFD86B),
  stickers: [
    _feat(
      0,
      'Explorer',
      StickerGoal.gamesWon,
      3,
      (d) => d
        ..circle(0.5, 0.5, 0.22, d.k)
        ..poly([0.5, 0.3, 0.56, 0.5, 0.5, 0.7, 0.44, 0.5], d.r)
        ..circle(0.5, 0.5, 0.04, d.l),
    ),
    _feat(
      1,
      'Globetrotter',
      StickerGoal.gamesWon,
      10,
      (d) => d
        ..circle(0.5, 0.5, 0.24, d.b)
        ..oval(0.44, 0.42, 0.16, 0.12, d.n)
        ..oval(0.58, 0.6, 0.14, 0.12, d.n)
        ..shine(0.42, 0.36, 0.04),
    ),
    _feat(
      2,
      'Star Jar',
      StickerGoal.totalStars,
      50,
      (d) => d
        ..rect(0.34, 0.32, 0.32, 0.44, d.l, round: 0.08)
        ..rect(0.38, 0.24, 0.24, 0.08, d.k)
        ..star(0.5, 0.56, 0.1, d.g),
    ),
    _feat(
      3,
      'Star Hoard',
      StickerGoal.totalStars,
      100,
      (d) => d
        ..star(0.38, 0.58, 0.12, d.g)
        ..star(0.62, 0.58, 0.12, d.g)
        ..star(0.5, 0.38, 0.14, d.m),
    ),
    _feat(
      4,
      'Star Mountain',
      StickerGoal.totalStars,
      250,
      (d) => d
        ..poly([0.22, 0.74, 0.5, 0.3, 0.78, 0.74], d.k)
        ..poly([0.42, 0.42, 0.5, 0.3, 0.58, 0.42], d.l)
        ..star(0.5, 0.22, 0.08, d.g),
    ),
    _feat(
      5,
      'Daily Habit',
      StickerGoal.dailyStreak,
      7,
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.42, d.l, round: 0.05)
        ..rect(0.3, 0.3, 0.4, 0.1, d.r, round: 0.03)
        ..text('7', 0.5, 0.56, 0.2, d.k),
    ),
  ],
);
