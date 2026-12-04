import 'package:flutter/material.dart';

import '../hub/hub_game.dart';
import 'sticker_pen.dart';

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

/// Every set: one per hub game (Moo Munch, the secret game, has none),
/// then the cross-game feats.
final List<StickerSet> stickerSets = [
  _gameSet(HubGame.colorFlow, 'Flow Master', const Color(0xFF9B7BFF), [
    (
      'Block',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.4, d.m, round: 0.08)
        ..shine(0.4, 0.4, 0.05),
    ),
    (
      'Tube',
      (d) => d
        ..rect(0.37, 0.2, 0.26, 0.62, d.k, round: 0.13)
        ..rect(0.41, 0.5, 0.18, 0.13, d.m)
        ..rect(0.41, 0.65, 0.18, 0.13, d.g),
    ),
    (
      'Stack',
      (d) => d
        ..rect(0.3, 0.58, 0.4, 0.16, d.k)
        ..rect(0.34, 0.42, 0.32, 0.16, d.m)
        ..rect(0.38, 0.26, 0.24, 0.16, d.g),
    ),
    (
      'Belt',
      (d) => d
        ..ring(0.5, 0.5, 0.24, 0.07, d.k)
        ..rect(0.42, 0.2, 0.16, 0.12, d.m)
        ..rect(0.42, 0.68, 0.16, 0.12, d.g)
        ..rect(0.2, 0.44, 0.12, 0.12, d.r),
    ),
    (
      'Rainbow',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.13, d.r, round: 0.02)
        ..rect(0.3, 0.43, 0.4, 0.14, d.g, round: 0.0)
        ..rect(0.3, 0.57, 0.4, 0.13, d.b, round: 0.02)
        ..shine(0.38, 0.36, 0.04),
    ),
    (
      'Lock',
      (d) => d
        ..arc(0.5, 0.42, 0.12, 0.5, 0.5, 0.06, d.k)
        ..rect(0.32, 0.42, 0.36, 0.3, d.m)
        ..circle(0.5, 0.55, 0.05, d.k),
    ),
  ]),
  _gameSet(HubGame.beadBelt, 'Bead Boss', const Color(0xFFFF8FB1), [
    (
      'Bead',
      (d) => d
        ..circle(0.5, 0.5, 0.2, d.m)
        ..circle(0.5, 0.5, 0.06, d.bg)
        ..shine(0.43, 0.42, 0.04),
    ),
    (
      'Bucket',
      (d) => d
        ..poly([0.3, 0.38, 0.7, 0.38, 0.64, 0.74, 0.36, 0.74], d.m)
        ..arc(0.5, 0.38, 0.2, 0.5, 0.5, 0.04, d.k),
    ),
    (
      'Bead String',
      (d) => d
        ..stroke(
          [0.2, 0.6, 0.35, 0.45, 0.5, 0.55, 0.65, 0.42, 0.8, 0.5],
          0.03,
          d.k,
        )
        ..circle(0.27, 0.53, 0.08, d.m)
        ..circle(0.5, 0.55, 0.08, d.g)
        ..circle(0.72, 0.46, 0.08, d.b),
    ),
    (
      'Belt Loop',
      (d) => d
        ..rect(0.2, 0.38, 0.6, 0.24, d.k, round: 0.12)
        ..circle(0.33, 0.5, 0.07, d.m)
        ..circle(0.5, 0.5, 0.07, d.g)
        ..circle(0.67, 0.5, 0.07, d.n),
    ),
    (
      'Scoop',
      (d) => d
        ..arc(0.5, 0.45, 0.2, 0.0, 0.5, 0.08, d.m)
        ..rect(0.66, 0.24, 0.06, 0.24, d.k)
        ..circle(0.45, 0.55, 0.06, d.g)
        ..circle(0.56, 0.53, 0.06, d.b),
    ),
    (
      'Full Bucket',
      (d) => d
        ..circle(0.4, 0.38, 0.08, d.g)
        ..circle(0.56, 0.36, 0.08, d.b)
        ..circle(0.48, 0.28, 0.08, d.n)
        ..poly([0.28, 0.42, 0.72, 0.42, 0.65, 0.76, 0.35, 0.76], d.m)
        ..star(0.5, 0.58, 0.08, d.l),
    ),
  ]),
  _gameSet(HubGame.cogClash, 'Cog Master', const Color(0xFFFFB86B), [
    ('Cog', (d) => d.cog(0.5, 0.5, 0.26, d.m)),
    (
      'Gear Pair',
      (d) => d
        ..cog(0.38, 0.42, 0.18, d.m)
        ..cog(0.64, 0.62, 0.14, d.k, teeth: 6),
    ),
    (
      'Bolt',
      (d) => d
        ..poly([
          0.55,
          0.2,
          0.32,
          0.54,
          0.48,
          0.54,
          0.42,
          0.8,
          0.68,
          0.44,
          0.52,
          0.44,
          0.6,
          0.2,
        ], d.g),
    ),
    (
      'Shield',
      (d) => d
        ..poly([
          0.5,
          0.22,
          0.74,
          0.3,
          0.7,
          0.56,
          0.5,
          0.78,
          0.3,
          0.56,
          0.26,
          0.3,
        ], d.m)
        ..cog(0.5, 0.48, 0.1, d.l, teeth: 6),
    ),
    (
      'Turret',
      (d) => d
        ..rect(0.32, 0.56, 0.36, 0.18, d.k)
        ..circle(0.5, 0.52, 0.14, d.m)
        ..rect(0.48, 0.22, 0.08, 0.3, d.k, round: 0.03),
    ),
    (
      'Big Cog',
      (d) => d
        ..cog(0.5, 0.5, 0.32, d.g, teeth: 10)
        ..star(0.5, 0.5, 0.08, d.m),
    ),
  ]),
  _gameSet(HubGame.gateDrop, 'Gate Keeper', const Color(0xFF6BE0D0), [
    (
      'Ball',
      (d) => d
        ..circle(0.5, 0.5, 0.18, d.m)
        ..shine(0.44, 0.43, 0.05),
    ),
    (
      'x2 Gate',
      (d) => d
        ..rect(0.24, 0.36, 0.52, 0.28, d.m)
        ..text('x2', 0.5, 0.5, 0.18, d.k),
    ),
    (
      'Funnel',
      (d) => d
        ..poly([
          0.24,
          0.28,
          0.76,
          0.28,
          0.56,
          0.54,
          0.56,
          0.76,
          0.44,
          0.76,
          0.44,
          0.54,
        ], d.m)
        ..circle(0.42, 0.36, 0.04, d.l)
        ..circle(0.56, 0.38, 0.04, d.l),
    ),
    (
      'Ball Rain',
      (d) => d
        ..circle(0.36, 0.32, 0.08, d.m)
        ..circle(0.6, 0.38, 0.08, d.m)
        ..circle(0.44, 0.58, 0.08, d.m)
        ..circle(0.66, 0.66, 0.08, d.m),
    ),
    (
      'Wall',
      (d) => d
        ..rect(0.24, 0.3, 0.24, 0.12, d.k, round: 0.02)
        ..rect(0.52, 0.3, 0.24, 0.12, d.k, round: 0.02)
        ..rect(0.24, 0.46, 0.12, 0.12, d.k, round: 0.02)
        ..rect(0.4, 0.46, 0.24, 0.12, d.k, round: 0.02)
        ..rect(0.68, 0.46, 0.08, 0.12, d.k, round: 0.02)
        ..circle(0.5, 0.72, 0.07, d.m),
    ),
    (
      'x10 Gate',
      (d) => d
        ..rect(0.2, 0.34, 0.6, 0.32, d.g)
        ..text('x10', 0.5, 0.5, 0.18, d.k),
    ),
  ]),
  _gameSet(HubGame.shikaku, 'Box Sage', const Color(0xFF7BB8FF), [
    (
      'Box',
      (d) => d
        ..rect(0.28, 0.36, 0.44, 0.28, d.m)
        ..text('2', 0.5, 0.5, 0.16, d.k),
    ),
    (
      'Grid',
      (d) {
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 3; j++) {
            d.rect(
              0.27 + i * 0.16,
              0.27 + j * 0.16,
              0.14,
              0.14,
              (i + j).isEven ? d.m : d.k,
            );
          }
        }
      },
    ),
    (
      'Number Four',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.4, d.m, round: 0.08)
        ..text('4', 0.5, 0.5, 0.24, d.k),
    ),
    (
      'Split',
      (d) => d
        ..rect(0.26, 0.26, 0.22, 0.48, d.m)
        ..rect(0.52, 0.26, 0.22, 0.22, d.k)
        ..rect(0.52, 0.52, 0.22, 0.22, d.g),
    ),
    (
      'Corner',
      (d) => d
        ..rect(0.26, 0.26, 0.48, 0.2, d.m)
        ..rect(0.26, 0.5, 0.2, 0.24, d.g)
        ..rect(0.5, 0.5, 0.24, 0.24, d.k),
    ),
    (
      'Perfect Fit',
      (d) => d
        ..rect(0.26, 0.26, 0.48, 0.48, d.m, round: 0.06)
        ..stroke([0.36, 0.5, 0.46, 0.6, 0.65, 0.4], 0.06, d.l),
    ),
  ]),
  _gameSet(HubGame.kings, 'Kingmaker', const Color(0xFFFFD86B), [
    (
      'Crown',
      (d) => d
        ..crown(0.5, 0.5, 0.5, d.m)
        ..circle(0.5, 0.56, 0.04, d.r),
    ),
    (
      'King',
      (d) => d
        ..crown(0.5, 0.32, 0.24, d.m)
        ..circle(0.5, 0.48, 0.1, d.k)
        ..poly([0.36, 0.76, 0.42, 0.56, 0.58, 0.56, 0.64, 0.76], d.k),
    ),
    (
      'Color Row',
      (d) => d
        ..rect(0.2, 0.42, 0.18, 0.18, d.r)
        ..rect(0.41, 0.42, 0.18, 0.18, d.b)
        ..rect(0.62, 0.42, 0.18, 0.18, d.n)
        ..crown(0.5, 0.51, 0.12, d.m),
    ),
    (
      'Royal Gem',
      (d) => d
        ..poly([0.5, 0.24, 0.72, 0.44, 0.5, 0.76, 0.28, 0.44], d.b)
        ..poly([0.5, 0.24, 0.6, 0.44, 0.5, 0.76, 0.4, 0.44], d.l),
    ),
    (
      'Throne',
      (d) => d
        ..rect(0.34, 0.22, 0.32, 0.36, d.r, round: 0.06)
        ..rect(0.3, 0.52, 0.4, 0.12, d.m)
        ..rect(0.32, 0.64, 0.06, 0.14, d.k)
        ..rect(0.62, 0.64, 0.06, 0.14, d.k),
    ),
    (
      'Star Crown',
      (d) => d
        ..crown(0.5, 0.56, 0.5, d.m)
        ..star(0.5, 0.3, 0.1, d.g),
    ),
  ]),
  _gameSet(HubGame.douse, 'Fire Chief', const Color(0xFF4FB4FF), [
    (
      'Drop',
      (d) => d
        ..drop(0.5, 0.5, 0.36, d.m)
        ..shine(0.44, 0.52, 0.04),
    ),
    ('Spark', (d) => d.flame(0.5, 0.48, 0.36, d.r, d.g)),
    (
      'Wave',
      (d) => d
        ..stroke(
          [
            0.2,
            0.46,
            0.3,
            0.38,
            0.4,
            0.46,
            0.5,
            0.38,
            0.6,
            0.46,
            0.7,
            0.38,
            0.8,
            0.46,
          ],
          0.06,
          d.m,
        )
        ..stroke(
          [
            0.2,
            0.62,
            0.3,
            0.54,
            0.4,
            0.62,
            0.5,
            0.54,
            0.6,
            0.62,
            0.7,
            0.54,
            0.8,
            0.62,
          ],
          0.06,
          d.k,
        ),
    ),
    (
      'Bucket',
      (d) => d
        ..poly([0.3, 0.36, 0.7, 0.36, 0.64, 0.74, 0.36, 0.74], d.r)
        ..oval(0.5, 0.36, 0.4, 0.1, d.m),
    ),
    (
      'Rain Cloud',
      (d) => d
        ..circle(0.4, 0.42, 0.12, d.k)
        ..circle(0.56, 0.38, 0.15, d.k)
        ..rect(0.3, 0.42, 0.4, 0.12, d.k, round: 0.06)
        ..drop(0.38, 0.68, 0.1, d.m)
        ..drop(0.52, 0.72, 0.1, d.m)
        ..drop(0.64, 0.66, 0.1, d.m),
    ),
    (
      'Doused',
      (d) => d
        ..flame(0.5, 0.56, 0.3, d.k, d.bg)
        ..drop(0.5, 0.32, 0.2, d.m),
    ),
  ]),
  _gameSet(HubGame.loopTurn, 'Loop Wizard', const Color(0xFF7BE0A0), [
    (
      'Curve',
      (d) => d
        ..rect(0.28, 0.28, 0.44, 0.44, d.k, round: 0.06)
        ..arc(0.72, 0.72, 0.22, 0.5, 0.25, 0.07, d.m),
    ),
    (
      'Straight',
      (d) => d
        ..rect(0.28, 0.28, 0.44, 0.44, d.k, round: 0.06)
        ..stroke([0.5, 0.28, 0.5, 0.72], 0.07, d.m),
    ),
    (
      'Cross',
      (d) => d
        ..rect(0.28, 0.28, 0.44, 0.44, d.k, round: 0.06)
        ..stroke([0.5, 0.28, 0.5, 0.72], 0.07, d.m)
        ..stroke([0.28, 0.5, 0.72, 0.5], 0.07, d.m),
    ),
    (
      'Tee',
      (d) => d
        ..rect(0.28, 0.28, 0.44, 0.44, d.k, round: 0.06)
        ..stroke([0.28, 0.5, 0.72, 0.5], 0.07, d.m)
        ..stroke([0.5, 0.5, 0.5, 0.72], 0.07, d.m),
    ),
    (
      'Loop',
      (d) => d
        ..ring(0.5, 0.5, 0.2, 0.08, d.m)
        ..circle(0.5, 0.3, 0.05, d.g),
    ),
    (
      'Knot',
      (d) => d
        ..ring(0.42, 0.5, 0.14, 0.07, d.m)
        ..ring(0.58, 0.5, 0.14, 0.07, d.g),
    ),
  ]),
  _gameSet(HubGame.icePush, 'Ice Pro', const Color(0xFF9EE7FF), [
    (
      'Crate',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.4, d.x(const Color(0xFFC08850)), round: 0.03)
        ..stroke([0.32, 0.32, 0.68, 0.68], 0.04, d.k)
        ..stroke([0.68, 0.32, 0.32, 0.68], 0.04, d.k),
    ),
    (
      'Ice Cube',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.4, d.m, round: 0.08)
        ..shine(0.4, 0.4, 0.06)
        ..shine(0.5, 0.36, 0.03),
    ),
    (
      'Goal Ring',
      (d) => d
        ..ring(0.5, 0.5, 0.2, 0.06, d.n)
        ..circle(0.5, 0.5, 0.06, d.n),
    ),
    (
      'Snowflake',
      (d) => d
        ..stroke([0.5, 0.24, 0.5, 0.76], 0.05, d.m)
        ..stroke([0.27, 0.37, 0.73, 0.63], 0.05, d.m)
        ..stroke([0.27, 0.63, 0.73, 0.37], 0.05, d.m)
        ..circle(0.5, 0.5, 0.06, d.l),
    ),
    (
      'Slide',
      (d) => d
        ..stroke([0.22, 0.5, 0.48, 0.5], 0.04, d.m)
        ..stroke([0.26, 0.4, 0.44, 0.4], 0.03, d.m)
        ..stroke([0.26, 0.6, 0.44, 0.6], 0.03, d.m)
        ..rect(0.5, 0.36, 0.28, 0.28, d.x(const Color(0xFFC08850))),
    ),
    (
      'On Target',
      (d) => d
        ..ring(0.5, 0.5, 0.26, 0.05, d.n)
        ..rect(0.34, 0.34, 0.32, 0.32, d.x(const Color(0xFFC08850)))
        ..star(0.5, 0.5, 0.09, d.g),
    ),
  ]),
  _gameSet(HubGame.railLay, 'Rail Baron', const Color(0xFFC9A27B), [
    (
      'Rail',
      (d) {
        for (var i = 0; i < 4; i++) {
          d.rect(0.3, 0.26 + i * 0.13, 0.4, 0.06, d.m, round: 0.02);
        }
        d
          ..stroke([0.38, 0.22, 0.38, 0.78], 0.04, d.k)
          ..stroke([0.62, 0.22, 0.62, 0.78], 0.04, d.k);
      },
    ),
    (
      'Station',
      (d) => d
        ..poly([0.26, 0.44, 0.5, 0.26, 0.74, 0.44], d.r)
        ..rect(0.3, 0.44, 0.4, 0.3, d.m)
        ..rect(0.44, 0.56, 0.12, 0.18, d.k),
    ),
    (
      'Train',
      (d) => d
        ..rect(0.26, 0.36, 0.48, 0.3, d.r, round: 0.06)
        ..rect(0.34, 0.42, 0.14, 0.1, d.l)
        ..rect(0.54, 0.42, 0.14, 0.1, d.l)
        ..circle(0.36, 0.7, 0.06, d.k)
        ..circle(0.64, 0.7, 0.06, d.k),
    ),
    (
      'Bend',
      (d) => d
        ..arc(0.74, 0.74, 0.32, 0.5, 0.25, 0.04, d.k)
        ..arc(0.74, 0.74, 0.2, 0.5, 0.25, 0.04, d.k)
        ..arc(0.74, 0.74, 0.26, 0.52, 0.21, 0.09, d.m),
    ),
    (
      'Signal',
      (d) => d
        ..rect(0.47, 0.42, 0.06, 0.38, d.k)
        ..rect(0.38, 0.2, 0.24, 0.3, d.k, round: 0.08)
        ..circle(0.5, 0.29, 0.05, d.r)
        ..circle(0.5, 0.41, 0.05, d.n),
    ),
    (
      'Golden Spike',
      (d) => d
        ..rect(0.28, 0.6, 0.44, 0.08, d.m)
        ..poly([0.44, 0.22, 0.56, 0.22, 0.56, 0.5, 0.5, 0.62, 0.44, 0.5], d.g),
    ),
  ]),
  _gameSet(HubGame.isleLink, 'Bridge Builder', const Color(0xFF5ED6C0), [
    (
      'Island',
      (d) => d
        ..circle(0.5, 0.5, 0.2, d.m)
        ..text('3', 0.5, 0.5, 0.2, d.k),
    ),
    (
      'Bridge',
      (d) => d
        ..circle(0.28, 0.5, 0.1, d.m)
        ..circle(0.72, 0.5, 0.1, d.m)
        ..stroke([0.38, 0.46, 0.62, 0.46], 0.03, d.k)
        ..stroke([0.38, 0.54, 0.62, 0.54], 0.03, d.k),
    ),
    (
      'Palm',
      (d) => d
        ..oval(0.5, 0.72, 0.44, 0.12, d.g)
        ..stroke(
          [0.5, 0.7, 0.52, 0.5, 0.5, 0.36],
          0.04,
          d.x(const Color(0xFF9B6B40)),
        )
        ..oval(0.38, 0.36, 0.22, 0.08, d.n)
        ..oval(0.62, 0.36, 0.22, 0.08, d.n)
        ..oval(0.5, 0.3, 0.1, 0.18, d.n),
    ),
    (
      'Boat',
      (d) => d
        ..poly([0.26, 0.58, 0.74, 0.58, 0.64, 0.72, 0.36, 0.72], d.r)
        ..poly([0.5, 0.24, 0.5, 0.54, 0.7, 0.54], d.l)
        ..stroke([0.5, 0.22, 0.5, 0.58], 0.03, d.k),
    ),
    (
      'Lighthouse',
      (d) => d
        ..poly([0.42, 0.34, 0.58, 0.34, 0.64, 0.76, 0.36, 0.76], d.l)
        ..rect(0.38, 0.48, 0.24, 0.08, d.r, round: 0)
        ..rect(0.37, 0.64, 0.26, 0.08, d.r, round: 0)
        ..rect(0.42, 0.24, 0.16, 0.1, d.g),
    ),
    (
      'Archipelago',
      (d) => d
        ..circle(0.32, 0.36, 0.08, d.m)
        ..circle(0.68, 0.36, 0.08, d.m)
        ..circle(0.5, 0.68, 0.08, d.m)
        ..stroke([0.4, 0.36, 0.6, 0.36], 0.03, d.k)
        ..stroke([0.36, 0.43, 0.46, 0.61], 0.03, d.k)
        ..stroke([0.64, 0.43, 0.54, 0.61], 0.03, d.k),
    ),
  ]),
  _gameSet(HubGame.arrowOut, 'Arrow Ace', const Color(0xFFFF9E5E), [
    (
      'Arrow',
      (d) => d
        ..rect(0.24, 0.44, 0.32, 0.12, d.m, round: 0.02)
        ..poly([0.54, 0.32, 0.78, 0.5, 0.54, 0.68], d.m),
    ),
    (
      'Arrow Block',
      (d) => d
        ..rect(0.28, 0.28, 0.44, 0.44, d.m, round: 0.08)
        ..poly([0.4, 0.62, 0.5, 0.36, 0.6, 0.62], d.l),
    ),
    ('Heart', (d) => d.heart(0.5, 0.5, 0.42, d.r)),
    (
      'Two Way',
      (d) => d
        ..poly([0.22, 0.5, 0.36, 0.36, 0.36, 0.64], d.m)
        ..poly([0.78, 0.5, 0.64, 0.36, 0.64, 0.64], d.m)
        ..rect(0.34, 0.45, 0.32, 0.1, d.m, round: 0.02),
    ),
    (
      'Exit',
      (d) => d
        ..rect(0.28, 0.24, 0.3, 0.52, d.k, round: 0.03)
        ..rect(0.42, 0.4, 0.3, 0.1, d.m, round: 0.02)
        ..poly([0.68, 0.34, 0.8, 0.45, 0.68, 0.56], d.m),
    ),
    (
      'Clean Board',
      (d) => d
        ..rect(0.26, 0.26, 0.48, 0.48, d.k, round: 0.06)
        ..star(0.5, 0.5, 0.16, d.g),
    ),
  ]),
  _gameSet(HubGame.bankShot, 'Trick Shot', const Color(0xFFE38BFF), [
    (
      'Ball',
      (d) => d
        ..circle(0.5, 0.5, 0.16, d.l)
        ..ring(0.5, 0.5, 0.16, 0.03, d.k),
    ),
    (
      'Orb',
      (d) => d
        ..circle(0.5, 0.5, 0.2, d.m)
        ..shine(0.43, 0.42, 0.06),
    ),
    (
      'Ricochet',
      (d) => d
        ..stroke([0.24, 0.3, 0.5, 0.72, 0.76, 0.3], 0.04, d.m)
        ..rect(0.22, 0.74, 0.56, 0.05, d.k, round: 0.02)
        ..circle(0.76, 0.3, 0.06, d.l),
    ),
    (
      'Bumper',
      (d) => d
        ..circle(0.5, 0.5, 0.22, d.r)
        ..circle(0.5, 0.5, 0.14, d.g)
        ..circle(0.5, 0.5, 0.06, d.r),
    ),
    (
      'Portal',
      (d) => d
        ..oval(0.5, 0.5, 0.36, 0.48, d.m)
        ..oval(0.5, 0.5, 0.24, 0.34, d.k)
        ..oval(0.5, 0.5, 0.12, 0.2, d.b),
    ),
    (
      'Bullseye',
      (d) => d
        ..circle(0.5, 0.5, 0.26, d.r)
        ..circle(0.5, 0.5, 0.18, d.l)
        ..circle(0.5, 0.5, 0.1, d.r)
        ..star(0.5, 0.5, 0.05, d.g),
    ),
  ]),
  _gameSet(HubGame.diceForge, 'Dice Smith', const Color(0xFFFF7B7B), [
    ('One', (d) => d.dice(0.5, 0.5, 0.4, 1, d.l, d.m)),
    ('Three', (d) => d.dice(0.5, 0.5, 0.4, 3, d.l, d.k)),
    (
      'Anvil',
      (d) => d
        ..poly([0.24, 0.36, 0.76, 0.36, 0.66, 0.5, 0.34, 0.5], d.k)
        ..rect(0.42, 0.5, 0.16, 0.14, d.k, round: 0)
        ..rect(0.32, 0.64, 0.36, 0.08, d.k)
        ..star(0.66, 0.28, 0.06, d.g),
    ),
    ('Five', (d) => d.dice(0.5, 0.5, 0.4, 5, d.m, d.l)),
    (
      'Forge Fire',
      (d) => d
        ..flame(0.5, 0.44, 0.3, d.r, d.g)
        ..rect(0.3, 0.64, 0.4, 0.12, d.k),
    ),
    (
      'Double Six',
      (d) => d
        ..dice(0.38, 0.42, 0.28, 6, d.l, d.k)
        ..dice(0.62, 0.6, 0.28, 6, d.m, d.l),
    ),
  ]),
  _gameSet(HubGame.gridGuard, 'Grid Champion', const Color(0xFF8C9EFF), [
    (
      'Shield',
      (d) => d
        ..poly([
          0.5,
          0.22,
          0.74,
          0.3,
          0.7,
          0.56,
          0.5,
          0.78,
          0.3,
          0.56,
          0.26,
          0.3,
        ], d.m)
        ..poly([0.5, 0.3, 0.66, 0.36, 0.62, 0.54, 0.5, 0.68], d.l),
    ),
    (
      'Move Card',
      (d) => d
        ..rect(0.34, 0.24, 0.32, 0.52, d.l, round: 0.05)
        ..poly([0.42, 0.56, 0.5, 0.38, 0.58, 0.56], d.m),
    ),
    (
      'Red Square',
      (d) => d
        ..rect(0.3, 0.3, 0.4, 0.4, d.r, round: 0.04)
        ..text('!', 0.5, 0.5, 0.26, d.l),
    ),
    (
      'Sword',
      (d) => d
        ..poly([0.48, 0.2, 0.52, 0.2, 0.55, 0.6, 0.45, 0.6], d.l)
        ..rect(0.36, 0.6, 0.28, 0.06, d.g)
        ..rect(0.47, 0.66, 0.06, 0.14, d.k),
    ),
    (
      'Footsteps',
      (d) => d
        ..oval(0.4, 0.6, 0.12, 0.2, d.m)
        ..oval(0.6, 0.4, 0.12, 0.2, d.m)
        ..circle(0.4, 0.46, 0.03, d.m)
        ..circle(0.6, 0.26, 0.03, d.m),
    ),
    (
      'Clear Room',
      (d) => d
        ..rect(0.32, 0.22, 0.36, 0.56, d.k, round: 0.04)
        ..rect(0.38, 0.28, 0.24, 0.5, d.m, round: 0.02)
        ..circle(0.56, 0.52, 0.03, d.g),
    ),
  ]),
  _gameSet(HubGame.powerClimb, 'Top Climber', const Color(0xFFB0E05E), [
    (
      'Blob',
      (d) => d
        ..circle(0.5, 0.52, 0.2, d.m)
        ..circle(0.44, 0.48, 0.03, d.k)
        ..circle(0.56, 0.48, 0.03, d.k)
        ..text('5', 0.5, 0.6, 0.1, d.k),
    ),
    (
      'Tower',
      (d) => d
        ..rect(0.38, 0.24, 0.24, 0.54, d.k, round: 0.03)
        ..rect(0.42, 0.3, 0.16, 0.1, d.m)
        ..rect(0.42, 0.46, 0.16, 0.1, d.m)
        ..rect(0.42, 0.62, 0.16, 0.1, d.m),
    ),
    (
      'Grow',
      (d) => d
        ..circle(0.32, 0.6, 0.08, d.m)
        ..circle(0.62, 0.5, 0.16, d.m)
        ..stroke([0.42, 0.56, 0.46, 0.53], 0.04, d.k),
    ),
    (
      'Up',
      (d) => d
        ..poly([
          0.5,
          0.2,
          0.74,
          0.48,
          0.58,
          0.48,
          0.58,
          0.78,
          0.42,
          0.78,
          0.42,
          0.48,
          0.26,
          0.48,
        ], d.m),
    ),
    (
      'Flag',
      (d) => d
        ..rect(0.36, 0.22, 0.04, 0.56, d.k, round: 0.01)
        ..poly([0.4, 0.24, 0.7, 0.34, 0.4, 0.46], d.r),
    ),
    (
      'Top Crown',
      (d) => d
        ..circle(0.5, 0.6, 0.18, d.m)
        ..crown(0.5, 0.34, 0.24, d.g),
    ),
  ]),
  _gameSet(HubGame.pinDrop, 'Gold Digger', const Color(0xFFFFC94F), [
    (
      'Pin',
      (d) => d
        ..rect(0.24, 0.47, 0.46, 0.06, d.k, round: 0.03)
        ..circle(0.72, 0.5, 0.07, d.r),
    ),
    (
      'Coin',
      (d) => d
        ..circle(0.5, 0.5, 0.2, d.g)
        ..ring(0.5, 0.5, 0.14, 0.03, d.m)
        ..shine(0.44, 0.42, 0.04),
    ),
    (
      'Cart',
      (d) => d
        ..poly([0.24, 0.4, 0.76, 0.4, 0.7, 0.64, 0.3, 0.64], d.k)
        ..circle(0.38, 0.68, 0.06, d.m)
        ..circle(0.62, 0.68, 0.06, d.m)
        ..circle(0.44, 0.36, 0.06, d.g)
        ..circle(0.56, 0.36, 0.06, d.g),
    ),
    (
      'Gem',
      (d) => d
        ..poly([0.34, 0.38, 0.66, 0.38, 0.74, 0.46, 0.5, 0.74, 0.26, 0.46], d.b)
        ..poly([0.42, 0.38, 0.58, 0.38, 0.5, 0.74], d.l),
    ),
    (
      'Lava',
      (d) => d
        ..drop(0.5, 0.48, 0.34, d.r)
        ..circle(0.5, 0.56, 0.06, d.g),
    ),
    (
      'Gold Pile',
      (d) => d
        ..circle(0.36, 0.62, 0.1, d.g)
        ..circle(0.56, 0.64, 0.1, d.g)
        ..circle(0.46, 0.46, 0.1, d.g)
        ..circle(0.64, 0.46, 0.08, d.m)
        ..star(0.46, 0.46, 0.05, d.l),
    ),
  ]),
  _gameSet(HubGame.beamBend, 'Light Bender', const Color(0xFFFF6BD5), [
    (
      'Mirror',
      (d) => d
        ..stroke([0.32, 0.68, 0.68, 0.32], 0.08, d.b)
        ..stroke([0.32, 0.68, 0.68, 0.32], 0.03, d.l),
    ),
    (
      'Laser',
      (d) => d
        ..rect(0.2, 0.42, 0.18, 0.16, d.k)
        ..stroke([0.38, 0.5, 0.8, 0.5], 0.04, d.m),
    ),
    (
      'Bend',
      (d) => d
        ..stroke([0.2, 0.62, 0.5, 0.62, 0.5, 0.24], 0.04, d.m)
        ..stroke([0.42, 0.7, 0.58, 0.54], 0.06, d.b),
    ),
    (
      'Prism',
      (d) => d
        ..poly([0.5, 0.26, 0.72, 0.68, 0.28, 0.68], d.l)
        ..stroke([0.6, 0.5, 0.8, 0.42], 0.03, d.r)
        ..stroke([0.6, 0.52, 0.8, 0.52], 0.03, d.g)
        ..stroke([0.6, 0.54, 0.8, 0.62], 0.03, d.b),
    ),
    (
      'Target',
      (d) => d
        ..ring(0.5, 0.5, 0.2, 0.05, d.m)
        ..circle(0.5, 0.5, 0.08, d.m),
    ),
    (
      'Lamp',
      (d) => d
        ..circle(0.5, 0.42, 0.16, d.g)
        ..rect(0.42, 0.56, 0.16, 0.12, d.k)
        ..stroke([0.5, 0.18, 0.5, 0.22], 0.03, d.g)
        ..stroke([0.26, 0.42, 0.3, 0.42], 0.03, d.g)
        ..stroke([0.7, 0.42, 0.74, 0.42], 0.03, d.g),
    ),
  ]),
  _gameSet(HubGame.inkRamp, 'Ink Artist', const Color(0xFF5E7BFF), [
    (
      'Ink Drop',
      (d) => d
        ..drop(0.5, 0.5, 0.36, d.m)
        ..shine(0.44, 0.52, 0.04),
    ),
    (
      'Pen Nib',
      (d) => d
        ..poly([0.42, 0.22, 0.58, 0.22, 0.62, 0.52, 0.5, 0.78, 0.38, 0.52], d.k)
        ..circle(0.5, 0.5, 0.04, d.bg)
        ..stroke([0.5, 0.54, 0.5, 0.76], 0.02, d.bg),
    ),
    (
      'Ramp',
      (d) => d
        ..stroke([0.22, 0.34, 0.5, 0.58, 0.78, 0.66], 0.06, d.m)
        ..circle(0.3, 0.28, 0.06, d.r),
    ),
    (
      'Cup',
      (d) => d
        ..poly([0.32, 0.4, 0.68, 0.4, 0.62, 0.74, 0.38, 0.74], d.l)
        ..arc(0.68, 0.56, 0.08, 0.75, 0.5, 0.03, d.l)
        ..circle(0.5, 0.3, 0.07, d.r),
    ),
    (
      'Spike',
      (d) => d
        ..poly([
          0.24,
          0.7,
          0.34,
          0.42,
          0.44,
          0.7,
          0.54,
          0.42,
          0.64,
          0.7,
          0.74,
          0.42,
          0.76,
          0.7,
        ], d.k),
    ),
    (
      'Hole in One',
      (d) => d
        ..poly([0.32, 0.38, 0.68, 0.38, 0.62, 0.72, 0.38, 0.72], d.l)
        ..circle(0.5, 0.48, 0.07, d.r)
        ..star(0.66, 0.28, 0.07, d.g)
        ..star(0.34, 0.28, 0.05, d.g),
    ),
  ]),
  _gameSet(HubGame.totterTower, 'Tower Tamer', const Color(0xFFFFA36B), [
    (
      'Block',
      (d) => d
        ..rect(0.32, 0.36, 0.36, 0.28, d.m, round: 0.03)
        ..shine(0.38, 0.42, 0.03),
    ),
    (
      'Plank',
      (d) => d
        ..rect(0.2, 0.46, 0.6, 0.08, d.m, round: 0.02)
        ..poly([0.42, 0.7, 0.5, 0.54, 0.58, 0.7], d.k),
    ),
    (
      'Stack',
      (d) => d
        ..rect(0.3, 0.62, 0.4, 0.12, d.m)
        ..rect(0.36, 0.48, 0.3, 0.12, d.k)
        ..rect(0.34, 0.34, 0.3, 0.12, d.m)
        ..rect(0.4, 0.22, 0.18, 0.1, d.g),
    ),
    (
      'Wobble',
      (d) => d
        ..poly([0.34, 0.34, 0.62, 0.28, 0.68, 0.6, 0.4, 0.66], d.m)
        ..arc(0.5, 0.48, 0.3, 0.55, 0.15, 0.03, d.k)
        ..arc(0.5, 0.48, 0.3, 0.05, 0.15, 0.03, d.k),
    ),
    (
      'Goal Line',
      (d) => d
        ..stroke([0.2, 0.32, 0.8, 0.32], 0.03, d.n)
        ..rect(0.38, 0.36, 0.24, 0.4, d.m),
    ),
    (
      'Sky High',
      (d) => d
        ..rect(0.42, 0.42, 0.16, 0.36, d.m)
        ..rect(0.38, 0.32, 0.24, 0.1, d.k)
        ..star(0.5, 0.22, 0.08, d.g),
    ),
  ]),
  _gameSet(HubGame.tileTray, 'Tray Tidier', const Color(0xFF4FD6A0), [
    (
      'Tile',
      (d) => d
        ..rect(0.32, 0.28, 0.36, 0.44, d.l, round: 0.06)
        ..star(0.5, 0.5, 0.1, d.m),
    ),
    (
      'Pile',
      (d) => d
        ..rect(0.24, 0.36, 0.3, 0.36, d.k, round: 0.05)
        ..rect(0.46, 0.36, 0.3, 0.36, d.k, round: 0.05)
        ..rect(0.35, 0.24, 0.3, 0.36, d.l, round: 0.05)
        ..circle(0.5, 0.42, 0.07, d.r),
    ),
    (
      'Tray',
      (d) => d
        ..rect(0.2, 0.52, 0.6, 0.18, d.k, round: 0.05)
        ..rect(0.25, 0.4, 0.15, 0.22, d.l, round: 0.03)
        ..rect(0.43, 0.4, 0.15, 0.22, d.l, round: 0.03)
        ..circle(0.325, 0.51, 0.04, d.m)
        ..circle(0.505, 0.51, 0.04, d.m),
    ),
    (
      'Triple',
      (d) => d
        ..rect(0.2, 0.38, 0.18, 0.24, d.l, round: 0.03)
        ..rect(0.41, 0.38, 0.18, 0.24, d.l, round: 0.03)
        ..rect(0.62, 0.38, 0.18, 0.24, d.l, round: 0.03)
        ..heart(0.29, 0.5, 0.1, d.r)
        ..heart(0.5, 0.5, 0.1, d.r)
        ..heart(0.71, 0.5, 0.1, d.r),
    ),
    (
      'Leaf Tile',
      (d) => d
        ..rect(0.32, 0.28, 0.36, 0.44, d.l, round: 0.06)
        ..oval(0.5, 0.5, 0.14, 0.26, d.n)
        ..stroke([0.5, 0.4, 0.5, 0.62], 0.02, d.k),
    ),
    (
      'Clear Tray',
      (d) => d
        ..rect(0.2, 0.52, 0.6, 0.18, d.m, round: 0.05)
        ..star(0.5, 0.34, 0.12, d.g),
    ),
  ]),
  _gameSet(HubGame.digFlow, 'Tunnel Digger', const Color(0xFFD9A35E), [
    (
      'Sand',
      (d) => d
        ..oval(0.5, 0.6, 0.56, 0.3, d.m)
        ..circle(0.4, 0.58, 0.02, d.k)
        ..circle(0.55, 0.54, 0.02, d.k)
        ..circle(0.62, 0.64, 0.02, d.k),
    ),
    (
      'Shovel',
      (d) => d
        ..rect(0.47, 0.2, 0.06, 0.34, d.k, round: 0.02)
        ..rect(0.42, 0.18, 0.16, 0.05, d.k, round: 0.02)
        ..poly([0.38, 0.52, 0.62, 0.52, 0.6, 0.72, 0.5, 0.8, 0.4, 0.72], d.l),
    ),
    (
      'Tunnel',
      (d) => d
        ..rect(0.24, 0.24, 0.52, 0.52, d.m, round: 0.06)
        ..stroke([0.32, 0.3, 0.32, 0.52, 0.66, 0.52, 0.66, 0.72], 0.08, d.bg),
    ),
    (
      'Sprout',
      (d) => d
        ..stroke([0.5, 0.72, 0.5, 0.44], 0.04, d.n)
        ..oval(0.4, 0.42, 0.18, 0.1, d.n)
        ..oval(0.6, 0.38, 0.18, 0.1, d.n)
        ..rect(0.36, 0.68, 0.28, 0.1, d.m),
    ),
    (
      'Trickle',
      (d) => d
        ..drop(0.42, 0.4, 0.2, d.b)
        ..drop(0.58, 0.6, 0.16, d.b)
        ..shine(0.4, 0.42, 0.03),
    ),
    (
      'Bloom',
      (d) => d
        ..stroke([0.5, 0.76, 0.5, 0.5], 0.04, d.n)
        ..circle(0.5, 0.32, 0.07, d.r)
        ..circle(0.5, 0.48, 0.07, d.r)
        ..circle(0.42, 0.4, 0.07, d.r)
        ..circle(0.58, 0.4, 0.07, d.r)
        ..circle(0.5, 0.4, 0.06, d.g),
    ),
  ]),
  _gameSet(HubGame.mergeMuster, 'Warlord', const Color(0xFFFF7BA8), [
    (
      'Recruit',
      (d) => d
        ..circle(0.5, 0.54, 0.16, d.l)
        ..arc(0.5, 0.48, 0.18, 0.5, 0.5, 0.1, d.m)
        ..circle(0.45, 0.56, 0.025, d.k)
        ..circle(0.55, 0.56, 0.025, d.k),
    ),
    (
      'Merge',
      (d) => d
        ..circle(0.3, 0.5, 0.1, d.m)
        ..circle(0.7, 0.5, 0.1, d.m)
        ..stroke([0.5, 0.42, 0.5, 0.58], 0.04, d.k)
        ..stroke([0.42, 0.5, 0.58, 0.5], 0.04, d.k),
    ),
    (
      'Shield',
      (d) => d
        ..circle(0.5, 0.5, 0.24, d.m)
        ..circle(0.5, 0.5, 0.16, d.l)
        ..star(0.5, 0.5, 0.09, d.m),
    ),
    (
      'Banner',
      (d) => d
        ..rect(0.34, 0.2, 0.04, 0.58, d.k, round: 0.01)
        ..poly([0.38, 0.24, 0.7, 0.24, 0.62, 0.36, 0.7, 0.48, 0.38, 0.48], d.m),
    ),
    (
      'Army',
      (d) => d
        ..circle(0.32, 0.56, 0.1, d.m)
        ..circle(0.68, 0.56, 0.1, d.m)
        ..circle(0.5, 0.48, 0.12, d.l)
        ..arc(0.5, 0.45, 0.13, 0.5, 0.5, 0.06, d.m),
    ),
    (
      'General',
      (d) => d
        ..circle(0.5, 0.56, 0.16, d.l)
        ..arc(0.5, 0.5, 0.18, 0.5, 0.5, 0.1, d.k)
        ..star(0.5, 0.34, 0.07, d.g),
    ),
  ]),
  _gameSet(HubGame.boltOut, 'Bolt Boss', const Color(0xFF9AB0C8), [
    (
      'Bolt',
      (d) => d
        ..poly([
          0.5,
          0.26,
          0.71,
          0.38,
          0.71,
          0.62,
          0.5,
          0.74,
          0.29,
          0.62,
          0.29,
          0.38,
        ], d.k)
        ..stroke([0.4, 0.5, 0.6, 0.5], 0.05, d.l),
    ),
    (
      'Screw',
      (d) => d
        ..circle(0.5, 0.32, 0.12, d.m)
        ..stroke([0.44, 0.32, 0.56, 0.32], 0.03, d.k)
        ..rect(0.46, 0.42, 0.08, 0.32, d.k, round: 0.02)
        ..stroke([0.44, 0.5, 0.56, 0.54], 0.02, d.l)
        ..stroke([0.44, 0.6, 0.56, 0.64], 0.02, d.l),
    ),
    (
      'Toolbox',
      (d) => d
        ..arc(0.5, 0.42, 0.1, 0.5, 0.5, 0.04, d.k)
        ..rect(0.26, 0.42, 0.48, 0.32, d.r, round: 0.04)
        ..rect(0.26, 0.52, 0.48, 0.04, d.k, round: 0),
    ),
    (
      'Plate',
      (d) => d
        ..rect(0.24, 0.32, 0.52, 0.36, d.m, round: 0.05)
        ..circle(0.32, 0.4, 0.035, d.k)
        ..circle(0.68, 0.4, 0.035, d.k)
        ..circle(0.32, 0.6, 0.035, d.k)
        ..circle(0.68, 0.6, 0.035, d.k),
    ),
    (
      'Wrench',
      (d) => d
        ..stroke([0.32, 0.68, 0.6, 0.4], 0.08, d.k)
        ..circle(0.64, 0.36, 0.1, d.k)
        ..rect(0.62, 0.24, 0.08, 0.1, d.bg, round: 0.01),
    ),
    (
      'Clear Plate',
      (d) => d
        ..rect(0.24, 0.32, 0.52, 0.36, d.m, round: 0.05)
        ..star(0.5, 0.5, 0.12, d.g),
    ),
  ]),
  StickerSet(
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
  ),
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
