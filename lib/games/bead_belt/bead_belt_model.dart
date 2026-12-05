import 'dart:math';

import 'bead_belt_level.dart';
import 'belt_shape.dart';

/// A bucket that sits in a dock and collects beads.
class DockedBucket {
  DockedBucket(this.color, this.capacity, this.lane);

  final int color;
  final int capacity;

  /// Lane it came from (for the slide animation).
  final int lane;

  /// Beads that landed in the bucket.
  int collected = 0;

  /// Beads flying to the bucket right now.
  int incoming = 0;

  /// Seconds since it was docked.
  double age = 0;

  /// Counts down once the bucket is full; the dock frees at 0.
  double leaveTimer = 0;

  bool get isFull => collected >= capacity;
  bool get isLeaving => isFull;

  /// True when the bucket can still take a bead of [bead].
  bool accepts(int bead) => bead == color && collected + incoming < capacity;
}

/// A bead on its way from the belt into a docked bucket.
class FlyingBead {
  FlyingBead(this.color, this.dock, this.fromU, [this.track = 0]);

  final int color;
  final int dock;

  /// Belt track it left from.
  final int track;

  /// Loop position where it left the belt.
  final double fromU;

  /// 0 when it leaves the belt, 1 when it lands.
  double t = 0;
}

/// The Bead Belt rules without any drawing.
///
/// The belt is [tracks] rings of [placesPerTrack] bead places side by
/// side, turning together at [BeadBeltLevel.beltSpeed] places per second.
/// Feeding starts with the first accepted tap: when an empty place of a
/// track passes the top center, one bead comes from the reservoir, at
/// most one per feed interval on each track. When a
/// bead passes a dock whose bucket has its color and room, it flies into
/// that bucket. A full bucket leaves after [leaveDuration] seconds.
///
/// The level is lost when the belt is full, every dock holds a bucket
/// that takes none of the colors on the belt, and no bead is in flight,
/// for one full lap. Nothing can change in that state, so the lap is only
/// a safety margin.
///
/// Stars measure belt pressure: the highest belt fill reached. 3 stars if
/// the belt never went above 75%, 2 if it never got full, else 1.
class BeadBeltModel {
  BeadBeltModel(this.level)
    : lanes = [for (final lane in level.lanes) List.of(lane)],
      docks = List.filled(level.dockCount, null),
      _slots = List.filled(level.beltCapacity * level.trackCount, -1),
      _feedCooldown = List.filled(level.trackCount, 0.0),
      _reservoir = List.of(level.reservoir),
      _dockPos = [
        for (var k = 0; k < level.dockCount; k++)
          BeltShape.dockU(k, level.dockCount) * level.beltCapacity,
      ],
      totalBuckets = level.bucketCount;

  static const double leaveDuration = 0.25;
  static const double flightDuration = 0.2;

  /// How much faster the game runs while the player can only wait.
  static const double waitSpeedUp = 2;

  /// Share of a lap the belt is fed before the level starts, so the first
  /// beads are about to reach the docks.
  static const double warmUpLaps = 0.45;
  static const double _maxStep = 1 / 60;

  final BeadBeltLevel level;
  final List<List<BeadBucket>> lanes;
  final List<DockedBucket?> docks;
  final List<FlyingBead> flying = [];
  final int totalBuckets;

  final List<int> _slots;
  final List<int> _reservoir;
  final List<double> _dockPos;

  /// Seconds until each track may take its next bead.
  final List<double> _feedCooldown;

  /// Belt turn in bead places, in [0, placesPerTrack).
  double phase = 0;

  /// Current speed-up: 1 while the player can act, up to [waitSpeedUp]
  /// while they can only wait (see [isWaiting]).
  double timeScale = 1;

  int filledBuckets = 0;
  bool feeding = false;
  double maxFill = 0;
  double _jamTime = 0;
  bool _jammed = false;

  /// Called when a bucket gets its last bead.
  void Function(int dock)? onBucketFilled;

  /// Called when a bucket leaves its dock.
  void Function(int dock, DockedBucket bucket)? onBucketLeft;

  /// Places on one track.
  int get placesPerTrack => level.beltCapacity;

  int get tracks => level.trackCount;

  /// Places on every track together.
  int get beltCapacity => placesPerTrack * tracks;
  int get beltCount => _slots.where((c) => c >= 0).length;
  int get reservoirCount => _reservoir.length;
  bool get isCleared => filledBuckets == totalBuckets && flying.isEmpty;
  bool get isJammed => _jammed;
  bool get isOver => isCleared || _jammed;

  /// Color in belt place [i], or -1.
  int slotColor(int i) => _slots[i];

  /// Loop position (0..1) of belt place [i].
  double slotU(int i) =>
      ((i % placesPerTrack + phase) % placesPerTrack) / placesPerTrack;

  /// Track (0-based) of belt place [i].
  int slotTrack(int i) => i ~/ placesPerTrack;

  /// Stars for the run so far (see the class comment).
  int get stars {
    if (maxFill <= 0.75) return 3;
    if (maxFill < 1) return 2;
    return 1;
  }

  /// The next [count] bead colors the reservoir will feed, first first.
  /// Shorter when fewer beads are left.
  List<int> upcoming(int count) => _reservoir.take(count).toList();

  /// Belt fill from 0 (empty) to 1 (full).
  double get fill => beltCount / beltCapacity;

  /// Number of beads of [color] on the belt.
  int beltCountOf(int color) => _slots.where((c) => c == color).length;

