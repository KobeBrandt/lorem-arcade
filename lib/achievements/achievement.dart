import 'package:material_ui/material_ui.dart';

import '../hub/hub_game.dart';
import '../progress.dart';

/// Reads how far a goal is from the saved progress.
typedef AchievementMeasure = int Function(Progress progress);

/// One achievement: unlocked once [measure] reaches [target]. Worked out
/// from saved progress, so it can never be lost or earned twice.
class Achievement {
  const Achievement({
    required this.id,
    required this.name,
    required this.description,
    required this.target,
    required this.measure,
    required this.icon,
    this.game,
  });

  /// Saved in the seen list, so it must never change.
  final String id;
  final String name;

  /// What to do, for example 'Win 10 Kings levels'.
  final String description;
  final int target;
  final AchievementMeasure measure;
  final IconData icon;

  /// The game it belongs to, or null for a cross-game achievement.
  final HubGame? game;
}

/// The achievements of one game, or the cross-game ones. Unlocking all
/// of them gives [masterTitle].
class AchievementSet {
  const AchievementSet({
    required this.id,
    required this.title,
    required this.masterTitle,
    required this.icon,
    required this.achievements,
    this.game,
  });

  final String id;
  final String title;
  final String masterTitle;
  final IconData icon;
  final List<Achievement> achievements;

  /// The game of this set, or null for the cross-game set.
  final HubGame? game;
}
