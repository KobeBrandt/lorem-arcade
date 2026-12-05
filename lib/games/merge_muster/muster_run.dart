import 'muster_battle.dart';
import 'muster_model.dart';

/// Where a run of one level stands.
enum MusterPhase {
  /// Buying, merging and placing before a battle.
  plan,

  /// The battle plays.
  battle,

  /// The last battle was won.
  won,

  /// The army fell (or ran out of time).
  lost,
}

/// The rules of one level, without any drawing: coins, the player's
/// grid, the battles in order. Survivors of a won battle keep their
/// cells (at full health) and the reward is paid before the next one.
///
/// In Zen ([zen]) a lost battle is not the end: the run goes back to
/// planning the same battle, with the army and coins as they were before
/// it (see [retries]).
class MusterRun {
  MusterRun(this.config, {this.zen = false}) : coins = config.startCoins;

  final MusterLevel config;

  /// Zen (`ArcadeSetup.zen`): a lost battle can be planned and fought
  /// again.
  final bool zen;

  /// Lost battles that went back to planning in Zen.
  int retries = 0;

  final MusterGrid grid = MusterGrid();
  int coins;

  /// 0-based battle being planned or fought.
  int battleIndex = 0;

  MusterPhase phase = MusterPhase.plan;

  /// The running (or last) battle.
  MusterBattle? battle;

  /// Value of the units that fell so far.
  int lostValue = 0;

  bool get isPlanning => phase == MusterPhase.plan;

  bool get isOver => phase == MusterPhase.won || phase == MusterPhase.lost;

  MusterGrid get enemy => config.enemies[battleIndex];

  bool get isLastBattle => battleIndex == config.battleCount - 1;

  bool canBuy(UnitKind kind) =>
      isPlanning && config.kinds.contains(kind) && coins >= kind.price;

  /// Buys a tier 1 [kind] into [cell], or the first free cell that suits
  /// it. Dropped on an equal tier 1 unit it merges. Returns the cell it
  /// went to, or null when there are not enough coins or no room.
  int? buy(UnitKind kind, [int? cell]) {
    if (!canBuy(kind)) return null;
    final unit = Unit(kind);
    final at = cell ?? grid.freeCellFor(kind);
    if (at == null) return null;
    final there = grid[at];
    if (there == null) {
      grid.put(at, unit);
    } else if (there.canMergeWith(unit)) {
      grid.put(at, there.merged);
    } else {
      return null;
    }
    coins -= kind.price;
    return at;
  }

  /// Moves, merges or swaps while planning.
  GridMove move(int from, int to) {
    if (!isPlanning) return GridMove.none;
    return grid.move(from, to);
  }

  /// Sells the unit in [cell] for its full value while planning.
  bool sell(int cell) {
    if (!isPlanning) return false;
    final unit = grid.remove(cell);
    if (unit == null) return false;
    coins += unit.value;
    return true;
  }

  /// Starts the battle. Needs at least one unit.
  bool fight() {
    if (!isPlanning || grid.unitCount == 0) return false;
    battle = MusterBattle(grid, enemy, seed: config.level * 131 + battleIndex);
    phase = MusterPhase.battle;
    return true;
  }

  /// Runs the battle by [dt] seconds. When it ends: a loss ends the run;
  /// a win removes the fallen and moves on to the next battle (or wins).
  void advance(double dt) {
    final b = battle;
    if (phase != MusterPhase.battle || b == null) return;
    b.advance(dt);
    if (b.isOver) settle();
  }

  /// Applies the end of the finished battle.
  void settle() {
    final b = battle;
    if (phase != MusterPhase.battle || b == null || !b.isOver) return;
    if (!b.playerWon!) {
      if (zen) retries++;
      phase = zen ? MusterPhase.plan : MusterPhase.lost;
      return;
    }
    final standing = b.playerSurvivors;
    for (var c = 0; c < MusterGrid.cellCount; c++) {
      final unit = grid[c];
      if (unit != null && !standing.contains(c)) {
        lostValue += unit.value;
        grid.remove(c);
      }
    }
    if (isLastBattle) {
      phase = MusterPhase.won;
      return;
    }
    battleIndex++;
    coins += config.reward;
    phase = MusterPhase.plan;
  }

  /// Stars of a won run.
  int get stars => musterStars(grid.value, coins, config.totalCoins);
}
