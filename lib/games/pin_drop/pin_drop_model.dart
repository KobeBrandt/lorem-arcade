/// Pin Drop rules: a vault of cells with loose grains that fall one cell
/// per step. Pure Dart, deterministic, no screen sizes.
library;

/// Static content of a vault cell.
enum Tile {
  empty,
  wall,

  /// A weak wall that a blast breaks.
  crack,

  /// The cart. A grain that moves in is collected.
  cart,
}

/// A loose grain.
enum Grain {
  gold,
  lava,
  water,
  sand,

  /// Cooled lava. Harmless.
  stone,

  /// Blows up when it touches lava.
  bomb;

  bool get liquid => this == lava || this == water;
}

/// A sliding bar that holds what lies on it. Pulling it opens cells
/// [left] to [right] of [row].
class Pin {
  Pin(this.id, this.row, this.left, this.right, {required this.handleRight});

  final int id;
  final int row;
  final int left;
  final int right;

  /// The handle sticks out on the right (else the left) side.
  final bool handleRight;

  bool pulled = false;

  /// Game clock when it was pulled, for the slide-out animation.
  double pulledAt = 0;
}

/// One grain in the vault, at cell [x], [y]. [px], [py] trail behind for
/// smooth drawing.
class Particle {
  Particle(this.id, this.kind, this.x, this.y)
    : px = x.toDouble(),
      py = y.toDouble(),
      dir = id.isEven ? 1 : -1;

  final int id;
  Grain kind;
  int x;
  int y;
  double px;
  double py;

  /// Preferred side for sliding and flowing: 1 or -1.
  int dir;
  bool alive = true;
  int _stamp = -1;
}

/// Something worth an effect or a sound.
enum VaultEventKind { steam, melt, blast, collect, splash, burn, boom }

class VaultEvent {
  const VaultEvent(this.kind, this.x, this.y);

  final VaultEventKind kind;
  final double x;
  final double y;
}

/// How a vault ended, if it did.
enum VaultEnd {
  none,
  won,

  /// Lava reached the cart.
  burned,

  /// A bomb reached the cart.
  blown,

  /// Not enough gold can reach the cart any more.
  short,
}

/// Stars for [collected] of [total] gold: 3 from 90%, 2 from 75%, else 1.
int pinDropStars(int collected, int total) {
  if (total <= 0) return 3;
  if (collected * 10 >= total * 9) return 3;
  if (collected * 4 >= total * 3) return 2;
  return 1;
}

/// The playing field: tiles, pins and grains.
class Vault {
  Vault({
    required this.cols,
    required this.rows,
    required List<Tile> tiles,
    required this.pins,
    required List<(int, int, Grain)> grains,
    required this.shaftBottom,
    required this.need,
  }) : tiles = List.of(tiles),
       _pinAt = List.filled(cols * rows, -1),
       grid = List.filled(cols * rows, null) {
    for (final pin in pins) {
      for (var x = pin.left; x <= pin.right; x++) {
        _pinAt[pin.row * cols + x] = pin.id;
      }
    }
    for (final (x, y, kind) in grains) {
      final p = Particle(particles.length, kind, x, y);
      particles.add(p);
      grid[y * cols + x] = p;
    }
    totalGold = particles.where((p) => p.kind == Grain.gold).length;
  }

  /// Steps per second of the fixed time step.
  static const double stepsPerSecond = 30;

  /// Cells a flowing liquid looks sideways for a drop.
  static const int flowReach = 4;

  /// Blast radius squared, in cells.
  static const int blastRadius2 = 5;

  final int cols;
  final int rows;
  final List<Tile> tiles;
  final List<Pin> pins;
  final List<int> _pinAt;
  final List<Particle?> grid;
  final List<Particle> particles = [];

  /// Last row of the shafts (the exit pins). Gold below it is in the
  /// funnel and can never be pulled free again.
  final int shaftBottom;

  /// Gold needed in the cart to win.
  final int need;

  late final int totalGold;
  int collected = 0;
  int lost = 0;
  bool burned = false;
  bool blown = false;
  int steps = 0;
  int quiet = 0;

  /// Events since the game last drained them.
  final List<VaultEvent> events = [];

  Tile tileAt(int x, int y) => tiles[y * cols + x];

  bool inside(int x, int y) => x >= 0 && y >= 0 && x < cols && y < rows;

  /// Wall, crack or a pin still in.
  bool solidAt(int x, int y) {
    if (!inside(x, y)) return true;
    final t = tiles[y * cols + x];
    return t == Tile.wall || t == Tile.crack || _pinAt[y * cols + x] >= 0;
  }

  bool openAt(int x, int y) => !solidAt(x, y) && grid[y * cols + x] == null;

  Particle? at(int x, int y) => inside(x, y) ? grid[y * cols + x] : null;

  bool get settled => quiet >= 2;

  int get pinsLeft => pins.where((p) => !p.pulled).length;

  int get goldInShafts =>
      particles.where((p) => p.kind == Grain.gold && p.y <= shaftBottom).length;

  /// Pulls pin [id]. False when it was already out.
  bool pull(int id, [double clock = 0]) {
    final pin = pins[id];
    if (pin.pulled) return false;
    pin.pulled = true;
    pin.pulledAt = clock;
    for (var x = pin.left; x <= pin.right; x++) {
      _pinAt[pin.row * cols + x] = -1;
    }
    quiet = 0;
    return true;
  }

