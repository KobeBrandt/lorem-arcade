/// Rules of Bolt Out, in pure Dart.
///
/// The board is a grid of bolt points. Plates are rectangles over those
/// points, stacked bottom first. Each bolt holds one plate at one point.
/// A plate covers every point inside its rectangle, so a bolt of a lower
/// plate under it cannot come out.
library;

/// Bolts per toolbox.
const int boltsPerBox = 3;

/// Toolboxes open at the same time.
const int boxSlots = 2;

/// Slots in the spare tray. A full tray loses.
const int traySlots = 5;

/// Stars of a won level from the most bolts the spare tray held at once:
/// 3 for at most 2, 2 for 3, 1 for more.
int boltOutStars(int trayPeak) {
  if (trayPeak <= 2) return 3;
  if (trayPeak <= 3) return 2;
  return 1;
}

/// One metal plate. Its corners sit half a cell outside the bolt points
/// [x0]..[x1] and [y0]..[y1].
class BoltPlate {
  const BoltPlate({
    required this.x0,
    required this.y0,
    required this.x1,
    required this.y1,
    required this.tint,
    this.pivot = false,
    this.glass = false,
  });

  final int x0;
  final int y0;
  final int x1;
  final int y1;

  /// Index into the plate tints of the painter.
  final int tint;

  /// Swings down on its last bolt and stops covering anything.
  final bool pivot;

  /// See-through, but still covers like any plate.
  final bool glass;

  bool covers(int x, int y) => x >= x0 && x <= x1 && y >= y0 && y <= y1;

  BoltPlate copyWith({bool? pivot, bool? glass}) => BoltPlate(
    x0: x0,
    y0: y0,
    x1: x1,
    y1: y1,
    tint: tint,
    pivot: pivot ?? this.pivot,
    glass: glass ?? this.glass,
  );
}

/// One bolt: holds [plate] at point ([x], [y]).
class BoltSpec {
  const BoltSpec({
    required this.plate,
    required this.x,
    required this.y,
    required this.color,
    this.locked = false,
    this.key = false,
  });

  final int plate;
  final int x;
  final int y;

  /// Color id; it goes into a toolbox of the same color.
  final int color;

  /// Stays in until every [key] bolt is out.
  final bool locked;

  /// Taking it out opens the locked bolts.
  final bool key;

  BoltSpec copyWith({int? color, bool? locked, bool? key}) => BoltSpec(
    plate: plate,
    x: x,
    y: y,
    color: color ?? this.color,
    locked: locked ?? this.locked,
    key: key ?? this.key,
  );
}

/// A level: the board, the plates (bottom first), the bolts, the order
/// the toolboxes come in, and a winning plan.
class BoltOutLevel {
  const BoltOutLevel({
    required this.cols,
    required this.rows,
    required this.plates,
    required this.bolts,
    required this.boxes,
    required this.plan,
  });

  /// Bolt points across and down.
  final int cols;
  final int rows;

  /// Bottom plate first.
  final List<BoltPlate> plates;
  final List<BoltSpec> bolts;

  /// Color of each toolbox, in the order they arrive.
  final List<int> boxes;

  /// Bolt ids in an order that wins with at most 2 bolts in the tray.
  final List<int> plan;
}

/// Something that happened on a tap, in order. The game turns these into
/// animations.
sealed class BoltEvent {
  const BoltEvent();
}

class BoltToBox extends BoltEvent {
  const BoltToBox(this.bolt, this.slot, this.index);
  final int bolt;
  final int slot;
  final int index;
}

class BoltToTray extends BoltEvent {
  const BoltToTray(this.bolt, this.tray);
  final int bolt;
  final int tray;
}

class TrayToBox extends BoltEvent {
  const TrayToBox(this.bolt, this.tray, this.slot, this.index);
  final int bolt;
  final int tray;
  final int slot;
  final int index;
}

