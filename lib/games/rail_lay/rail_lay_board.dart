/// Directions on the grid: north, east, south, west. A port mask has
/// bit `1 << direction` set for every side a piece of track leaves by.
const int railNorth = 0;
const int railEast = 1;
const int railSouth = 2;
const int railWest = 3;

/// Terrain codes of a cell. A station cell holds its color id (0 and up).
const int railOpen = -1;
const int railRock = -2;
const int railLake = -3;

/// The direction opposite [direction].
int railOpposite(int direction) => (direction + 2) % 4;

/// [mask] turned clockwise [turns] quarter turns.
int railRotate(int mask, int turns) {
  final t = turns % 4;
  return ((mask << t) | (mask >> (4 - t))) & 15;
}

/// The cell next to [cell] in [direction] on a [size] grid, or -1 off
/// the grid.
int railStep(int size, int cell, int direction) {
  final row = cell ~/ size, col = cell % size;
  return switch (direction) {
    railNorth => row > 0 ? cell - size : -1,
    railEast => col < size - 1 ? cell + 1 : -1,
    railSouth => row < size - 1 ? cell + size : -1,
    _ => col > 0 ? cell - 1 : -1,
  };
}

/// The track tiles. Each has one or two segments; the track in one
/// segment is joined, two segments of a [bridge] are not.
enum RailKind {
  /// North to south.
  straight([0x5], 2),

  /// North to east.
  curve([0x3], 4),

  /// East, south and west joined.
  tee([0xE], 4),

  /// All four sides joined.
  cross([0xF], 1),

  /// North-south passes over east-west without joining.
  bridge([0x5, 0xA], 1);

  const RailKind(this.baseSegments, this.rotations);

  /// Port masks of the segments before any turn.
  final List<int> baseSegments;

  /// Number of different looks when turned.
  final int rotations;
}

/// A tile with its turn, as it lies on the grid.
class RailPiece {
  const RailPiece(this.kind, [this.turns = 0]);

  final RailKind kind;
  final int turns;

  List<int> get segments => [
    for (final mask in kind.baseSegments) railRotate(mask, turns),
  ];

  /// All ports of all segments.
  int get ports => segments.fold(0, (a, b) => a | b);

  @override
  bool operator ==(Object other) =>
      other is RailPiece &&
      other.kind == kind &&
      other.turns % kind.rotations == turns % kind.rotations;

  @override
  int get hashCode => Object.hash(kind, turns % kind.rotations);
}

/// Where a tile of the queue goes in the known solution.
class RailPlacement {
  const RailPlacement(this.cell, this.turns);

  final int cell;
  final int turns;
}

/// One level: the grid, the tile queue and a known way to win.
class RailPuzzle {
  const RailPuzzle({
    required this.size,
    required this.terrain,
    required this.colors,
    required this.queue,
    required this.plan,
    required this.spares,
  });

  final int size;

  /// One code per cell: [railOpen], [railRock], [railLake] or a station
  /// color id.
  final List<int> terrain;

  /// Number of station pairs; colors are 0 to colors - 1.
  final int colors;

  /// The tiles in the order they are drawn.
  final List<RailKind> queue;

  /// Same length as [queue]: where each tile goes in the known solution,
  /// or null for a spare tile the solution never needs.
  final List<RailPlacement?> plan;

  /// Spare tiles at the end of the queue. Winning with this many tiles
  /// left gives 3 stars.
  final int spares;

  bool isStation(int cell) => terrain[cell] >= 0;
  bool isBlocked(int cell) =>
      terrain[cell] == railRock || terrain[cell] == railLake;
}

/// Who a segment of track belongs to.
const int railNoColor = -1;
const int railMixed = -2;

/// The track networks of a grid: which segments join which stations,
/// which lines are linked, clashes and closed loops.
class RailLayout {
  RailLayout(this.size, this.terrain, this.pieces, this.colors) {
    _build();
  }

  final int size;
  final List<int> terrain;
  final List<RailPiece?> pieces;
  final int colors;

  late final List<int> _parent;
  late final List<int> _rootColor;

