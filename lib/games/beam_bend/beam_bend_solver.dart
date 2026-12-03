import 'beam_bend_board.dart';

/// A solution found by [solveBeamPuzzle].
class BeamSolution {
  const BeamSolution(this.placed, this.fixedSlash);

  /// Tray pieces by cell.
  final Map<int, BeamPiece> placed;

  /// Orientation of every rotatable fixed piece.
  final Map<int, bool> fixedSlash;
}

/// Searches for a way to light every target of [puzzle] with its tray
/// pieces and rotatable pieces. Returns null when there is none, or when
/// more than [maxNodes] positions were tried.
///
/// Only cells the light reaches matter, so the search follows the
/// beams: it takes the first cell along them that is still open (or a
/// rotatable piece not yet turned), and tries leaving it empty and every
/// piece left in the tray, both ways round. Cells before it never change
/// again, so a dark target or a target with the wrong tint lit before it
/// ends that branch.
BeamSolution? solveBeamPuzzle(BeamPuzzle puzzle, {int maxNodes = 2000000}) {
  final counts = puzzle.trayCounts;
  final kinds = counts.keys.toList();
  final left = [for (final k in kinds) counts[k]!];
  final placed = <int, BeamPiece>{};
  final fixedSlash = {
    for (final e in puzzle.fixed.entries) e.key: e.value.piece.slash,
  };
  final decided = <int>{};
  var nodes = 0;

  BeamPiece? pieceAt(int index) {
    final fixed = puzzle.fixed[index];
    if (fixed != null) {
      return fixedSlash[index] == fixed.piece.slash
          ? fixed.piece
          : fixed.piece.flipped();
    }
    return placed[index];
  }

  bool search() {
    if (++nodes > maxNodes) return false;
    final trace = traceBeams(puzzle, pieceAt);
    var first = -1;
    for (var i = 0; i < trace.visited.length; i++) {
      final cell = trace.visited[i];
      if (decided.contains(cell)) continue;
      final fixed = puzzle.fixed[cell];
      if (fixed != null && !fixed.rotatable) continue;
      first = i;
      break;
    }
    final settled = first < 0 ? trace.visited.length : first;
    for (final (target, color, order) in trace.hitLog) {
      if (order > settled) continue;
      // Lit for good: wrong when it should be dark or has a wrong tint.
      final need = puzzle.targets[target]!;
      if (need == targetDark) return false;
      if (need != targetAny && color != need) return false;
    }
    if (first < 0) return beamSolved(puzzle, trace);
    final cell = trace.visited[first];
    decided.add(cell);
    final fixed = puzzle.fixed[cell];
    if (fixed != null) {
      final start = fixedSlash[cell]!;
      for (final slash in [start, !start]) {
        fixedSlash[cell] = slash;
        if (search()) return true;
      }
      fixedSlash[cell] = start;
      decided.remove(cell);
      return false;
    }
    if (search()) return true;
    for (var k = 0; k < kinds.length; k++) {
      if (left[k] == 0) continue;
      left[k]--;
      final options = kinds[k].flips
          ? [kinds[k], kinds[k].flipped()]
          : [kinds[k]];
      for (final piece in options) {
        placed[cell] = piece;
        if (search()) return true;
      }
      placed.remove(cell);
      left[k]++;
    }
    decided.remove(cell);
    return false;
  }

  if (!search()) return null;
  return BeamSolution(Map.of(placed), Map.of(fixedSlash));
}
