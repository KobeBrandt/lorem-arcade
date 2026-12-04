part of 'sticker_catalog.dart';

/// Game sets in hub order, Color Flow to Douse.
final List<StickerSet> _gameSetsA = [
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
];
