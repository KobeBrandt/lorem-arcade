/// What a Kings cell shows. A tap toggles a king; crosses come on their
/// own on every cell that a standing king rules out, and a note is the
/// player's own 'no king here'.
enum KingsMark { empty, note, cross, king }

/// The kings and the notes of a [KingsBoard].
typedef KingsSnapshot = ({List<bool> kings, Set<int> notes});

/// One Kings puzzle: a [size] x [size] grid split into [size] regions.
class KingsPuzzle {
  const KingsPuzzle({
    required this.size,
    required this.regions,
    required this.solution,
  });

  final int size;

  /// Region id (0 to size - 1) per cell, row by row.
  final List<int> regions;

  /// Column of the king in each row of the one solution.
  final List<int> solution;

  int regionAt(int row, int col) => regions[row * size + col];
}

/// What a tap on a cell did.
enum KingsTapOutcome {
  /// A king was placed and breaks no rule.
  king,

  /// A king was placed and clashes with another king: a mistake.
  clash,

  /// A king was taken off the cell: also a mistake.
  cleared,

  /// On a remix level: the cell holds no king of the solution. No king
  /// goes down, the cell is crossed out and it counts as a mistake.
  slip,

  /// Nothing happened (the puzzle is solved or the cell is outside).
  ignored,
}

/// True when the kings on cells [a] and [b] (row-major indexes) break a
/// rule: same row, same column, same region, or touching, also
/// diagonally.
bool kingsClash(KingsPuzzle puzzle, int a, int b) {
  if (a == b) return false;
  final n = puzzle.size;
  final ar = a ~/ n, ac = a % n;
  final br = b ~/ n, bc = b % n;
  if (ar == br || ac == bc) return true;
  if (puzzle.regions[a] == puzzle.regions[b]) return true;
  return (ar - br).abs() <= 1 && (ac - bc).abs() <= 1;
}

/// Stars for a solved puzzle: 3 without mistakes, 2 for one or two, 1
/// for more.
int kingsStars(int mistakes) {
  if (mistakes <= 0) return 3;
  if (mistakes <= 2) return 2;
  return 1;
}

/// The player's kings on a [KingsPuzzle] and the rule checks. Free of
/// Flame so it can be tested on its own.
///
/// With [checked] (the remix levels, borrowed from Glyph Glow) every
/// king is checked against the one solution the moment it goes down: a
/// wrong one is a slip, see [KingsTapOutcome.slip], so the board never
/// holds a mistake.
class KingsBoard {
  KingsBoard(this.puzzle, {this.checked = false})
    : _kings = List.filled(puzzle.size * puzzle.size, false);

  final KingsPuzzle puzzle;

  /// True when every king is checked at once (a remix level).
  final bool checked;

  /// Cells a slip crossed out, on a [checked] board.
  final Set<int> slipCells = {};

  /// True per cell, row by row, where a king stands.
  final List<bool> _kings;

  /// Cells the player noted as 'no king here'. They never count as a
  /// mistake and a king can still go down on them.
  final Set<int> notes = {};

  /// Clashing king placements plus kings taken off again.
  int mistakes = 0;

  int get size => puzzle.size;

  /// King when one stands on the cell, cross when a standing king rules
  /// the cell out or a slip crossed it, else the note or empty.
  KingsMark markAt(int row, int col) {
    final index = row * size + col;
    if (_kings[index]) return KingsMark.king;
    if (slipCells.contains(index)) return KingsMark.cross;
    if (kings.any((k) => kingsClash(puzzle, index, k))) return KingsMark.cross;
    return notes.contains(index) ? KingsMark.note : KingsMark.empty;
  }

  int get kingCount => _kings.where((k) => k).length;

  /// Cell indexes of all kings.
  Iterable<int> get kings sync* {
    for (var i = 0; i < _kings.length; i++) {
      if (_kings[i]) yield i;
    }
  }

  /// Puts a king on [index] without rules or mistakes. For tests.
  void setKing(int index) => _kings[index] = true;

  /// Puts a note on an open cell or takes it off. False when the cell is
  /// not open.
  bool toggleNote(int row, int col) {
    if (solved || row < 0 || col < 0 || row >= size || col >= size) {
      return false;
    }
    final index = row * size + col;
    switch (markAt(row, col)) {
      case KingsMark.king || KingsMark.cross:
        return false;
      case KingsMark.empty:
        notes.add(index);
      case KingsMark.note:
        notes.remove(index);
    }
    return true;
  }

  /// The kings and notes as they stand, to [restore] later.
  KingsSnapshot snapshot() => (kings: List.of(_kings), notes: Set.of(notes));

  /// Puts a [snapshot] back. Mistakes and slips stay.
  void restore(KingsSnapshot snapshot) {
    _kings.setAll(0, snapshot.kings);
    notes
      ..clear()
      ..addAll(snapshot.notes);
  }

  /// Sets one row of the solution right and returns its cell, or null
  /// when every king is right: first a row with a wrong king, else an
  /// empty one. Costs no mistake.
  int? hint() {
    int right(int row) => row * size + puzzle.solution[row];
    bool isRight(int king) => king == right(king ~/ size);
    final wrong = kings.where((k) => !isRight(k)).firstOrNull;
    final row = wrong != null
        ? wrong ~/ size
        : Iterable<int>.generate(size)
              .where((r) => !_kings[right(r)])
              .firstOrNull;
    if (row == null) return null;
    _kings.fillRange(row * size, (row + 1) * size, false);
    _kings[right(row)] = true;
    return right(row);
  }

  /// Cell indexes of the kings that clash with at least one other king.
  Set<int> get clashingKings {
    final all = kings.toList();
    final clashing = <int>{};
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        if (kingsClash(puzzle, all[i], all[j])) {
          clashing
            ..add(all[i])
            ..add(all[j]);
        }
      }
    }
    return clashing;
  }

  /// True when [size] kings stand and no two of them clash.
  bool get solved => kingCount == size && clashingKings.isEmpty;

  /// Toggles a king on a cell. A king on a crossed cell still goes down,
  /// clashes and counts one mistake; taking any king off counts one
  /// mistake too. A [checked] board uses [_tapChecked] instead.
  KingsTapOutcome tap(int row, int col) {
    if (solved) return KingsTapOutcome.ignored;
    if (row < 0 || col < 0 || row >= size || col >= size) {
      return KingsTapOutcome.ignored;
    }
    final index = row * size + col;
    if (checked) return _tapChecked(row, col, index);
    if (_kings[index]) {
      _kings[index] = false;
      mistakes++;
      return KingsTapOutcome.cleared;
    }
    final clash = kings.any((k) => kingsClash(puzzle, index, k));
    _kings[index] = true;
    if (!clash) return KingsTapOutcome.king;
    mistakes++;
    return KingsTapOutcome.clash;
  }

  /// A tap on a [checked] board: a king of the solution goes down, any
  /// other cell is a slip. Kings never come off (they are always right),
  /// and a cell already crossed by a slip ignores the tap.
  KingsTapOutcome _tapChecked(int row, int col, int index) {
    if (_kings[index] || slipCells.contains(index)) {
      return KingsTapOutcome.ignored;
    }
    if (puzzle.solution[row] == col) {
      _kings[index] = true;
      return KingsTapOutcome.king;
    }
    slipCells.add(index);
    mistakes++;
    return KingsTapOutcome.slip;
  }
}
