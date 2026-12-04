import 'bolt_out_model.dart';

/// Searches for a winning order of bolts with a depth-first search.
/// States already seen are skipped. Gives up after [maxNodes] states and
/// returns null then, and also when the level cannot be won.
///
/// With [trayLimit] it only accepts orders where the tray never holds more
/// than that many bolts.
List<int>? solveBoltOut(
  BoltOutLevel level, {
  int maxNodes = 200000,
  int trayLimit = traySlots - 1,
}) {
  final seen = <String>{};
  final path = <int>[];
  var nodes = 0;

  bool search(BoltOutBoard board) {
    if (board.won) return true;
    if (board.lost || board.rack.trayPeak > trayLimit) return false;
    if (++nodes > maxNodes) return false;
    if (!seen.add(board.key)) return false;
    final moves = <int>[
      for (var i = 0; i < level.bolts.length; i++)
        if (board.canRemove(i)) i,
    ];
    // Bolts that go straight into a box first.
    moves.sort((a, b) {
      final ta = board.rack.takes(level.bolts[a].color) ? 0 : 1;
      final tb = board.rack.takes(level.bolts[b].color) ? 0 : 1;
      return ta.compareTo(tb);
    });
    for (final m in moves) {
      final next = board.copy()..tap(m);
      path.add(m);
      if (search(next)) return true;
      path.removeLast();
      if (nodes > maxNodes) return false;
    }
    return false;
  }

  return search(BoltOutBoard(level)) ? List.of(path) : null;
}

/// Plays [plan] on a fresh board and returns it, for checks.
BoltOutBoard playBoltOutPlan(BoltOutLevel level, List<int> plan) {
  final board = BoltOutBoard(level);
  for (final id in plan) {
    if (board.tap(id) != BoltTap.out) break;
  }
  return board;
}