class BoxDone extends BoltEvent {
  const BoxDone(this.slot, this.color);
  final int slot;
  final int color;
}

class BoxArrive extends BoltEvent {
  const BoxArrive(this.slot, this.color);
  final int slot;
  final int color;
}

class PlateFell extends BoltEvent {
  const PlateFell(this.plate);
  final int plate;
}

class PlateSwing extends BoltEvent {
  const PlateSwing(this.plate, this.bolt);
  final int plate;

  /// The bolt it hangs on.
  final int bolt;
}

class LocksOpened extends BoltEvent {
  const LocksOpened();
}

/// An open toolbox.
class OpenBox {
  OpenBox(this.color);
  final int color;

  /// Bolt ids in it.
  final List<int> bolts = [];
}

/// The toolboxes and the spare tray. Both the board and the level
/// generator use it, so they follow the same rules.
class BoxRack {
  BoxRack(this.queue) {
    for (var s = 0; s < boxSlots; s++) {
      _arrive(s, []);
    }
  }

  BoxRack._copy(BoxRack o)
    : queue = o.queue,
      next = o.next,
      trayPeak = o.trayPeak,
      lost = o.lost {
    for (var s = 0; s < boxSlots; s++) {
      final b = o.open[s];
      if (b != null) open[s] = OpenBox(b.color)..bolts.addAll(b.bolts);
    }
    tray.setAll(0, o.tray);
    trayColors.setAll(0, o.trayColors);
  }

  BoxRack copy() => BoxRack._copy(this);

  /// Toolbox colors in arrival order.
  final List<int> queue;

  /// Index in [queue] of the next box to arrive.
  int next = 0;

  final List<OpenBox?> open = List.filled(boxSlots, null);

  /// Bolt id in each tray slot, or null.
  final List<int?> tray = List.filled(traySlots, null);
  final List<int?> trayColors = List.filled(traySlots, null);

  /// Most bolts the tray held at once.
  int trayPeak = 0;

  /// True once the tray filled up.
  bool lost = false;

  int get trayCount => tray.where((b) => b != null).length;

  /// Color of the box that arrives next, or null when none is left.
  int? get nextColor => next < queue.length ? queue[next] : null;

  /// True when an open box takes a bolt of [color].
  bool takes(int color) => open.any((b) => b != null && b.color == color);

  /// Puts bolt [bolt] of [color] into a box or the tray.
  void deposit(int bolt, int color, List<BoltEvent> events) {
    for (var s = 0; s < boxSlots; s++) {
      final box = open[s];
      if (box == null || box.color != color) continue;
      box.bolts.add(bolt);
      events.add(BoltToBox(bolt, s, box.bolts.length - 1));
      if (box.bolts.length >= boltsPerBox) _done(s, events);
      return;
    }
    final t = tray.indexOf(null);
    tray[t] = bolt;
    trayColors[t] = color;
    events.add(BoltToTray(bolt, t));
    final count = trayCount;
    if (count > trayPeak) trayPeak = count;
    if (count >= traySlots) lost = true;
  }

  void _done(int slot, List<BoltEvent> events) {
    events.add(BoxDone(slot, open[slot]!.color));
    open[slot] = null;
    _arrive(slot, events);
  }

  void _arrive(int slot, List<BoltEvent> events) {
    if (next >= queue.length) return;
    final box = OpenBox(queue[next++]);
    open[slot] = box;
    events.add(BoxArrive(slot, box.color));
    for (var t = 0; t < traySlots && box.bolts.length < boltsPerBox; t++) {
      if (trayColors[t] != box.color) continue;
      final bolt = tray[t]!;
      tray[t] = null;
      trayColors[t] = null;
      box.bolts.add(bolt);
      events.add(TrayToBox(bolt, t, slot, box.bolts.length - 1));
    }
    if (box.bolts.length >= boltsPerBox) _done(slot, events);
  }