  bool get hasFreeDock => docks.contains(null);

  /// Moves the front bucket of [lane] into a free dock. Returns the dock,
  /// or null when the tap is rejected (no bucket or no free dock).
  int? dockFront(int lane) {
    if (isOver || lane < 0 || lane >= lanes.length) return null;
    if (lanes[lane].isEmpty || !hasFreeDock) return null;
    final dock = _nearestFreeDock(lane);
    final bucket = lanes[lane].removeAt(0);
    docks[dock] = DockedBucket(bucket.color, bucket.capacity, lane);
    feeding = true;
    return dock;
  }

  /// Free dock closest to the lane, measured across the screen.
  int _nearestFreeDock(int lane) {
    final laneX = (lane + 0.5) / lanes.length;
    var best = -1;
    var bestDistance = double.infinity;
    for (var k = 0; k < docks.length; k++) {
      if (docks[k] != null) continue;
      final distance = ((k + 0.5) / docks.length - laneX).abs();
      if (distance < bestDistance - 1e-9) {
        best = k;
        bestDistance = distance;
      }
    }
    return best;
  }

  /// True while no tap can help: every dock holds a bucket, or every
  /// bucket is placed. The game then runs faster.
  bool get isWaiting =>
      feeding && (!hasFreeDock || lanes.every((lane) => lane.isEmpty));

  /// Feeds the belt for part of a lap before the first tap, so beads are
  /// already arriving at the docks when the level starts. Feeding then
  /// waits for the first tap, as before.
  void warmUp() {
    feeding = true;
    var left = warmUpLaps * level.lapTime;
    while (left > 1e-9) {
      final step = min(left, _maxStep);
      _step(step);
      left -= step;
    }
    feeding = false;
  }

  /// Runs the game for [dt] seconds of real time. While [isWaiting] the
  /// game runs up to [waitSpeedUp] times faster; the speed eases in and
  /// out so the belt never jumps.
  void update(double dt) {
    final target = isWaiting ? waitSpeedUp : 1.0;
    timeScale += (target - timeScale) * min(1.0, dt * 6);
    if ((timeScale - target).abs() < 0.01) timeScale = target;
    var left = dt * timeScale;
    while (left > 1e-9 && !isOver) {
      final step = min(left, _maxStep);
      _step(step);
      left -= step;
    }
  }

  void _step(double dt) {
    final c = placesPerTrack;
    final delta = level.beltSpeed * dt;
    final feedPos = BeltShape.feedU * c;
    for (var t = 0; t < tracks; t++) {
      _feedCooldown[t] -= dt;
    }

    for (var i = 0; i < _slots.length; i++) {
      final track = i ~/ c;
      final s = (i % c + phase) % c;
      final color = _slots[i];
      if (color >= 0) {
        for (var k = 0; k < docks.length; k++) {
          final bucket = docks[k];
          if (bucket == null || !bucket.accepts(color)) continue;
          if (!_crosses(s, delta, _dockPos[k])) continue;
          bucket.incoming++;
          _slots[i] = -1;
          flying.add(FlyingBead(color, k, s / c, track));
          break;
        }
      } else if (feeding &&
          _reservoir.isNotEmpty &&
          _feedCooldown[track] <= 0 &&
          _crosses(s, delta, feedPos)) {
        _slots[i] = _reservoir.removeAt(0);
        _feedCooldown[track] = level.feedInterval;
      }
    }
    phase = (phase + delta) % c;
    maxFill = max(maxFill, fill);

    for (final bead in flying) {
      bead.t += dt / flightDuration;
    }
    flying.removeWhere((bead) {
      if (bead.t < 1) return false;
      final bucket = docks[bead.dock]!;
      bucket
        ..incoming -= 1
        ..collected += 1;
      if (bucket.isFull) {
        bucket.leaveTimer = leaveDuration;
        onBucketFilled?.call(bead.dock);
      }
      return true;
    });

    for (var k = 0; k < docks.length; k++) {
      final bucket = docks[k];
      if (bucket == null) continue;
      bucket.age += dt;
      if (!bucket.isLeaving) continue;
      bucket.leaveTimer -= dt;
      if (bucket.leaveTimer <= 0) {
        docks[k] = null;
        filledBuckets++;
        onBucketLeft?.call(k, bucket);
      }
    }

    if (_isStuck()) {
      _jamTime += dt;
      if (_jamTime >= level.lapTime) _jammed = true;
    } else {
      _jamTime = 0;
    }
  }

  /// In Zen (`ArcadeSetup.zen`), instead of a lost level: the beads on the
  /// jammed belt go back to the end of the hopper, so the belt is empty
  /// and turns on. No bead is lost, so the level can still be cleared,
  /// and the colors the docked buckets wait for come closer each time.
  void unjam() {
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i] < 0) continue;
      _reservoir.add(_slots[i]);
      _slots[i] = -1;
    }
    _jamTime = 0;
    _jammed = false;
  }

  /// True while nothing can move: belt full, all docks hold buckets that
  /// take no color on the belt, and no bead is in flight.
  bool _isStuck() {
    if (flying.isNotEmpty) return false;
    if (_slots.contains(-1)) return false;
    for (final bucket in docks) {
      if (bucket == null || bucket.isLeaving) return false;
      if (_slots.any(bucket.accepts)) return false;
    }
    return true;
  }

  /// True when a place at [s] reaches [target] within [delta] places.
  bool _crosses(double s, double delta, double target) {
    final ahead = (target - s) % placesPerTrack;
    return ahead < delta;
  }
}
