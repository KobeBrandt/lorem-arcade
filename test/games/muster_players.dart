import 'dart:math';

import 'package:lorem_arcade/games/merge_muster/muster_model.dart';
import 'package:lorem_arcade/games/merge_muster/muster_run.dart';

/// Share of the army's value each kind should get.
const Map<UnitKind, double> _mix = {
  UnitKind.brawler: 0.45,
  UnitKind.archer: 0.35,
  UnitKind.shield: 0.12,
  UnitKind.healer: 0.08,
};

/// Merges equal units, lowest tiers first, until none are left.
void mergeAll(MusterRun run) {
  var merged = true;
  while (merged) {
    merged = false;
    for (var tier = 1; tier < Unit.maxTier && !merged; tier++) {
      for (var a = 0; a < MusterGrid.cellCount && !merged; a++) {
        final u = run.grid[a];
        if (u == null || u.tier != tier) continue;
        for (var b = a + 1; b < MusterGrid.cellCount; b++) {
          final v = run.grid[b];
          if (v != null && u.canMergeWith(v)) {
            run.move(b, a);
            merged = true;
            break;
          }
        }
      }
    }
  }
}

double _kindValue(MusterRun run, UnitKind kind) {
  var sum = 0.0;
  for (final u in run.grid.cells) {
    if (u?.kind == kind) sum += u!.value;
  }
  return sum;
}

/// A sensible player: buys a mixed army, merges whatever it can and
/// puts fighters in front, healers in the middle, archers at the back.
void smartPlan(MusterRun run) {
  final kinds = run.config.kinds;
  final share = {for (final k in kinds) k: _mix[k]!};
  final total = share.values.fold(0.0, (a, b) => a + b);
  while (true) {
    mergeAll(run);
    final options =
        [
          for (final k in kinds)
            if (run.canBuy(k)) k,
        ]..sort(
          (a, b) => (_kindValue(run, a) / share[a]! * total).compareTo(
            _kindValue(run, b) / share[b]! * total,
          ),
        );
    var bought = false;
    for (final kind in options) {
      if (run.buy(kind) != null) {
        bought = true;
        break;
      }
      // Grid full: buy straight onto an equal tier 1 unit.
      for (var c = 0; c < MusterGrid.cellCount; c++) {
        if (run.grid[c] == Unit(kind)) {
          if (run.buy(kind, c) != null) {
            bought = true;
            break;
          }
        }
      }
      if (bought) break;
    }
    if (!bought) break;
  }
  mergeAll(run);
  arrange(run);
}

/// Front row: shields in the middle lanes, then brawlers (strongest in
/// the middle). Middle row: healers and spare fighters. Back: archers.
void arrange(MusterRun run) {
  final units = [for (final u in run.grid.cells) ?u];
  for (var c = 0; c < MusterGrid.cellCount; c++) {
    run.grid.remove(c);
  }
  int rank(Unit u) => switch (u.kind) {
    UnitKind.shield => 0,
    UnitKind.brawler => 1,
    UnitKind.healer => 2,
    UnitKind.archer => 3,
  };
  units.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : b.tier.compareTo(a.tier);
  });
  for (final u in units) {
    final rows = switch (u.kind) {
      UnitKind.shield || UnitKind.brawler => const [0, 1, 2],
      UnitKind.healer => const [1, 2, 0],
      UnitKind.archer => const [2, 1, 0],
    };
    var placed = false;
    for (final row in rows) {
      for (final col in MusterGrid.laneOrder) {
        final c = MusterGrid.cell(col, row);
        if (run.grid.isEmpty(c)) {
          run.grid.put(c, u);
          placed = true;
          break;
        }
      }
      if (placed) break;
    }
  }
}

/// A careless player: buys random units into random free cells, never
/// merges and never moves anything.
void carelessPlan(MusterRun run, Random rng) {
  while (true) {
    final options = [
      for (final k in run.config.kinds)
        if (run.canBuy(k)) k,
    ];
    final free = [
      for (var c = 0; c < MusterGrid.cellCount; c++)
        if (run.grid.isEmpty(c)) c,
    ];
    if (options.isEmpty || free.isEmpty) return;
    final kind = options[rng.nextInt(options.length)];
    run.buy(kind, free[rng.nextInt(free.length)]);
  }
}

/// Plays every battle of [run] with [plan]. Returns the final run.
MusterRun playLevel(int level, void Function(MusterRun run) plan) {
  final run = MusterRun(MusterLevel.forLevel(level));
  while (!run.isOver) {
    plan(run);
    if (!run.fight()) break;
    run.battle!.runToEnd();
    run.settle();
  }
  return run;
}
