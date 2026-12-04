/// Pure rules of Glyph Glow, a picture-logic puzzle: the numbers beside
/// each row and above each column give the runs of lit cells in that
/// line, in order. No Flutter in here, so the generator, solver and
/// tests can use it directly.
library;

/// Cell value for an unlit (blank) cell in a solution.
const int glyphBlank = 0;

/// Most inks a level can use; ink values run from 1 to this.
const int glyphMaxInks = 3;

/// One run of [length] lit cells of ink [ink] (1-based) in a line.
class GlyphClue {
  const GlyphClue(this.length, this.ink);

  final int length;
  final int ink;

  @override
  bool operator ==(Object other) =>
      other is GlyphClue && other.length == length && other.ink == ink;

  @override
  int get hashCode => Object.hash(length, ink);

  @override
  String toString() => ink == 1 ? '$length' : '$length/$ink';
}

/// The runs of [line], a list of cell values ([glyphBlank] or an ink).
/// Two runs of different inks may touch; runs of the same ink always
/// have a blank between them.
List<GlyphClue> glyphLineClues(List<int> line) {
  final clues = <GlyphClue>[];
  var i = 0;
  while (i < line.length) {
    final ink = line[i];
    if (ink == glyphBlank) {
      i++;
      continue;
    }
    var end = i;
    while (end < line.length && line[end] == ink) {
      end++;
    }
    clues.add(GlyphClue(end - i, ink));
    i = end;
  }
  return clues;
}

/// A finished picture and its clues. [solution] holds [rows] * [cols]
/// values, row by row: [glyphBlank] or an ink from 1 to [inks].
class GlyphPuzzle {
  GlyphPuzzle({
    required this.cols,
    required this.rows,
    required this.inks,
    required this.solution,
  }) : rowClues = [
         for (var r = 0; r < rows; r++)
           glyphLineClues(solution.sublist(r * cols, (r + 1) * cols)),
       ],
       colClues = [
         for (var c = 0; c < cols; c++)
           glyphLineClues([
             for (var r = 0; r < rows; r++) solution[r * cols + c],
           ]),
       ];

  final int cols;
  final int rows;

  /// Number of inks, 1 to [glyphMaxInks].
  final int inks;
  final List<int> solution;

  /// Runs of each row (left to right) and each column (top to bottom).
  final List<List<GlyphClue>> rowClues;
  final List<List<GlyphClue>> colClues;

  int get cellCount => cols * rows;

  /// Lit cells in the picture.
  int get litCount => solution.where((v) => v != glyphBlank).length;

  int index(int row, int col) => row * cols + col;

  int valueAt(int row, int col) => solution[index(row, col)];

  /// Most runs in any row, so the painter knows how wide the clues get.
  int get widestRowClue => rowClues.fold(
    1,
    (most, clues) => clues.length > most ? clues.length : most,
  );

  /// Most runs in any column.
  int get tallestColClue => colClues.fold(
    1,
    (most, clues) => clues.length > most ? clues.length : most,
  );
}

/// What the player did with one cell.
enum GlyphOutcome {
  /// The cell was already known, or the level is over.
  ignored,

  /// Right guess: the cell is lit (or crossed) as it should be.
  right,

  /// Wrong guess: the cell shows its true value and counts as a slip.
  slip,

  /// Right or wrong, this move found the last lit cell.
  solved,
}

/// The player's board: every cell is unknown until the player lights it
/// or crosses it out. Each move is checked at once: a wrong one costs a
/// slip and the cell shows its true value, so the board never holds a
/// mistake and the level can always be finished.
class GlyphBoard {
  GlyphBoard(this.puzzle) : _cells = List.filled(puzzle.cellCount, null);

  final GlyphPuzzle puzzle;

  /// Known value of each cell, or null while unknown.
  final List<int?> _cells;

  /// Cells a slip revealed, drawn with a red ring.
  final Set<int> slipCells = {};

  int _found = 0;

  /// Wrong moves so far.
  int get slips => slipCells.length;

  /// Lit cells found so far.
  int get found => _found;

  bool get solved => _found == puzzle.litCount;

  /// Known value at [row], [col], or null while unknown.
  int? at(int row, int col) => _cells[puzzle.index(row, col)];

  bool isKnown(int row, int col) => at(row, col) != null;

  /// True once every lit cell of [row] is found.
  bool rowDone(int row) =>
      _lineDone([for (var c = 0; c < puzzle.cols; c++) puzzle.index(row, c)]);

  /// True once every lit cell of [col] is found.
  bool colDone(int col) =>
      _lineDone([for (var r = 0; r < puzzle.rows; r++) puzzle.index(r, col)]);

  bool _lineDone(List<int> cells) =>
      cells.every((i) => puzzle.solution[i] == glyphBlank || _cells[i] != null);

  /// Marks [row], [col] as [value]: an ink to light it, or [glyphBlank]
  /// to cross it out. A finished row or column crosses out its other
  /// cells on its own, and so does the whole board once solved.
  GlyphOutcome mark(int row, int col, int value) {
    if (solved || row < 0 || col < 0) return GlyphOutcome.ignored;
    if (row >= puzzle.rows || col >= puzzle.cols) return GlyphOutcome.ignored;
    final i = puzzle.index(row, col);
    if (_cells[i] != null) return GlyphOutcome.ignored;
    final truth = puzzle.solution[i];
    _cells[i] = truth;
    if (truth != value) slipCells.add(i);
    if (truth != glyphBlank) {
      _found++;
      _crossDoneLines(row, col);
    }
    if (solved) {
      _crossAll();
      return GlyphOutcome.solved;
    }
    return truth == value ? GlyphOutcome.right : GlyphOutcome.slip;
  }

  void _crossDoneLines(int row, int col) {
    if (rowDone(row)) {
      for (var c = 0; c < puzzle.cols; c++) {
        _cells[puzzle.index(row, c)] ??= glyphBlank;
      }
    }
    if (colDone(col)) {
      for (var r = 0; r < puzzle.rows; r++) {
        _cells[puzzle.index(r, col)] ??= glyphBlank;
      }
    }
  }

  void _crossAll() {
    for (var i = 0; i < _cells.length; i++) {
      _cells[i] ??= glyphBlank;
    }
  }
}

/// Slips that still earn three stars.
const int glyphPerfectSlips = 0;

/// Most slips that still earn two stars.
const int glyphGoodSlips = 2;

/// Stars for a solve with [slips] wrong moves: three for none, two for
/// one or two, else one.
int glyphStars(int slips) {
  if (slips <= glyphPerfectSlips) return 3;
  if (slips <= glyphGoodSlips) return 2;
  return 1;
}