  /// Number of colors whose stations are all on one clean network.
  int linked = 0;

  /// True when some network reaches stations of two colors.
  bool clash = false;

  /// Independent closed loops of track.
  int loops = 0;

  bool get solved => linked == colors && !clash;

  // Node ids: segment s of cell c is c * 3 + s, the station of c is c * 3 + 2.
  int _find(int x) {
    while (_parent[x] != x) {
      _parent[x] = _parent[_parent[x]];
      x = _parent[x];
    }
    return x;
  }

  void _union(int a, int b) {
    final ra = _find(a), rb = _find(b);
    if (ra != rb) _parent[ra] = rb;
  }

  void _build() {
    final n = size * size;
    _parent = List<int>.generate(n * 3, (i) => i);
    for (var cell = 0; cell < n; cell++) {
      final piece = pieces[cell];
      if (piece == null) continue;
      final segments = piece.segments;
      for (var s = 0; s < segments.length; s++) {
        for (var d = 0; d < 4; d++) {
          if (segments[s] & (1 << d) == 0) continue;
          final next = railStep(size, cell, d);
          if (next < 0) continue;
          if (terrain[next] >= 0) {
            _union(cell * 3 + s, next * 3 + 2);
            continue;
          }
          final other = pieces[next];
          // Each track-to-track join is seen from both cells; count it once.
          if (other == null || next < cell) continue;
          final back = 1 << railOpposite(d);
          final otherSegments = other.segments;
          for (var t = 0; t < otherSegments.length; t++) {
            if (otherSegments[t] & back == 0) continue;
            _union(cell * 3 + s, next * 3 + t);
          }
        }
      }
    }
    loops = _trackLoops();

    _rootColor = List<int>.filled(n * 3, railNoColor);
    for (var cell = 0; cell < n; cell++) {
      final color = terrain[cell];
      if (color < 0) continue;
      final root = _find(cell * 3 + 2);
      final had = _rootColor[root];
      if (had == railNoColor) {
        _rootColor[root] = color;
      } else if (had != color) {
        _rootColor[root] = railMixed;
        clash = true;
      }
    }
    for (var color = 0; color < colors; color++) {
      int? root;
      var ok = true;
      for (var cell = 0; cell < n && ok; cell++) {
        if (terrain[cell] != color) continue;
        final r = _find(cell * 3 + 2);
        root ??= r;
        if (r != root || _rootColor[r] != color) ok = false;
      }
      if (ok && root != null) linked++;
    }
  }

  /// Track-to-track joins that close a loop of track. Stations are left
  /// out, so two tracks into one station are not a loop.
  int _trackLoops() {
    final n = size * size;
    final parent = List<int>.generate(n * 3, (i) => i);
    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
      }
      return x;
    }

    var count = 0;
    for (var cell = 0; cell < n; cell++) {
      final piece = pieces[cell];
      if (piece == null) continue;
      final segments = piece.segments;
      for (var s = 0; s < segments.length; s++) {
        for (final d in const [railEast, railSouth]) {
          if (segments[s] & (1 << d) == 0) continue;
          final next = railStep(size, cell, d);
          if (next < 0) continue;
          final other = pieces[next];
          if (other == null) continue;
          final otherSegments = other.segments;
          for (var t = 0; t < otherSegments.length; t++) {
            if (otherSegments[t] & (1 << railOpposite(d)) == 0) continue;
            final a = find(cell * 3 + s), b = find(next * 3 + t);
            if (a == b) {
              count++;
            } else {
              parent[a] = b;
            }
          }
        }
      }
    }
    return count;
  }

  /// Color of the network of segment [segment] in [cell]: a color id,
  /// [railNoColor] when it reaches no station, or [railMixed].
  int segmentColor(int cell, int segment) =>
      _rootColor[_find(cell * 3 + segment)];

  /// Color of the network at the station in [cell].
  int stationColor(int cell) => _rootColor[_find(cell * 3 + 2)];

  /// True when every station of [color] is on one clean network.
  bool isLinked(int color) {
    int? root;
    for (var cell = 0; cell < size * size; cell++) {
      if (terrain[cell] != color) continue;
      final r = _find(cell * 3 + 2);
      root ??= r;
      if (r != root || _rootColor[r] != color) return false;
    }
    return root != null;
  }
}

