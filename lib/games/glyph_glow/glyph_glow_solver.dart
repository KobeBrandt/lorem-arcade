import 'glyph_glow_model.dart';

/// A cell's possible values as bits: bit 0 for blank, bit k for ink k.
int _bit(int value) => 1 << value;

/// The value of a [mask] with exactly one bit, or -1.
int _single(int mask) {
  if (mask == 0 || mask & (mask - 1) != 0) return -1;
  var value = 0;
  while (mask > 1) {
    mask >>= 1;
    value++;
  }
  return value;
}

/// Narrows one line: [masks] hold the possible values of each cell (see
/// [_bit]). Returns the masks that stay possible under [clues], or null
/// when no way to place the runs fits.
///
/// It finds every placement at once with two passes over (cell, run)
/// states: [_LineFit.can] says if runs j.. fit from cell i on, and the
/// forward pass collects the values each cell takes in a fitting
/// placement.
List<int>? solveGlyphLine(List<GlyphClue> clues, List<int> masks) {
  final fit = _LineFit(clues, masks);
  if (!fit.can(0, 0)) return null;
  return fit.collect();
}

class _LineFit {
  _LineFit(this.clues, this.masks)
    : n = masks.length,
      m = clues.length,
      _memo = List.generate(
        masks.length + 2,
        (_) => List.filled(clues.length + 1, null),
      );

  final List<GlyphClue> clues;
  final List<int> masks;
  final int n;
  final int m;
  final List<List<bool?>> _memo;

  bool _allows(int i, int value) => masks[i] & _bit(value) != 0;

  bool _blankFrom(int i) {
    for (var k = i; k < n; k++) {
      if (!_allows(k, glyphBlank)) return false;
    }
    return true;
  }

  /// True when run [j] fits on cells i.. of its ink.
  bool _runFits(int i, int j) {
    final clue = clues[j];
    if (i + clue.length > n) return false;
    for (var k = i; k < i + clue.length; k++) {
      if (!_allows(k, clue.ink)) return false;
    }
    return true;
  }

  /// True when run [j] needs a blank after it: the next run shares its ink.
  bool _needsGap(int j) => j + 1 < m && clues[j + 1].ink == clues[j].ink;

  /// The state after placing run [j] at cell [i], or null if it does not fit.
  int? _afterRun(int i, int j) {
    if (!_runFits(i, j)) return null;
    final after = i + clues[j].length;
    if (!_needsGap(j)) return can(after, j + 1) ? after : null;
    if (after >= n || !_allows(after, glyphBlank)) return null;
    return can(after + 1, j + 1) ? after + 1 : null;
  }

  bool _blankStep(int i, int j) =>
      i < n && _allows(i, glyphBlank) && can(i + 1, j);

  /// True when runs [j] and later fit on cells [i] and later.
  bool can(int i, int j) {
    if (j == m) return _blankFrom(i);
    if (i >= n) return false;
    final known = _memo[i][j];
    if (known != null) return known;
    final result = _blankStep(i, j) || _afterRun(i, j) != null;
    _memo[i][j] = result;
    return result;
  }

  List<int> collect() {
    final seen = List.filled(n, 0);
    final reach = List.generate(n + 2, (_) => List.filled(m + 1, false));
    reach[0][0] = true;
    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= m; j++) {
        if (!reach[i][j] || !can(i, j)) continue;
        if (j == m) {
          for (var k = i; k < n; k++) {
            seen[k] |= _bit(glyphBlank);
          }
          continue;
        }
        if (_blankStep(i, j)) {
          seen[i] |= _bit(glyphBlank);
          reach[i + 1][j] = true;
        }
        final next = _afterRun(i, j);
        if (next == null) continue;
        final end = i + clues[j].length;
        for (var k = i; k < end; k++) {
          seen[k] |= _bit(clues[j].ink);
        }
        if (next > end) seen[end] |= _bit(glyphBlank);
        reach[next][j + 1] = true;
      }
    }
    return [for (var k = 0; k < n; k++) masks[k] & seen[k]];
  }
}

/// Solves a picture by line logic alone: it narrows rows and columns one
/// at a time until nothing changes. Returns the picture when that fixes
/// every cell, which also proves it is the only solution and that it
/// needs no guessing. Returns null when the lines get stuck or clash.
List<int>? solveGlyphByLines({
  required int cols,
  required int rows,
  required int inks,
  required List<List<GlyphClue>> rowClues,
  required List<List<GlyphClue>> colClues,
}) {
  final all = (1 << (inks + 1)) - 1;
  final masks = List.filled(cols * rows, all);
  final rowDirty = List.filled(rows, true);
  final colDirty = List.filled(cols, true);
  var changed = true;
  while (changed) {
    changed = false;
    for (var r = 0; r < rows; r++) {
      if (!rowDirty[r]) continue;
      rowDirty[r] = false;
      final cells = [for (var c = 0; c < cols; c++) r * cols + c];
      final touched = _narrow(rowClues[r], masks, cells);
      if (touched == null) return null;
      for (final c in touched) {
        colDirty[c] = true;
        changed = true;
      }
    }
    for (var c = 0; c < cols; c++) {
      if (!colDirty[c]) continue;
      colDirty[c] = false;
      final cells = [for (var r = 0; r < rows; r++) r * cols + c];
      final touched = _narrow(colClues[c], masks, cells);
      if (touched == null) return null;
      for (final r in touched) {
        rowDirty[r] = true;
        changed = true;
      }
    }
  }
  final values = [for (final mask in masks) _single(mask)];
  return values.contains(-1) ? null : values;
}

/// Narrows the line of [cells] in [masks]. Returns the positions in the
/// line that changed, or null on a clash.
List<int>? _narrow(List<GlyphClue> clues, List<int> masks, List<int> cells) {
  final before = [for (final i in cells) masks[i]];
  final after = solveGlyphLine(clues, before);
  if (after == null) return null;
  final touched = <int>[];
  for (var k = 0; k < cells.length; k++) {
    if (after[k] == 0) return null;
    if (after[k] != before[k]) {
      masks[cells[k]] = after[k];
      touched.add(k);
    }
  }
  return touched;
}
