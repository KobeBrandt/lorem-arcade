part of 'color_flow_game.dart';

const int _saveVersion = 1;

Map<String, Object?> _boardToJson(Board b, List<int> loop) => {
  'tubeSize': b.tubeSize,
  'tubes': [for (final t in b.tubes) List<int>.of(t)],
  'locked': [for (final s in b.locked) s.toList()..sort()],
  'hidden': [for (final s in b.hidden) s.toList()..sort()],
  'sorted': b.sorted.toList()..sort(),
  'loop': List<int>.of(loop),
};

int _int(Object? v) => (v! as num).toInt();

List<int> _ints(Object? v) => [for (final e in v! as List) _int(e)];

/// Save and restore of a game in progress.
extension _ColorFlowSave on ColorFlowGame {
  /// Reads a board saved by [_boardToJson]; throws on invalid data.
  (Board, List<int>) _boardFromJson(Object? json) {
    final map = json! as Map;
    final tubeSize = _int(map['tubeSize']);
    final tubes = [for (final t in map['tubes']! as List) _ints(t)];
    final locked = [for (final s in map['locked']! as List) _ints(s).toSet()];
    final hidden = [for (final s in map['hidden']! as List) _ints(s).toSet()];
    final loop = _ints(map['loop']);
    // Saves from before version 0.11 do not have it.
    final sorted = map['sorted'] == null ? null : _ints(map['sorted']).toSet();
    bool validColor(int c) =>
        c == Board.rainbow || (c >= 0 && c < style.palette.length);
    if (tubeSize <= 0 ||
        tubes.length < 2 ||
        locked.length != tubes.length ||
        hidden.length != tubes.length ||
        !loop.every(validColor)) {
      throw const FormatException('Invalid board');
    }
    for (var i = 0; i < tubes.length; i++) {
      final n = tubes[i].length;
      if (n > tubeSize ||
          !tubes[i].every(validColor) ||
          locked[i].any((k) => k < 0 || k >= n) ||
          hidden[i].any((k) => k < 0 || k >= n)) {
        throw const FormatException('Invalid tube');
      }
    }
    return (
      Board(
        tubes: tubes,
        tubeSize: tubeSize,
        locked: locked,
        hidden: hidden,
        sorted: sorted,
      ),
      loop,
    );
  }

  /// Continues from [saved] when it matches this game. Returns false (and
  /// changes nothing) for mismatched or invalid data.
  bool _restore(Map<String, Object?> saved, int wantedLevel) {
    try {
      if (mode == GameMode.rush || mode == GameMode.endless) return false;
      if (saved['version'] != _saveVersion) return false;
      if (saved['mode'] != mode.name) return false;
      final savedLevel = _int(saved['level']);
      if (mode == GameMode.daily) {
        final savedSeed = saved['seed'];
        if (seed == null || savedSeed == null || _int(savedSeed) != seed) {
          return false;
        }
      } else if (savedLevel != wantedLevel) {
        return false;
      }
      final (puzzleBoard, puzzleLoop) = _boardFromJson(saved['puzzle']);
      final solution = _int((saved['puzzle']! as Map)['solutionLength']);
      final (current, loop) = _boardFromJson(saved['board']);
      if (current.tubeCount != puzzleBoard.tubeCount ||
          current.tubeSize != puzzleBoard.tubeSize) {
        return false;
      }
      final taps = _int(saved['taps']);
      final movesLeft = _int(saved['movesLeft']);
      final elapsed = (saved['elapsed']! as num).toDouble();
      final timeLeft = (saved['timeLeft']! as num).toDouble();
      final score = _int(saved['score']);
      if (taps < 0 || movesLeft < 0 || elapsed < 0 || timeLeft < 0) {
        return false;
      }
      if (mode == GameMode.timed && timeLeft <= 0) return false;

      _loadToken++;
      _buildFailed = false;
      level = savedLevel;
      _requestedLevel = savedLevel;
      config = mode.configFor(savedLevel);
      _puzzle = Puzzle(
        board: puzzleBoard,
        loop: puzzleLoop,
        solutionLength: solution,
      );
      _begin(
        from: _Snapshot(
          board: current,
          loop: loop,
          taps: taps,
          movesLeft: movesLeft,
        ),
      );
      _playTime = elapsed;
      _timeLeft = timeLeft;
      _score = score;
      // A restored board is shown right away, without the slide-in.
      _slideTime = double.infinity;
      _publishHud();
      return true;
    } catch (_) {
      return false;
    }
  }

  Map<String, Object?>? _saveState() {
    if (mode == GameMode.rush || mode == GameMode.endless) return null;
    if (status == GameStatus.loading ||
        status == GameStatus.won ||
        status == GameStatus.failed) {
      return null;
    }
    final puzzle = _puzzle;
    if (puzzle == null || _board == null) return null;
    final (current, loop) = _boardNow();
    return {
      'version': _saveVersion,
      'mode': mode.name,
      'level': level,
      'seed': seed,
      'puzzle': {
        ..._boardToJson(puzzle.board, puzzle.loop),
        'solutionLength': puzzle.solutionLength,
      },
      'board': _boardToJson(current, loop),
      'taps': _taps,
      'elapsed': _playTime,
      'timeLeft': _timeLeft,
      'movesLeft': _movesLeft,
      'score': _score,
    };
  }

  /// The board with every block that has a tube landed in it, and the
  /// blocks that still wait on the loop.
  (Board, List<int>) _boardNow() {
    if (_loopPending) return (board, _pendingLoop);
    final now = board.copy();
    final before = now.completeFlags();
    for (var tube = 0; tube < now.tubeCount; tube++) {
      now.tubes[tube].addAll(reservations.incoming[tube]);
    }
    now.settleCompletions(before);
    return (now, [for (final block in _waiting) block.color]);
  }
}