  VaultEnd get end {
    if (burned) return VaultEnd.burned;
    if (blown) return VaultEnd.blown;
    if (!settled) return VaultEnd.none;
    final inShafts = goldInShafts;
    if (collected + inShafts < need) return VaultEnd.short;
    if (inShafts == 0 || pinsLeft == 0) {
      return collected >= need ? VaultEnd.won : VaultEnd.short;
    }
    return VaultEnd.none;
  }

  int get stars => pinDropStars(collected, totalGold);

  /// One fixed step: every grain moves at most one cell, then lava reacts.
  void step() {
    steps++;
    var changed = false;
    final leftFirst = steps.isEven;
    for (var y = rows - 1; y >= 0; y--) {
      for (var i = 0; i < cols; i++) {
        final x = leftFirst ? i : cols - 1 - i;
        final p = grid[y * cols + x];
        if (p == null || p._stamp == steps) continue;
        if (_move(p)) changed = true;
      }
    }
    if (_react()) changed = true;
    particles.removeWhere((p) => !p.alive);
    quiet = changed ? 0 : quiet + 1;
  }

  bool _move(Particle p) {
    final x = p.x;
    final y = p.y;
    final swap = !p.kind.liquid;
    if (_tryTo(p, x, y + 1, swap)) return true;
    final d = p.dir;
    if (_tryDiagonal(p, d, swap) || _tryDiagonal(p, -d, swap)) {
      return true;
    }
    if (!p.kind.liquid) return false;
    for (final side in [d, -d]) {
      if (_flowsTo(x, y, side)) {
        p.dir = side;
        _moveTo(p, x + side, y);
        return true;
      }
    }
    return false;
  }

  bool _tryDiagonal(Particle p, int d, bool swap) {
    if (solidAt(p.x + d, p.y)) return false;
    if (!_tryTo(p, p.x + d, p.y + 1, swap)) return false;
    p.dir = d;
    return true;
  }

  bool _tryTo(Particle p, int x, int y, bool swap) {
    if (solidAt(x, y)) return false;
    final other = grid[y * cols + x];
    if (other == null) {
      _moveTo(p, x, y);
      return true;
    }
    if (!swap || !other.kind.liquid) return false;
    final ox = p.x;
    final oy = p.y;
    grid[y * cols + x] = p;
    grid[oy * cols + ox] = other;
    other
      ..x = ox
      ..y = oy
      .._stamp = steps;
    p
      ..x = x
      ..y = y
      .._stamp = steps;
    return true;
  }

  /// A liquid at [x], [y] flows toward [side] when a drop lies within
  /// [flowReach] free cells.
  bool _flowsTo(int x, int y, int side) {
    for (var k = 1; k <= flowReach; k++) {
      final cx = x + side * k;
      if (!openAt(cx, y)) return false;
      if (openAt(cx, y + 1)) return true;
    }
    return false;
  }

  void _moveTo(Particle p, int x, int y) {
    grid[p.y * cols + p.x] = null;
    p
      ..x = x
      ..y = y
      .._stamp = steps;
    if (tiles[y * cols + x] == Tile.cart) {
      _collect(p);
    } else {
      grid[y * cols + x] = p;
    }
  }

  void _collect(Particle p) {
    p.alive = false;
    final ev = switch (p.kind) {
      Grain.gold => VaultEventKind.collect,
      Grain.lava => VaultEventKind.burn,
      Grain.bomb => VaultEventKind.boom,
      _ => VaultEventKind.splash,
    };
    if (p.kind == Grain.gold) collected++;
    if (p.kind == Grain.lava) burned = true;
    if (p.kind == Grain.bomb) blown = true;
    events.add(VaultEvent(ev, p.x.toDouble(), p.y.toDouble()));
  }

  void _remove(Particle p) {
    if (!p.alive) return;
    p.alive = false;
    grid[p.y * cols + p.x] = null;
    if (p.kind == Grain.gold) lost++;
  }

  static const List<(int, int)> _near = [(0, 1), (0, -1), (1, 0), (-1, 0)];

  bool _react() {
    var any = false;
    for (final p in List.of(particles)) {
      if (!p.alive || p.kind != Grain.lava) continue;
      final around = [
        for (final (dx, dy) in _near)
          if (at(p.x + dx, p.y + dy) case final n? when n.alive) n,
      ];
      final bomb = around.where((n) => n.kind == Grain.bomb).firstOrNull;
      if (bomb != null) {
        _blast(bomb.x, bomb.y);
        any = true;
        continue;
      }
      if (around.any((n) => n.kind == Grain.water)) {
        p.kind = Grain.stone;
        events.add(VaultEvent(VaultEventKind.steam, p.px, p.py));
        any = true;
        continue;
      }
      for (final n in around.where((n) => n.kind == Grain.gold)) {
        _remove(n);
        events.add(VaultEvent(VaultEventKind.melt, n.px, n.py));
        any = true;
      }
    }
    return any;
  }

  void _blast(int cx, int cy) {
    events.add(VaultEvent(VaultEventKind.blast, cx.toDouble(), cy.toDouble()));
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        if (dx * dx + dy * dy > blastRadius2) continue;
        final x = cx + dx;
        final y = cy + dy;
        if (!inside(x, y)) continue;
        if (tiles[y * cols + x] == Tile.crack) {
          tiles[y * cols + x] = Tile.empty;
        }
        final p = grid[y * cols + x];
        if (p != null) _remove(p);
      }
    }
  }
}
