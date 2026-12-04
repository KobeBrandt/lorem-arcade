/// Pure-Dart rules of Tile Tray: tiles in overlapping layers, side piles,
/// frozen tiles, the 7-slot tray and the two one-use tools.
library;

/// Slots in the tray. A full tray without a triple ends the level.
const int trayCapacity = 7;

/// How many tiles the "send back" tool takes out of the tray.
const int sendBackCount = 3;

/// Number of different tile symbols the painter can draw.
const int tileKindCount = 12;

/// One tile of a level. Positions are in half-tile units: a tile covers
/// `[x, x + 2) x [y, y + 2)`. A tile is covered when a tile still on the
/// board with a higher [z] overlaps it.
class TrayTile {
  const TrayTile({
    required this.kind,
    required this.x,
    required this.y,
    required this.z,
    this.pile = -1,
    this.thawAt = 0,
  });

  /// Symbol, 0 until [tileKindCount].
  final int kind;
  final int x;
  final int y;
  final int z;

  /// Index of the side pile the tile is stacked in, or -1 for the main
  /// pile. Only the top tile of a pile shows its symbol.
  final int pile;

  /// Frozen until this many triples were cleared; 0 is never frozen.
  final int thawAt;
}

/// A whole level as the generator builds it.
class TileTrayLevel {
  const TileTrayLevel({
    required this.tiles,
    required this.plan,
    required this.width,
    required this.height,
    this.undo = false,
    this.sendBack = false,
    this.shelfY = 0,
  });

  final List<TrayTile> tiles;

  /// Tile indices in an order that clears the level without tools.
  final List<int> plan;

  /// Board size in half-tile units, shelf row included.
  final int width;
  final int height;

  /// Whether the one-use Undo and "send back" tools are offered.
  final bool undo;
  final bool sendBack;

  /// Row (half units) where tiles sent back from the tray land.
  final int shelfY;
}

/// Where a tile is now.
enum TileSpot { board, tray, cleared }

/// What a tap on a tile did.
enum PickOutcome {
  /// The game is over, the tile is gone, or the tray is full.
  ignored,

  /// The tile is covered or frozen.
  blocked,

  /// The tile went into the tray.
  placed,

  /// The tile made a triple that cleared.
  cleared,
}

/// Stars for a win: 3 without tools, one less for each tool used.
int tileTrayStars(int toolsUsed) => (3 - toolsUsed).clamp(1, 3);

/// The play state of one level.
class TileTrayBoard {
  TileTrayBoard(this.level)
    : _spot = List.filled(level.tiles.length, TileSpot.board),
      _shelfX = List.filled(level.tiles.length, -1);

  final TileTrayLevel level;
  List<TileSpot> _spot;

  /// X (half units) on the shelf for tiles sent back, else -1.
  List<int> _shelfX;

  /// Tile indices in the tray, equal kinds next to each other.
  List<int> tray = [];
  int clears = 0;
  int moves = 0;
  bool undoUsed = false;
  bool sendBackUsed = false;

  _Snapshot? _before;

  List<TrayTile> get tiles => level.tiles;

  TileSpot spotOf(int i) => _spot[i];

  bool onShelf(int i) => _shelfX[i] >= 0;

  int get toolsUsed => (undoUsed ? 1 : 0) + (sendBackUsed ? 1 : 0);

  int get tilesLeft => _spot.where((s) => s != TileSpot.cleared).length;

  int get boardCount => _spot.where((s) => s == TileSpot.board).length;

  bool get won => tilesLeft == 0;

  bool get trayFull => tray.length >= trayCapacity;

  bool get canUndo => level.undo && !undoUsed && _before != null;

  bool get canSendBack => level.sendBack && !sendBackUsed && tray.isNotEmpty;

  bool get hasTools => canUndo || canSendBack;

  /// Tile position in half units; tiles sent back sit on the shelf.
  (int, int) posOf(int i) =>
      onShelf(i) ? (_shelfX[i], level.shelfY) : (tiles[i].x, tiles[i].y);

  int zOf(int i) => onShelf(i) ? 1000 : tiles[i].z;

