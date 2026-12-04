part of 'sticker_catalog.dart';

/// Game sets in hub order, Loop Turn to Pin Drop.
final List<StickerSet> _gameSetsB = [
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
];
