import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/game_keys.dart';
import '../../arcade/side_keys.dart';
import '../../ui/app_theme.dart';
import 'douse_levels.dart';
import 'douse_model.dart';
import 'douse_painter.dart';

/// A floating text, in track units: [x] across and [at] along the track.
class RushPop {
  RushPop(this.x, this.at, this.text, this.color, this.size);

  final double x;
  final double at;
  final String text;
  final Color color;
  final double size;
  double age = 0;
}

/// A spark of a burst, in track units.
class RushSpark {
  RushSpark(this.x, this.at, this.vx, this.va, this.color);

  double x;
  double at;
  final double vx;
  final double va;
  final Color color;
  double age = 0;
}

/// Douse: steer a squad through gates and storm the fort.
///
/// The squad runs up the track on its own once the finger first drags.
/// Dragging steers it left and right. Rows of gates split the track into
/// lanes; the squad runs through the gate of the lane it is in, which
/// adds, subtracts, multiplies or divides the soldiers. Enemy groups block
/// the track: the squad stops, both sides lose soldiers at the same pace,
/// and the side that runs out first loses. The fort at the end fights the
/// same way.
///
/// A level is won when the fort falls; the stars come from the survivors
/// against the best plan, see [douseStars]. It is lost when the squad
/// runs out.
///
/// The endless run ([DouseGame.endless]) adds a new wave of gates and
/// an enemy group each time one is beaten, a bit faster and tougher. The
/// run ends when the squad runs out; its score is the waves cleared.
///
/// In Zen ([ArcadeSetup.zen]) the water never runs out: at 0 it refills
/// to [startSquad], and a fight goes on against the foes still left.
class DouseGame extends ArcadeLevelGame with DragCallbacks, SideKeys {
  /// One level of the level list.
  DouseGame(super.setup) : endless = false, runSeed = 0 {
    final track = buildDouseLevel(setup.level);
    rows.addAll(track.rows);
    squad = track.squad;
    startSquad = squad;
    speed = track.speed;
    best = track.best;
    _updateStatus();
  }

  /// An endless run. [runSeed] picks the gates; a new run gets a random
  /// one.
  DouseGame.endless(super.setup, {int? runSeed})
    : endless = true,
      runSeed = runSeed ?? setup.runSeed ?? Random().nextInt(1 << 20) {
    squad = endlessSquad;
    startSquad = squad;
    rows.addAll(buildDouseWave(1, squad, this.runSeed, firstRowAt));
    speed = douseWaveSpeed(1);
    best = 0;
    _updateStatus();
  }

  /// Soldiers at the start of an endless run.
  static const int endlessSquad = 8;

  /// Track units in front of a fight where the squad stops.
  static const double fightGap = 16;

  /// Seconds a fight takes when the sides are about even.
  static const double fightSeconds = 0.9;

  /// Fewest soldiers each side loses per second in a fight.
  static const double minKillRate = 12;

  /// Seconds a banner shows.
  static const double bannerTime = 1.4;

  /// Seconds a floating text lives.
  static const double popLife = 0.9;

  /// Seconds a spark lives.
  static const double sparkLife = 0.5;

  static const int maxPops = 24;
  static const int maxSparks = 80;

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  final bool endless;
  @override
  final int runSeed;

  /// Every row of the track; an endless run adds a wave at a time.
  final List<RushRow> rows = [];

  /// Lane the squad took in each gate row it passed, by row index.
  final Map<int, int> chosen = {};

  /// Index of the next row the squad has not passed or beaten.
  int nextRow = 0;

  /// Soldiers in the squad.
  int squad = 0;

  /// Soldiers at the start; Zen refills the water to this.
  late final int startSquad;

  /// Banner when Zen refills the water instead of losing the level.
  static const String zenBanner = 'Fresh water';

  /// Survivors of the best plan (levels only).
  late int best;

  /// Track units per second.
  late double speed;

  /// How far the squad ran, in track units.
  double distance = 0;

  /// Track x of the water on screen. It glides toward [steerX].
  double squadX = trackWidth / 2;

  /// Track x the finger aims at. The water follows it freely and takes
  /// the gate of the lane under it, see [aimLane].
  double steerX = trackWidth / 2;

  /// True once the run started (the first drag).
  bool started = false;

  /// True while the squad fights the row at [nextRow].
  bool fighting = false;

  /// Foes left in the current fight.
  int foesLeft = 0;

