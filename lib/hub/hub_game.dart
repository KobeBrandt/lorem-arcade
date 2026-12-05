import 'package:material_ui/material_ui.dart';

import '../arcade/arcade_catalog.dart';

/// One card on the hub. The enum order is the default hub order.
enum HubGame {
  colorFlow,
  beadBelt,
  cogClash,
  gateDrop,
  shikaku,
  kings,
  douse,
  loopTurn,
  icePush,
  railLay,
  isleLink,
  arrowOut,
  bankShot,
  diceForge,
  gridGuard,
  powerClimb,
  pinDrop,
  beamBend,
  inkRamp,
  totterTower,
  tileTray,
  digFlow,
  mergeMuster,
  boltOut,
  glyphGlow,
  spokeSpin,
  glowTown,

  /// Secret game: it joins the hub the first time every other game is
  /// hidden, and stays from then on.
  mooMunch,

  /// Secret game: it joins the hub when the player taps the star pill on
  /// the hub quickly a few times, and stays from then on.
  starStitch;

  /// The level game behind this card, or null for Color Flow.
  ArcadeGame? get arcade => switch (this) {
    HubGame.colorFlow => null,
    HubGame.beadBelt => ArcadeGame.beadBelt,
    HubGame.cogClash => ArcadeGame.cogClash,
    HubGame.gateDrop => ArcadeGame.gateDrop,
    HubGame.shikaku => ArcadeGame.shikaku,
    HubGame.kings => ArcadeGame.kings,
    HubGame.douse => ArcadeGame.douse,
    HubGame.loopTurn => ArcadeGame.loopTurn,
    HubGame.icePush => ArcadeGame.icePush,
    HubGame.railLay => ArcadeGame.railLay,
    HubGame.isleLink => ArcadeGame.isleLink,
    HubGame.arrowOut => ArcadeGame.arrowOut,
    HubGame.bankShot => ArcadeGame.bankShot,
    HubGame.diceForge => ArcadeGame.diceForge,
    HubGame.gridGuard => ArcadeGame.gridGuard,
    HubGame.powerClimb => ArcadeGame.powerClimb,
    HubGame.pinDrop => ArcadeGame.pinDrop,
    HubGame.beamBend => ArcadeGame.beamBend,
    HubGame.inkRamp => ArcadeGame.inkRamp,
    HubGame.totterTower => ArcadeGame.totterTower,
    HubGame.tileTray => ArcadeGame.tileTray,
    HubGame.digFlow => ArcadeGame.digFlow,
    HubGame.mergeMuster => ArcadeGame.mergeMuster,
    HubGame.boltOut => ArcadeGame.boltOut,
    HubGame.glyphGlow => ArcadeGame.glyphGlow,
    HubGame.spokeSpin => ArcadeGame.spokeSpin,
    HubGame.glowTown => ArcadeGame.glowTown,
    HubGame.mooMunch => ArcadeGame.mooMunch,
    HubGame.starStitch => ArcadeGame.starStitch,
  };

  String get title => arcade?.title ?? 'Color Flow';

  IconData get icon => arcade?.icon ?? Icons.view_column_rounded;

  /// Whether the game is a secret that only shows once it is unlocked.
  bool get isSecret => this == mooMunch || this == starStitch;

  /// Key for saved hub data and the last-played time.
  String get id => name;

  /// Kind of game, for the hub filter chips.
  HubCategory get category => switch (this) {
    HubGame.colorFlow ||
    HubGame.shikaku ||
    HubGame.kings ||
    HubGame.loopTurn ||
    HubGame.icePush ||
    HubGame.railLay ||
    HubGame.isleLink ||
    HubGame.arrowOut ||
    HubGame.pinDrop ||
    HubGame.beamBend ||
    HubGame.tileTray ||
    HubGame.boltOut ||
    HubGame.glyphGlow ||
    HubGame.starStitch => HubCategory.puzzle,
    HubGame.beadBelt ||
    HubGame.gateDrop ||
    HubGame.douse ||
    HubGame.bankShot ||
    HubGame.inkRamp ||
    HubGame.totterTower ||
    HubGame.digFlow ||
    HubGame.spokeSpin ||
    HubGame.mooMunch => HubCategory.arcade,
    HubGame.cogClash ||
    HubGame.diceForge ||
    HubGame.gridGuard ||
    HubGame.powerClimb ||
    HubGame.mergeMuster ||
    HubGame.glowTown => HubCategory.strategy,
  };

  static HubGame? byId(String id) {
    for (final game in values) {
      if (game.id == id) return game;
    }
    return null;
  }
}

/// How the hub shows its games.
enum HubView {
  list('List', Icons.view_agenda_outlined),
  grid('Grid', Icons.grid_view_rounded),
  compact('Compact list', Icons.view_list_rounded);

  const HubView(this.title, this.icon);

  final String title;
  final IconData icon;
}

/// In which order the hub shows its games.
enum HubSort {
  /// The player's own order.
  custom('Custom order'),

  /// Last played first; never played games follow in the custom order.
  recent('Recently played');

  const HubSort(this.title);

  final String title;
}

/// Kind of game: logic puzzles, timing and physics, or planning a build
/// or an army.
enum HubCategory {
  puzzle('Puzzle'),
  arcade('Arcade'),
  strategy('Strategy');

  const HubCategory(this.title);

  final String title;
}
