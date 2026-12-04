import 'tile_tray_model.dart';

/// Searches for an order of taps that clears [level] without tools.
///
/// Depth first, trying tiles that finish or grow a group in the tray
/// first. The tray follows from which tiles are gone, so states already
/// seen are skipped. Returns the tile order, or null when there is none
/// or the search passes [maxNodes].
List<int>? solveTileTray(TileTrayLevel level, {int maxNodes = 200000}) {
  final seen = <String>{};
  final path = <int>[];
  var nodes = 0;

  bool search(TileTrayBoard board) {
    if (board.won) return true;
    if (++nodes > maxNodes) return false;
    final key = [
      for (var i = 0; i < level.tiles.length; i++)
        board.spotOf(i) == TileSpot.board ? '1' : '0',
    ].join();
    if (!seen.add(key)) return false;
    final inTray = <int, int>{};
    for (final t in board.tray) {
      inTray[level.tiles[t].kind] = (inTray[level.tiles[t].kind] ?? 0) + 1;
    }
    final moves = board.freeTiles
      ..sort(
        (a, b) => (inTray[level.tiles[b].kind] ?? 0).compareTo(
          inTray[level.tiles[a].kind] ?? 0,
        ),
      );
    for (final m in moves) {
      final next = _copy(board, path);
      if (next.pick(m) == PickOutcome.ignored) continue;
      if (next.trayFull) continue;
      path.add(m);
      if (search(next)) return true;
      path.removeLast();
    }
    return false;
  }

  return search(TileTrayBoard(level)) ? List.of(path) : null;
}

/// A board in the state reached by tapping [taps] from the start.
TileTrayBoard _copy(TileTrayBoard board, List<int> taps) {
  final copy = TileTrayBoard(board.level);
  for (final t in taps) {
    copy.pick(t);
  }
  return copy;
}