  /// The current wave of an endless run (1-based); 1 for a level.
  int wave = 1;

  /// Waves beaten in an endless run.
  int wavesCleared = 0;

  /// Real time since the start, for animations.
  double clock = 0;

  /// Screen shake, from 0 (still) to 1 (strong). It fades out.
  double shake = 0;

  /// Glow of the gate the squad just ran through, from 1 down to 0.
  double passFlash = 0;

  /// Row of [passFlash].
  int flashRow = -1;

  String banner = '';
  double bannerLeft = 0;

  final List<RushPop> pops = [];
  final List<RushSpark> sparks = [];

  // Screen layout, set in onGameResize.
  Rect trackRect = Rect.zero;
  double scale = 0;
  double squadY = 0;

  final DousePainter _painter = DousePainter();
  final Random _fxRandom = Random(11);
  double _killRate = 0;
  double _killClock = 0;
  int? _pointer;
  double _lastHaptic = -10;
  int _statusSquad = -1;
  int _statusWave = -1;
  int _statusFoes = -1;

  @override
  bool get isRealTime => true;

  /// The water waits for the first drag.
  @override
  bool get isMoving => started;

  @override
  bool get hasProgress => started;

  @override
  int get endlessScore => wavesCleared;

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// The fort of a level, or null in an endless run.
  RushRow? get fort => endless ? null : rows.last;

  /// The row at [nextRow], or null when every row is behind the squad.
  RushRow? get currentRow => nextRow < rows.length ? rows[nextRow] : null;

  double toScreenX(double x) => trackRect.left + x * scale;

  /// Screen y of the spot [at] along the track.
  double toScreenY(double at) => squadY - (at - distance) * scale;

  /// Shows as much of the track ahead as a phone does.
  static const double _fullHeight = 760;

