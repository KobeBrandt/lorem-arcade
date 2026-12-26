import 'ice_push_board.dart';

/// One state reached by a breadth-first search, with how it got there.
class IceNode {
  const IceNode(this.state, this.depth, this.parent, this.slide);

  final IceState state;

  /// Moves from the start.
  final int depth;

  /// Index of the node before, -1 for the start.
  final int parent;

  /// The move that led here, null for the start.
  final Slide? slide;
}

/// Breadth-first search over every state [terrain] allows from [start].
///
/// Visits states in order of fewest moves, so the first node that meets
/// [stopAt] is reached in as few moves as possible. Stops early at
/// [stopAt], past [maxDepth] or after [maxStates] states.
List<IceNode> exploreIcePush(
  IceTerrain terrain,
  IceState start, {
  int maxDepth = 1 << 30,
  int maxStates = 200000,
  bool Function(IceState state)? stopAt,
}) {
  final nodes = <IceNode>[IceNode(start, 0, -1, null)];
  final seen = <int>{start.key};
  if (stopAt != null && stopAt(start)) return nodes;
  for (var head = 0; head < nodes.length; head++) {
    final node = nodes[head];
    if (node.depth >= maxDepth) break;
    for (final slide in Slide.values) {
      final move = terrain.move(node.state, slide);
      if (move == null || !seen.add(move.after.key)) continue;
      nodes.add(IceNode(move.after, node.depth + 1, head, slide));
      if (stopAt != null && stopAt(move.after)) return nodes;
      if (nodes.length >= maxStates) return nodes;
    }
  }
  return nodes;
}

/// The fewest moves that win [puzzle] from [from] (the start when null),
/// or null when it cannot be won within [maxStates] states.
List<Slide>? solveIcePush(
  IcePushPuzzle puzzle, {
  IceState? from,
  int maxStates = 200000,
}) {
  final nodes = exploreIcePush(
    puzzle.terrain,
    from ?? puzzle.start,
    maxStates: maxStates,
    stopAt: puzzle.isWon,
  );
  final last = nodes.last;
  if (!puzzle.isWon(last.state)) return null;
  final path = <Slide>[];
  for (var node = last; node.parent >= 0; node = nodes[node.parent]) {
    path.add(node.slide!);
  }
  return path.reversed.toList();
}

/// A hint: take [back] moves back, then play [slide].
typedef IceHint = ({int back, Slide slide});

/// The first of the fewest moves that win [puzzle] from the end of [path],
/// the states from the start to now. When the board cannot be won any
/// more, it first goes back to the last state that can. Null when the
/// puzzle is won or no state on the path can be won.
IceHint? findIceHint((IcePushPuzzle puzzle, List<IceState> path) board) {
  final (puzzle, path) = board;
  if (puzzle.isWon(path.last)) return null;
  for (var back = 0; back < path.length; back++) {
    final way = solveIcePush(puzzle, from: path[path.length - 1 - back]);
    if (way != null) return (back: back, slide: way.first);
  }
  return null;
}
