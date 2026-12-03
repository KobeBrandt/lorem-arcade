import 'dart:math';

import 'isle_link_board.dart';

/// Finds up to [limit] solutions of [puzzle]: the bridges per edge. Two
/// are enough to tell that a puzzle is not unique.
///
/// Depth-first search with propagation: an island that needs every
/// bridge its edges can still take gets them all, a full island closes
/// its other edges, a standing bridge closes the edges it crosses, and a
/// branch stops as soon as the islands can no longer form one group.
List<List<int>> solveIsleLink(IsleLinkPuzzle puzzle, {int limit = 2}) {
  final found = <List<int>>[];
  final start = List<int>.filled(puzzle.edges.length, -1);
  _search(puzzle, start, found, limit);
  return found;
}

const int _open = -1;

void _search(
  IsleLinkPuzzle puzzle,
  List<int> bridges,
  List<List<int>> found,
  int limit,
) {
  if (!_propagate(puzzle, bridges)) return;
  if (!_canConnect(puzzle, bridges)) return;
  final edge = _pickEdge(puzzle, bridges);
  if (edge < 0) {
    if (isleLinkGroups(puzzle, bridges) == 1) found.add(List.of(bridges));
    return;
  }
  for (var value = _cap(puzzle, bridges, edge); value >= 0; value--) {
    if (found.length >= limit) return;
    final next = List.of(bridges)..[edge] = value;
    _search(puzzle, next, found, limit);
  }
}

/// Bridges still missing on [island], counting only decided edges.
int _remaining(IsleLinkPuzzle puzzle, List<int> bridges, int island) {
  var sum = 0;
  for (final e in puzzle.edgesOf[island]) {
    if (bridges[e] > 0) sum += bridges[e];
  }
  return puzzle.islands[island].need - sum;
}

/// Most bridges the open [edge] can still take.
int _cap(IsleLinkPuzzle puzzle, List<int> bridges, int edge) {
  for (final f in puzzle.crossings[edge]) {
    if (bridges[f] > 0) return 0;
  }
  final e = puzzle.edges[edge];
  return max(
    0,
    min(
      isleLinkMaxBridges,
      min(_remaining(puzzle, bridges, e.a), _remaining(puzzle, bridges, e.b)),
    ),
  );
}

/// Fills in forced edges until nothing changes. False on a dead end.
bool _propagate(IsleLinkPuzzle puzzle, List<int> bridges) {
  var changed = true;
  while (changed) {
    changed = false;
    for (var i = 0; i < puzzle.islands.length; i++) {
      final rem = _remaining(puzzle, bridges, i);
      if (rem < 0) return false;
      var capSum = 0;
      final open = <int>[];
      for (final e in puzzle.edgesOf[i]) {
        if (bridges[e] != _open) continue;
        open.add(e);
        capSum += _cap(puzzle, bridges, e);
      }
      if (capSum < rem) return false;
      for (final e in open) {
        final cap = _cap(puzzle, bridges, e);
        // The others can give at most capSum - cap, so this one needs
        // at least the rest. After a change the sums are stale, so the
        // island is looked at again on the next pass.
        final least = rem - (capSum - cap);
        if (cap == 0 || least >= cap) {
          bridges[e] = cap;
          changed = true;
          break;
        }
      }
    }
  }
  return true;
}

/// False when the islands cannot form one group even with every open
/// edge built.
bool _canConnect(IsleLinkPuzzle puzzle, List<int> bridges) {
  final possible = [for (final b in bridges) b == _open ? 1 : b];
  return isleLinkGroups(puzzle, possible) == 1;
}

/// The open edge to branch on: one at the island with the fewest open
/// edges, or -1 when every edge is decided.
int _pickEdge(IsleLinkPuzzle puzzle, List<int> bridges) {
  var best = -1;
  var bestOpen = 1 << 30;
  for (var i = 0; i < puzzle.islands.length; i++) {
    var open = 0;
    var first = -1;
    for (final e in puzzle.edgesOf[i]) {
      if (bridges[e] != _open) continue;
      open++;
      if (first < 0) first = e;
    }
    if (open > 0 && open < bestOpen) {
      bestOpen = open;
      best = first;
    }
  }
  return best;
}
