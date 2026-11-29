/// Width of the track in track units. The game scales them to the screen.
const double trackWidth = 100;

/// Most soldiers a squad can hold. Gates never push it higher.
const int maxSquad = 999;

/// What a gate does to the squad that runs through it.
enum GateOp { add, subtract, multiply, divide }

/// One gate of a row. A row splits the track into equal lanes, one gate
/// per lane.
class RushGate {
  const RushGate(this.op, this.value);

  final GateOp op;
  final int value;

  /// True for the gates that never shrink the squad.
  bool get good => op == GateOp.add || op == GateOp.multiply;

  /// The squad size after [squad] soldiers ran through. It stays between
  /// 0 and [maxSquad], and a bigger squad never comes out smaller.
  int apply(int squad) {
    final next = switch (op) {
      GateOp.add => squad + value,
      GateOp.subtract => squad - value,
      GateOp.multiply => squad * value,
      GateOp.divide => squad ~/ value,
    };
    return next.clamp(0, maxSquad);
  }

  String get label => switch (op) {
    GateOp.add => '+$value',
    GateOp.subtract => '-$value',
    GateOp.multiply => 'x$value',
    GateOp.divide => '/$value',
  };
}

/// What waits at a spot on the track.
enum RowKind {
  /// A row of gates across the track. The squad runs through one.
  gates,

  /// A group of enemies that blocks the whole track.
  enemies,

  /// The fort at the end of a level.
  fort,
}

/// One row of the track at distance [at] from the start.
class RushRow {
  const RushRow.gates(this.at, this.gates) : kind = RowKind.gates, foes = 0;

  const RushRow.enemies(this.at, this.foes)
    : kind = RowKind.enemies,
      gates = const [];

  const RushRow.fort(this.at, this.foes)
    : kind = RowKind.fort,
      gates = const [];

  final RowKind kind;
  final double at;

  /// Gates from left to right; empty unless [kind] is [RowKind.gates].
  final List<RushGate> gates;

  /// Soldiers of the enemy group, or hit points of the fort.
  final int foes;

  bool get isFight => kind != RowKind.gates;

  /// Index of the lane (and gate) at track x [x].
  int laneAt(double x) {
    final lanes = gates.length;
    return (x / trackWidth * lanes).floor().clamp(0, lanes - 1);
  }

  /// Track x of the middle of [lane].
  double laneCenter(int lane) => (lane + 0.5) * trackWidth / gates.length;

  /// The squad after the best choice in this row, from [squad] soldiers.
  /// A fight leaves the squad minus the foes, at least 0.
  int best(int squad) {
    if (isFight) return squad > foes ? squad - foes : 0;
    var top = 0;
    for (final gate in gates) {
      final next = gate.apply(squad);
      if (next > top) top = next;
    }
    return top;
  }

  /// Lane of the best gate for [squad] soldiers (the leftmost on a tie).
  int bestLane(int squad) {
    var lane = 0;
    for (var i = 1; i < gates.length; i++) {
      if (gates[i].apply(squad) > gates[lane].apply(squad)) lane = i;
    }
    return lane;
  }
}

/// Survivors after the best choice in every row of [rows], starting with
/// [squad] soldiers. Every gate and fight keeps a bigger squad at least as
/// big, so taking the biggest squad in each row is the best plan.
int bestSurvivors(int squad, Iterable<RushRow> rows) {
  var n = squad;
  for (final row in rows) {
    n = row.best(n);
    if (n == 0) return 0;
  }
  return n;
}

/// One level: the start squad and the rows, the last one the fort.
class RushTrack {
  const RushTrack({
    required this.squad,
    required this.rows,
    required this.speed,
  });

  /// Soldiers at the start.
  final int squad;
  final List<RushRow> rows;

  /// Track units the squad runs per second.
  final double speed;

  /// Survivors at the fort with the best choice in every row.
  int get best => bestSurvivors(squad, rows);
}

/// Stars of a won level: 3 for at least 70% of the [best] survivors, 2 for
/// at least 35%, else 1.
int douseStars(int survivors, int best) {
  if (best <= 0) return 3;
  if (survivors * 10 >= best * 7) return 3;
  if (survivors * 100 >= best * 35) return 2;
  return 1;
}
