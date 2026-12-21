import 'dart:typed_data';
import 'dart:ui';

/// The outline of some cells of a grid as one smooth path, so sand, water
/// and rock look poured instead of stacked from squares. Tracing runs
/// only when the cells or the layout changed.
class CellShape {
  CellShape(this.cols, this.rows)
    : _mask = Uint8List(cols * rows),
      _next = Uint8List(cols * rows),
      _edges = Uint8List((cols + 1) * (rows + 1));

  final int cols;
  final int rows;

  Uint8List _mask;
  Uint8List _next;

  /// Per corner of the grid, one bit for each direction an edge leaves in.
  final Uint8List _edges;

  Path _path = Path();
  Offset _origin = Offset.infinite;
  double _cell = 0;

  /// Traces done so far, for tests.
  int traces = 0;

  // Directions clockwise from east, so a right turn is one more. The
  // cells lie on the right of every edge.
  static const List<int> _dx = [1, 0, -1, 0];
  static const List<int> _dy = [0, 1, 0, -1];

  /// The path around every cell with [inside], for a grid with its top
  /// left on [origin] and cells of [cell].
  Path of(bool Function(int index) inside, Offset origin, double cell) {
    var same = origin == _origin && cell == _cell;
    for (var i = 0; i < _next.length; i++) {
      final value = inside(i) ? 1 : 0;
      if (_mask[i] != value) same = false;
      _next[i] = value;
    }
    if (same) return _path;
    final old = _mask;
    _mask = _next;
    _next = old;
    _origin = origin;
    _cell = cell;
    traces++;
    return _path = _trace();
  }

  bool _on(int x, int y) =>
      x >= 0 && y >= 0 && x < cols && y < rows && _mask[y * cols + x] == 1;

  int _corner(int x, int y) => y * (cols + 1) + x;

  Path _trace() {
    _edges.fillRange(0, _edges.length, 0);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if (!_on(x, y)) continue;
        if (!_on(x, y - 1)) _edges[_corner(x, y)] |= 1;
        if (!_on(x + 1, y)) _edges[_corner(x + 1, y)] |= 2;
        if (!_on(x, y + 1)) _edges[_corner(x + 1, y + 1)] |= 4;
        if (!_on(x - 1, y)) _edges[_corner(x, y + 1)] |= 8;
      }
    }
    final path = Path();
    for (var i = 0; i < _edges.length; i++) {
      while (_edges[i] != 0) {
        _loop(path, i % (cols + 1), i ~/ (cols + 1));
      }
    }
    return path;
  }

  /// Follows one outline from the corner ([x], [y]) back to its start. A
  /// turn becomes a curve from the middle of one edge to the next.
  void _loop(Path path, int x, int y) {
    var dir = 0;
    while (_edges[_corner(x, y)] & (1 << dir) == 0) {
      dir++;
    }
    final first = dir;
    final startX = x, startY = y;
    final start = _middle(x, y, dir);
    path.moveTo(start.dx, start.dy);
    do {
      x += _dx[dir];
      y += _dy[dir];
      final next = _turn(x, y, dir);
      final to = _middle(x, y, next);
      if (next == dir) {
        path.lineTo(to.dx, to.dy);
      } else {
        final corner = _point(x, y);
        path.quadraticBezierTo(corner.dx, corner.dy, to.dx, to.dy);
      }
      dir = next;
      _edges[_corner(x, y)] &= ~(1 << dir);
    } while (x != startX || y != startY || dir != first);
    path.close();
  }

  /// The way on from a corner: right first, which keeps cells that touch
  /// only at a corner apart.
  int _turn(int x, int y, int dir) {
    for (final turn in const [1, 0, 3]) {
      final next = (dir + turn) % 4;
      if (_edges[_corner(x, y)] & (1 << next) != 0) return next;
    }
    return dir;
  }

  Offset _point(num x, num y) =>
      Offset(_origin.dx + x * _cell, _origin.dy + y * _cell);

  Offset _middle(int x, int y, int dir) =>
      _point(x + _dx[dir] / 2, y + _dy[dir] / 2);
}