/// What a tap on a cell did.
enum RailPlaceOutcome {
  /// Not an empty open cell, or the level is over.
  ignored,

  /// The tile went down.
  placed,

  /// The tile went down and linked one more line.
  linked,

  /// The tile joined two lines of different colors; the level is lost.
  clash,
}

/// Stars for a won level: tiles left in the queue plus closed loops,
/// against the [spares] the level gives. All spares (or more) left is
/// 3 stars, one short is 2, more is 1.
int railStars(int tilesLeft, int loops, int spares) {
  final saved = tilesLeft + loops;
  if (saved >= spares) return 3;
  if (saved >= spares - 1) return 2;
  return 1;
}

/// One level in play: the tiles laid, the queue position, the turn of
/// the tile in hand and the free skip.
class RailBoard {
  RailBoard(this.puzzle)
    : pieces = List<RailPiece?>.filled(puzzle.size * puzzle.size, null) {
    _layout = RailLayout(puzzle.size, puzzle.terrain, pieces, puzzle.colors);
  }

  /// How many tiles after the one in hand the player can see.
  static const int preview = 2;

  final RailPuzzle puzzle;
  final List<RailPiece?> pieces;

  late RailLayout _layout;
  RailLayout get layout => _layout;

  /// Index of the tile in hand in the queue.
  int index = 0;

  /// Turn of the tile in hand.
  int turns = 0;

  /// Free skips left: a skip throws the tile in hand away.
  int skipsLeft = 1;

  /// Why the level was lost, or null.
  String? lostReason;

  int get size => puzzle.size;
  bool get won => _layout.solved;
  bool get over => won || lostReason != null;

  /// Tiles not drawn yet, the one in hand included.
  int get tilesLeft => puzzle.queue.length - index;

  RailKind? get current =>
      index < puzzle.queue.length ? puzzle.queue[index] : null;

  /// The tile in hand with its turn, or null when the queue is empty.
  RailPiece? get hand {
    final kind = current;
    return kind == null ? null : RailPiece(kind, turns);
  }

  /// The next [preview] tiles after the one in hand.
  List<RailKind> get upcoming => [
    for (
      var i = index + 1;
      i < puzzle.queue.length && i <= index + preview;
      i++
    )
      puzzle.queue[i],
  ];

  bool canPlace(int cell) =>
      cell >= 0 &&
      cell < pieces.length &&
      puzzle.terrain[cell] == railOpen &&
      pieces[cell] == null;

  /// Turns the tile in hand a quarter turn clockwise.
  bool rotate() {
    final kind = current;
    if (over || kind == null) return false;
    turns = (turns + 1) % kind.rotations;
    return kind.rotations > 1;
  }

  /// Lays the tile in hand on [cell] with its turn.
  RailPlaceOutcome place(int cell) {
    final kind = current;
    if (over || kind == null || !canPlace(cell)) {
      return RailPlaceOutcome.ignored;
    }
    final before = _layout.linked;
    pieces[cell] = RailPiece(kind, turns);
    _layout = RailLayout(puzzle.size, puzzle.terrain, pieces, puzzle.colors);
    _advance();
    if (_layout.clash) {
      lostReason = 'Two lines ran into each other';
      return RailPlaceOutcome.clash;
    }
    _checkStuck();
    return _layout.linked > before
        ? RailPlaceOutcome.linked
        : RailPlaceOutcome.placed;
  }

  /// Throws the tile in hand away, once per level.
  bool skip() {
    if (over || current == null || skipsLeft <= 0) return false;
    skipsLeft--;
    _advance();
    _checkStuck();
    return true;
  }

  void _advance() {
    index++;
    turns = 0;
  }

  void _checkStuck() {
    if (won) return;
    if (current == null) {
      lostReason = 'Out of track';
    } else if (skipsLeft <= 0 && !pieces.indexed.any((e) => canPlace(e.$1))) {
      lostReason = 'No room left for track';
    }
  }
}