  @override
  Size get fullSize => const Size(maxWidth, _fullHeight);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 12.0;
    final width = min(size.x, maxWidth);
    final left = (size.x - width) / 2;
    trackRect = Rect.fromLTWH(
      left + pad,
      pad,
      width - pad * 2,
      max(1, size.y - pad * 2),
    );
    scale = trackRect.width / trackWidth;
    squadY = trackRect.bottom - max(70.0, trackRect.height * 0.2);
  }

  /// Starts the run. The first drag calls it.
  @visibleForTesting
  void start() {
    if (result.value != null || started) return;
    started = true;
    setup.sounds.tap();
  }

  /// How far the water moves per pixel the finger moves.
  static const double steerGain = 1.3;

  /// How fast the water glides toward the finger, per second.
  static const double glide = 14;

  /// The next row of gates, or null while a fight comes first.
  RushRow? get nextGates {
    final row = currentRow;
    return row == null || row.isFight ? null : row;
  }

  /// The lane of [nextGates] the water will run through.
  int? get aimLane => nextGates?.laneAt(steerX);

  /// Aims at track x [x] and puts the water there at once.
  @visibleForTesting
  void steerTo(double x) {
    _aim(x);
    squadX = steerX;
  }

  /// Width of the water in track units: one lane of the next gate row
  /// (two lanes when no gates come next), minus a small gap.
  double get waterWidth =>
      trackWidth / (nextGates?.gates.length ?? 2) - waterGap;

  /// Track units between the water and the lane edges.
  static const double waterGap = 8;

  /// Aims at [x], kept far enough from the edges that the whole water
  /// stays on the track.
  void _aim(double x) {
    final half = waterWidth / 2 + 1;
    steerX = x.clamp(half, trackWidth - half);
  }

  @override
  List<KeyHelp> get keyHelp => [KeyHelp('← →', (l) => l.keySteer)];

  /// Track units a second the arrow keys steer.
  static const double keySpeed = 130;

  void _steerWithKeys(double frame) {
    if (sideways == 0 || result.value != null) return;
    start();
    _aim(steerX + sideways * keySpeed * frame);
  }

  @override
  void pauseEngine() {
    super.pauseEngine();
    _pointer = null;
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null) return;
    _pointer = event.pointerId;
    start();
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (event.pointerId != _pointer || scale <= 0) return;
    _aim(steerX + event.localDelta.x / scale * steerGain);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId == _pointer) _pointer = null;
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (event.pointerId == _pointer) _pointer = null;
  }

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds: the effects, the run and the fights. Frames
  /// longer than 50 ms count as 50 ms.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, 0.05);
    clock += frame;
    _steerWithKeys(frame);
    _updateEffects(frame);
    if (result.value == null && started) {
      if (fighting) {
        _fight(frame);
      } else {
        _run(frame);
      }
      _updateStatus();
    }
    _glide(frame);
  }

  /// Glides the water toward the aim, keeping all of it on the track. It
  /// runs after the rows: the next row may have more or fewer lanes, so
  /// the water may have just grown wider.
  void _glide(double frame) {
    _aim(steerX);
    squadX += (steerX - squadX) * min(1.0, frame * glide);
    final half = waterWidth / 2;
    squadX = squadX.clamp(half, trackWidth - half);
  }

  void _updateEffects(double frame) {
    shake = max(0, shake - frame * 3);
    passFlash = max(0, passFlash - frame * 1.6);
    bannerLeft = max(0, bannerLeft - frame);
    for (final pop in pops) {
      pop.age += frame;
    }
    pops.removeWhere((pop) => pop.age > popLife);
    for (final spark in sparks) {
      spark.age += frame;
      spark.x += spark.vx * frame;
      spark.at += spark.va * frame;
    }
    sparks.removeWhere((spark) => spark.age > sparkLife);
  }

  /// Runs the squad forward and handles the rows it reaches.
  void _run(double dt) {
    final target = distance + speed * dt;
    while (result.value == null) {
      final row = currentRow;
      if (row == null) break;
      if (row.isFight) {
        final stop = row.at - fightGap;
        if (target < stop) break;
        distance = stop;
        _startFight(row);
        return;
      }
      if (target < row.at) break;
      _passGate(nextRow, row);
      nextRow++;
    }
    distance = target;
  }

  void _passGate(int index, RushRow row) {
    final lane = row.laneAt(steerX);
    final gate = row.gates[lane];
    final before = squad;
    squad = gate.apply(squad);
    chosen[index] = lane;
    flashRow = index;
    passFlash = 1;
    final change = squad - before;
    final text = change >= 0 ? '+$change' : '$change';
    _pop(
      row.laneCenter(lane),
      row.at + 6,
      text,
      gate.good ? AppColors.accentMint : AppColors.danger,
      change.abs() > 20 ? 20.0 : 15.0,
    );
    if (gate.good) {
      setup.sounds.complete(gate.op == GateOp.multiply ? 3 : 1);
    } else {
      setup.sounds.blocked();
      shake = max(shake, 0.3);
    }
    if (squad == 0) _lose('Your water ran out');
  }

  void _startFight(RushRow row) {
    fighting = true;
    foesLeft = row.foes;
    _killRate = max(minKillRate, min(row.foes, squad) / fightSeconds);
    _killClock = 0;
    setup.sounds.whoosh();
    shake = max(shake, 0.25);
  }

  void _fight(double dt) {
    _killClock += dt * _killRate;
    final kills = _killClock.floor();
    if (kills == 0) return;
    _killClock -= kills;
    final lost = min(kills, min(squad, foesLeft));
    squad -= lost;
    foesLeft -= lost;
    final row = rows[nextRow];
    _burst(squadX, row.at - fightGap / 2, DousePainter.steam, min(4, lost));
    if (squad == 0) {
      _lose(
        row.kind == RowKind.fort ? 'The fort kept burning' : 'The fire won',
      );
    } else if (foesLeft == 0) {
      _winFight(row);
    }
  }

  void _winFight(RushRow row) {
    fighting = false;
    nextRow++;
    _burst(trackWidth / 2, row.at, DousePainter.steam, 18);
    _buzz();
    if (row.kind == RowKind.fort) {
      finish(ArcadeResult.won(douseStars(squad, best)));
      return;
    }
    setup.sounds.complete(4);
    shake = max(shake, 0.4);
    if (endless && nextRow >= rows.length) _nextWave(row);
  }

  void _nextWave(RushRow last) {
    wavesCleared++;
    wave++;
    rows.addAll(buildDouseWave(wave, squad, runSeed, last.at + rowGap));
    speed = douseWaveSpeed(wave);
    banner = 'Wave $wave';
    bannerLeft = bannerTime;
  }

  void _lose(String reason) {
    if (setup.zen) {
      _zenRefill();
      return;
    }
    fighting = false;
    if (endless) {
      finish(ArcadeResult.ended(wavesCleared, reason));
    } else {
      finish(ArcadeResult.lost(reason));
    }
  }

  /// Zen instead of a lost level: the water refills and runs on; a fight
  /// goes on against the foes still left.
  void _zenRefill() {
    squad = startSquad;
    if (fighting) {
      _killRate = max(minKillRate, min(foesLeft, squad) / fightSeconds);
    }
    banner = zenBanner;
    bannerLeft = bannerTime;
    setup.sounds.whoosh();
  }

  void _pop(double x, double at, String text, Color color, double size) {
    if (pops.length >= maxPops) pops.removeAt(0);
    pops.add(RushPop(x, at, text, color, size));
  }

  void _burst(double x, double at, Color color, int count) {
    for (var k = 0; k < count; k++) {
      if (sparks.length >= maxSparks) sparks.removeAt(0);
      final angle = _fxRandom.nextDouble() * pi * 2;
      final push = 20 + _fxRandom.nextDouble() * 40;
      sparks.add(
        RushSpark(
          x + (_fxRandom.nextDouble() - 0.5) * 20,
          at,
          cos(angle) * push,
          sin(angle) * push,
          color,
        ),
      );
    }
  }

  void _buzz() {
    if (setup.haptics && clock - _lastHaptic >= 0.15) {
      _lastHaptic = clock;
      unawaited(HapticFeedback.lightImpact());
    }
  }

  void _updateStatus() {
    final foes = fort?.foes ?? 0;
    if (_statusSquad == squad && _statusWave == wave && _statusFoes == foes) {
      return;
    }
    _statusSquad = squad;
    _statusWave = wave;
    _statusFoes = foes;
    status.value = endless
        ? 'Wave $wave · Water $squad'
        : 'Water $squad · Fort $foes';
  }

  // ------------------------------------------------------- screen reader

  /// 'times 2' or 'minus 5' for [gate].
  static String gateWords(RushGate gate) => switch (gate.op) {
    GateOp.add => 'plus ${gate.value}',
    GateOp.subtract => 'minus ${gate.value}',
    GateOp.multiply => 'times ${gate.value}',
    GateOp.divide => 'divided by ${gate.value}',
  };

  String _rowWords(RushRow row) => switch (row.kind) {
    RowKind.gates => 'gates ${row.gates.map(gateWords).join(', ')}',
    RowKind.enemies => 'fire of ${row.foes}',
    RowKind.fort => 'burning fort of ${row.foes}',
  };

  @override
  String get semanticsSummary {
    final row = currentRow;
    final after = nextRow + 1 < rows.length ? rows[nextRow + 1] : null;
    final lane = aimLane;
    return [
      if (endless) 'Wave $wave',
      'water $squad',
      if (!started) 'tap a lane to start',
      if (fighting) 'fighting, $foesLeft left to douse',
      if (!fighting && row != null)
        'next in ${max(0, (row.at - distance) / speed).ceil()} seconds: '
            '${_rowWords(row)}',
      if (lane != null) 'aimed at lane ${lane + 1}',
      if (after != null) 'then ${_rowWords(after)}',
    ].join(', ');
  }

  /// One column per lane of the next gate row: a tap starts the run and
  /// steers the water into that lane. Steering by drag stays as it is.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (scale <= 0) return const [];
    final row = nextGates;
    if (row == null) {
      return [
        ArcadeSemanticsNode(
          rect: trackRect,
          label: started ? semanticsSummary : 'Track, tap to start',
          onTap: started ? null : start,
        ),
      ];
    }
    final n = row.gates.length;
    final aim = aimLane;
    return [
      for (var k = 0; k < n; k++)
        ArcadeSemanticsNode(
          rect: Rect.fromLTRB(
            toScreenX(k * trackWidth / n),
            trackRect.top,
            toScreenX((k + 1) * trackWidth / n),
            trackRect.bottom,
          ),
          label:
              'Lane ${k + 1} of $n, ${gateWords(row.gates[k])} gate, '
              'water would be ${row.gates[k].apply(squad)}'
              '${aim == k ? ', aimed' : ', tap to steer here'}',
          onTap: () {
            start();
            steerTo(row.laneCenter(k));
          },
        ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (scale > 0) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 6;
        canvas.translate(sin(clock * 91) * amount, cos(clock * 77) * amount);
        _painter.render(canvas, this);
        canvas.restore();
      } else {
        _painter.render(canvas, this);
      }
    }
    super.render(canvas);
  }
}