  /// A short key of the state, for the solver.
  String get key {
    final sb = StringBuffer('$next;');
    for (final b in open) {
      sb.write(b == null ? '-' : '${b.color}.${b.bolts.length}');
      sb.write(',');
    }
    final colors = [for (final c in trayColors) ?c]..sort();
    sb.write(colors.join('.'));
    return sb.toString();
  }
}

enum BoltTap { ignored, blocked, locked, out }

/// The state of one level while it is played.
class BoltOutBoard {
  BoltOutBoard(this.level)
    : removed = List.filled(level.bolts.length, false),
      left = List.filled(level.plates.length, 0),
      rack = BoxRack(level.boxes) {
    for (final b in level.bolts) {
      left[b.plate]++;
    }
    keysLeft = level.bolts.where((b) => b.key).length;
  }

  BoltOutBoard._copy(BoltOutBoard o)
    : level = o.level,
      removed = List.of(o.removed),
      left = List.of(o.left),
      rack = o.rack.copy(),
      keysLeft = o.keysLeft,
      boltsOut = o.boltsOut;

  BoltOutBoard copy() => BoltOutBoard._copy(this);

  final BoltOutLevel level;
  final List<bool> removed;

  /// Bolts still in each plate.
  final List<int> left;
  final BoxRack rack;
  late int keysLeft;
  int boltsOut = 0;

  bool get won => !rack.lost && boltsOut == level.bolts.length;
  bool get lost => rack.lost;
  bool get over => won || lost;

  bool plateGone(int p) => left[p] == 0;

  /// A pivot plate on its last bolt hangs down and covers nothing.
  bool hanging(int p) => level.plates[p].pivot && left[p] == 1;

  /// True when a plate above bolt [id] still covers its point.
  bool covered(int id) {
    final b = level.bolts[id];
    for (var p = b.plate + 1; p < level.plates.length; p++) {
      if (left[p] == 0 || hanging(p)) continue;
      if (level.plates[p].covers(b.x, b.y)) return true;
    }
    return false;
  }

  bool isLocked(int id) => level.bolts[id].locked && keysLeft > 0;

  bool canRemove(int id) =>
      !over && !removed[id] && !isLocked(id) && !covered(id);

  /// Tries to take bolt [id] out. Fills [events] when it comes out.
  BoltTap tap(int id, [List<BoltEvent>? events]) {
    if (over || id < 0 || id >= removed.length || removed[id]) {
      return BoltTap.ignored;
    }
    if (covered(id)) return BoltTap.blocked;
    if (isLocked(id)) return BoltTap.locked;
    final out = events ?? <BoltEvent>[];
    final b = level.bolts[id];
    removed[id] = true;
    boltsOut++;
    left[b.plate]--;
    if (left[b.plate] == 0) {
      out.add(PlateFell(b.plate));
    } else if (hanging(b.plate)) {
      final last = _lastBolt(b.plate);
      out.add(PlateSwing(b.plate, last));
    }
    if (b.key) {
      keysLeft--;
      if (keysLeft == 0) out.add(const LocksOpened());
    }
    rack.deposit(id, b.color, out);
    return BoltTap.out;
  }

  int _lastBolt(int plate) {
    for (var i = 0; i < level.bolts.length; i++) {
      if (!removed[i] && level.bolts[i].plate == plate) return i;
    }
    return -1;
  }

  /// Bolt id at point ([x], [y]) that is still in, or null.
  int? boltAt(int x, int y) {
    for (var i = 0; i < level.bolts.length; i++) {
      final b = level.bolts[i];
      if (!removed[i] && b.x == x && b.y == y) return i;
    }
    return null;
  }

  String get key {
    final sb = StringBuffer();
    for (var i = 0; i < removed.length; i += 30) {
      var bits = 0;
      for (var j = i; j < removed.length && j < i + 30; j++) {
        if (removed[j]) bits |= 1 << (j - i);
      }
      sb.write('$bits:');
    }
    sb.write(rack.key);
    return sb.toString();
  }
}