  bool _overlap(int a, int b) {
    final (ax, ay) = posOf(a);
    final (bx, by) = posOf(b);
    return (ax - bx).abs() < 2 && (ay - by).abs() < 2;
  }

  /// True when a tile on the board lies on top of tile [i].
  bool covered(int i) {
    final z = zOf(i);
    for (var j = 0; j < tiles.length; j++) {
      if (j == i || _spot[j] != TileSpot.board) continue;
      if (zOf(j) > z && _overlap(i, j)) return true;
    }
    return false;
  }

  /// Triples still to clear before tile [i] thaws; 0 when it is not
  /// frozen (any more).
  int frozenFor(int i) =>
      onShelf(i) ? 0 : (tiles[i].thawAt - clears).clamp(0, 1 << 20);

  /// True when tile [i] is on the board and may be tapped now.
  bool free(int i) =>
      _spot[i] == TileSpot.board && !covered(i) && frozenFor(i) == 0;

  List<int> get freeTiles => [
    for (var i = 0; i < tiles.length; i++)
      if (free(i)) i,
  ];

  /// True when the player cannot move on without a tool.
  bool get stuck => !won && (trayFull || freeTiles.isEmpty);

  /// The tile on the board whose square holds the half-unit point
  /// ([hx], [hy]) and lies on top, or -1.
  int tileAt(double hx, double hy) {
    var best = -1;
    for (var i = 0; i < tiles.length; i++) {
      if (_spot[i] != TileSpot.board) continue;
      final (x, y) = posOf(i);
      if (hx < x || hx >= x + 2 || hy < y || hy >= y + 2) continue;
      if (best < 0 || zOf(i) > zOf(best)) best = i;
    }
    return best;
  }

  /// Moves tile [i] into the tray; three equal tiles clear.
  PickOutcome pick(int i) {
    if (i < 0 || i >= tiles.length || _spot[i] != TileSpot.board) {
      return PickOutcome.ignored;
    }
    if (won || trayFull) return PickOutcome.ignored;
    if (!free(i)) return PickOutcome.blocked;
    _before = _Snapshot(this);
    moves++;
    _spot[i] = TileSpot.tray;
    _shelfX[i] = -1;
    final kind = tiles[i].kind;
    final last = tray.lastIndexWhere((t) => tiles[t].kind == kind);
    tray.insert(last < 0 ? tray.length : last + 1, i);
    final same = tray.where((t) => tiles[t].kind == kind).toList();
    if (same.length < 3) return PickOutcome.placed;
    for (final t in same.take(3)) {
      tray.remove(t);
      _spot[t] = TileSpot.cleared;
    }
    clears++;
    return PickOutcome.cleared;
  }

  /// Takes back the last pick. Usable once.
  bool undo() {
    if (!canUndo) return false;
    _before!.restore(this);
    _before = null;
    undoUsed = true;
    return true;
  }

  /// Puts the first [sendBackCount] tiles of the tray on the shelf, free
  /// to pick again. Usable once.
  bool sendBack() {
    if (!canSendBack) return false;
    final back = tray.take(sendBackCount).toList();
    final n = back.length;
    final start = (level.width - n * 2) ~/ 2;
    for (var k = 0; k < n; k++) {
      tray.remove(back[k]);
      _spot[back[k]] = TileSpot.board;
      _shelfX[back[k]] = start + k * 2;
    }
    sendBackUsed = true;
    _before = null;
    return true;
  }
}

class _Snapshot {
  _Snapshot(TileTrayBoard b)
    : spot = List.of(b._spot),
      shelfX = List.of(b._shelfX),
      tray = List.of(b.tray),
      clears = b.clears,
      moves = b.moves;

  final List<TileSpot> spot;
  final List<int> shelfX;
  final List<int> tray;
  final int clears;
  final int moves;

  void restore(TileTrayBoard b) {
    b._spot = List.of(spot);
    b._shelfX = List.of(shelfX);
    b.tray = List.of(tray);
    b.clears = clears;
    b.moves = moves;
  }
}
