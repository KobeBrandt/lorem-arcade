part of 'gate_drop_game.dart';

/// A lane at the top of the shaft that a screen reader can pour into.
class GateDropLane {
  const GateDropLane(this.left, this.right, this.gates);

  /// Edges in shaft units.
  final double left;
  final double right;

  /// Gates a ball poured here meets, top to bottom (indexes into
  /// [GateDropLayout.gates]).
  final List<int> gates;

  double get center => (left + right) / 2;
}

/// Screen reader view of Gate Drop: the horde in words, and one node per
/// lane that starts (or stops) a pour there. Moving the cup by finger
/// stays a drag; the lanes give the same choice in steps.
extension GateDropSemantics on GateDropGame {
  /// Lanes of the shaft, left to right, with the gates in each. Lane
  /// walls that start at the top split the shaft; in a shaft with two
  /// tiers a chute drops the balls of an upper lane into a lower lane.
  List<GateDropLane> get pourLanes {
    final upper = <double>[];
    final chutes = <double>[];
    final lower = <double>[];
    for (final s in layout.solids) {
      if (!s.wall || s.ax != s.bx) continue;
      if (s.ay <= laneTop + 1) {
        upper.add(s.ax);
      } else if (s.by - s.ay < 30) {
        chutes.add(s.ax);
      } else {
        lower.add(s.ax);
      }
    }
    // Gates above the chutes belong to the upper lanes.
    final split = chutes.isEmpty
        ? shaftHeight
        : layout.solids
              .where((s) => s.wall && s.ax == s.bx && chutes.contains(s.ax))
              .map((s) => s.ay)
              .reduce(min);
    final upperEdges = [0.0, ...upper..sort(), shaftWidth];
    final lowerEdges = [0.0, ...lower..sort(), shaftWidth];
    List<int> gatesIn(double l, double r, bool top) => [
      for (var g = 0; g < layout.gates.length; g++)
        if (layout.gates[g].x > l &&
            layout.gates[g].x < r &&
            (layout.gates[g].y < split) == top)
          g,
    ]..sort((a, b) => layout.gates[a].y.compareTo(layout.gates[b].y));
    return [
      for (var k = 0; k + 1 < upperEdges.length; k++)
        () {
          final l = upperEdges[k], r = upperEdges[k + 1];
          final gates = gatesIn(l, r, true);
          if (chutes.isNotEmpty) {
            final mine = chutes.where((x) => x > l && x < r).toList();
            final exit = mine.isEmpty
                ? (l + r) / 2
                : mine.reduce((a, b) => a + b) / mine.length;
            for (var j = 0; j + 1 < lowerEdges.length; j++) {
              if (exit > lowerEdges[j] && exit < lowerEdges[j + 1]) {
                gates.addAll(gatesIn(lowerEdges[j], lowerEdges[j + 1], false));
              }
            }
          }
          return GateDropLane(l, r, gates);
        }(),
    ];
  }

  /// 'times 3', 'trap', 'locked, 4 balls to open' for gate [g].
  String gateWords(int g) {
    final gate = layout.gates[g];
    final kind = switch (gate.kind) {
      GateKind.multiply =>
        gate.isJackpot
            ? 'times ${gate.multiplier} jackpot'
            : 'times ${gate.multiplier}',
      GateKind.halve => 'trap, halves balls',
      GateKind.refill => 'refill, back to cup',
    };
    final left = shaft.lockLeft[g];
    return [
      if (g == layout.shieldGate && left > 0) 'shield lock',
      if (left > 0)
        'locked, ${plural(left, 'ball')} to open, then $kind'
      else
        kind,
      if (gate.swing > 0) 'moving',
    ].join(' ');
  }

  int? get _pourLane {
    if (!pouring) return null;
    final lanes = pourLanes;
    for (var k = 0; k < lanes.length; k++) {
      if (cupX >= lanes[k].left && cupX <= lanes[k].right) return k;
    }
    return null;
  }

  String get gateDropSummary {
    final kind = switch (layout.kind) {
      _ when endless => 'Wave $wave',
      LevelKind.bonus => 'Bonus round, no horde',
      LevelKind.boss => 'Boss horde',
      LevelKind.normal => 'Horde',
    };
    final lane = _pourLane;
    return [
      if (layout.kind == LevelKind.bonus)
        '$kind, damage $damageDealt of ${layout.hordeHp}'
      else
        '$kind HP $hordeHp of ${layout.hordeHp}, '
            'walked ${(hordeProgress * 100).round()} percent to the wall',
      if (shaft.shieldUp) 'shield up, open the shield lock',
      '${plural(cupBalls, 'ball')} in the cup',
      if (shaft.count > 0) '${shaft.weightInShaft} falling',
      if (inFever) 'fever, double damage',
      if (lane != null) 'pouring into lane ${lane + 1}',
    ].join(', ');
  }

  List<ArcadeSemanticsNode> get gateDropNodes {
    if (scale <= 0) return const [];
    final lanes = pourLanes;
    final current = _pourLane;
    return [
      ArcadeSemanticsNode(rect: stripRect, label: gateDropSummary),
      for (var k = 0; k < lanes.length; k++)
        ArcadeSemanticsNode(
          rect: Rect.fromLTRB(
            toScreenX(lanes[k].left),
            shaftRect.top,
            toScreenX(lanes[k].right),
            shaftRect.bottom,
          ),
          label: [
            'Lane ${k + 1} of ${lanes.length}',
            if (lanes[k].gates.isEmpty)
              'no gates'
            else
              'gates: ${lanes[k].gates.map(gateWords).join('; ')}',
            if (current == k)
              'pouring, tap to stop'
            else if (cupBalls > 0)
              'tap to pour here'
            else
              'cup empty',
          ].join(', '),
          onTap: () {
            if (current == k) {
              stopPour();
            } else {
              startPour(toScreenX(lanes[k].center));
            }
          },
        ),
    ];
  }
}
