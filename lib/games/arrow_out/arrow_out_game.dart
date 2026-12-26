import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import 'arrow_out_board.dart';
import 'arrow_out_generator.dart';
import 'arrow_out_painter.dart';

/// A block on its way off the board, drawn after the board let it go.
class ArrowFlight {
  ArrowFlight(this.block, this.row, this.col, this.cells);

  final int block;

  /// Where it started to slide.
  final int row;
  final int col;

  /// How far it travels, in cells, until it is fully off the board.
  final double cells;

  /// Seconds since it started.
  double time = 0;

  double get duration => 0.16 + 0.035 * cells;
  bool get done => time >= duration;

  /// Distance travelled so far, in cells. It speeds up as it goes.
  double get travelled {
    final t = (time / duration).clamp(0.0, 1.0);
    return cells * t * t;
  }
}

/// A broken stone: shards fly apart for a moment.
class ArrowBurst {
  ArrowBurst(this.cell);

  final int cell;
  double time = 0;

  static const double duration = 0.45;
  bool get done => time >= duration;
}

/// Arrow Out: a packed grid of arrow blocks. A tap sends a block sliding
/// the way its arrow points. With a clear way it leaves the board; when
/// another block is in the way it bumps into it and slides back, and
/// that costs a heart. Clear the board to win; lose all three hearts and
/// the level is lost. Stars come from the mistakes, see [arrowOutStars].
///
/// Later levels add long blocks, frozen blocks that thaw once enough
/// neighbours have left, keys that open locks, and cracked stones that
/// stop a block in the middle of the board and break.
///
/// Levels are endless; [generateArrowOutPuzzle] builds each from its
/// level number, so a level is always the same board.
class ArrowOutGame extends ArcadeLevelGame with TapCallbacks {
  ArrowOutGame(super.setup)
    : board = ArrowOutBoard(generateArrowOutPuzzle(setup.level)) {
    final count = board.blocks.length;
    lag = List.filled(count, 0);
    bump = List.filled(count, 0);
    bumpGap = List.filled(count, 0);
    wobble = List.filled(count, 0);
    flash = List.filled(count, 0);
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridSize = 560;

  /// Seconds of a bump: out to the blocker and back.
  static const double bumpTime = 0.32;

  /// Seconds of the head shake of a frozen or locked block.
  static const double wobbleTime = 0.35;

  final ArrowOutBoard board;
  final ArrowOutPainter _painter = ArrowOutPainter();

  bool _touched = false;

  Rect gridRect = Rect.zero;
  double cell = 0;
  double clock = 0;

  /// Blocks sliding off the board and stones breaking.
  final List<ArrowFlight> flights = [];
  final List<ArrowBurst> bursts = [];

  /// Per block: cells it is drawn behind its board spot, after a slide
  /// up to a stone. Eases to 0.
  late final List<double> lag;

  /// Per block: seconds left of a bump, and how far it got (cells).
  late final List<double> bump;
  late final List<double> bumpGap;

  /// Per block: seconds left of a frozen or locked shake.
  late final List<double> wobble;

  /// Per block: seconds left of the red flash of a blocker.
  late final List<double> flash;

  @override
  bool get hasProgress => _touched;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) => tapBlock(int.parse(move));

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize => const Size.square(maxGridSize + 2 * 16);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    final side = min(maxGridSize, min(size.x, size.y) - pad * 2);
    cell = max(1.0, side / board.size);
    final w = cell * board.size;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - w) / 2, w, w);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    if (!gridRect.contains(p)) return;
    final col = ((p.dx - gridRect.left) / cell).floor();
    final row = ((p.dy - gridRect.top) / cell).floor();
    tapCell(row, col);
  }

  /// A tap on the cell at [row], [col]. Public for tests.
  ArrowTap tapCell(int row, int col) => tapBlock(board.blockAt(row, col));

  /// A tap on block [id]. Public for tests.
  ArrowTap tapBlock(int id) {
    if (result.value != null || id < 0) {
      return (move: ArrowMove.ignored, block: -1, distance: 0, blocker: -1);
    }
    final b = board.blocks[id];
    final row = board.rowOf(id), col = board.colOf(id);
    final tap = board.tap(id);
    switch (tap.move) {
      case ArrowMove.ignored:
        return tap;
      case ArrowMove.exit:
        flights.add(ArrowFlight(id, row, col, _cellsToEdge(id) + 0.6));
        setup.sounds.whoosh();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      case ArrowMove.park:
        lag[id] += tap.distance;
        final head =
            (board.rowOf(id) + b.length * b.dir.dr) * board.size +
            board.colOf(id) +
            b.length * b.dir.dc;
        bursts.add(ArrowBurst(head));
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      case ArrowMove.bump:
        bump[id] = bumpTime;
        bumpGap[id] = tap.distance + 0.0;
        flash[tap.blocker] = bumpTime + 0.2;
        _mistake();
      case ArrowMove.frozen:
      case ArrowMove.locked:
        wobble[id] = wobbleTime;
        _mistake();
    }
    _touched = true;
    logMove('$id');
    _updateStatus();
    if (board.cleared) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      finish(ArcadeResult.won(arrowOutStars(board.mistakes)));
    } else if (board.outOfHearts) {
      finish(const ArcadeResult.lost('Out of hearts'));
    } else if (!board.hasMove) {
      finish(const ArcadeResult.lost('No block can move'));
    }
    return tap;
  }

  void _mistake() {
    setup.sounds.blocked();
    if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
  }

  /// Cells block [id] slides from where it stood until fully off.
  double _cellsToEdge(int id) {
    final b = board.blocks[id];
    final headRow = board.rowOf(id) + (b.length - 1) * b.dir.dr;
    final headCol = board.colOf(id) + (b.length - 1) * b.dir.dc;
    final ahead = switch (b.dir) {
      ArrowDir.up => headRow,
      ArrowDir.down => board.size - 1 - headRow,
      ArrowDir.left => headCol,
      ArrowDir.right => board.size - 1 - headCol,
    };
    return (ahead + b.length).toDouble();
  }

  @override
  String get semanticsSummary =>
      '${board.blocksLeft} of ${board.blocks.length} blocks left, '
      '${plural(board.heartsLeft, 'heart')}';

  /// One node per block on the board, over all its cells. A tap slides
  /// it. The label says what a tap would do, as the board shows it.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (final b in board.blocks)
        if (!board.isGone(b.id)) _blockNode(b),
    ];
  }

  ArcadeSemanticsNode _blockNode(ArrowBlock b) {
    final row = board.rowOf(b.id), col = board.colOf(b.id);
    final headRow = row + (b.length - 1) * b.dir.dr;
    final headCol = col + (b.length - 1) * b.dir.dc;
    final rect = Rect.fromLTRB(
      gridRect.left + min(col, headCol) * cell,
      gridRect.top + min(row, headRow) * cell,
      gridRect.left + (max(col, headCol) + 1) * cell,
      gridRect.top + (max(row, headRow) + 1) * cell,
    );
    final ice = board.iceOf(b.id);
    final label = [
      'Arrow ${b.dir.name}',
      if (b.length > 1) '${b.length} long',
      cellName(row, col),
      if (b.kind == ArrowKind.key) 'key ${b.value}',
      if (b.kind == ArrowKind.lock) 'lock ${b.value}',
      switch (board.peek(b.id).move) {
        ArrowMove.exit => 'way out clear',
        ArrowMove.park => 'stops at a stone',
        ArrowMove.bump => 'blocked',
        ArrowMove.frozen => 'frozen, waits for $ice more to leave',
        ArrowMove.locked => 'locked',
        ArrowMove.ignored => '',
      },
    ].where((part) => part.isNotEmpty).join(', ');
    return ArcadeSemanticsNode(
      rect: rect,
      label: label,
      onTap: () => tapBlock(b.id),
    );
  }

  void _updateStatus() {
    status.value =
        'Blocks ${board.blocksLeft}/${board.blocks.length} · '
        'Hearts ${board.heartsLeft}';
  }

  @override
  bool get isMoving =>
      flights.isNotEmpty ||
      bursts.isNotEmpty ||
      [lag, bump, wobble, flash].any((list) => list.any((v) => v > 0));

  @override
  bool get hasGlow => false;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    for (final f in flights) {
      f.time += step;
    }
    flights.removeWhere((f) => f.done);
    for (final b in bursts) {
      b.time += step;
    }
    bursts.removeWhere((b) => b.done);
    for (var i = 0; i < lag.length; i++) {
      // Slides up to a stone at about 14 cells a second, easing in.
      if (lag[i] > 0) lag[i] = max(0, lag[i] - step * (4 + lag[i] * 10));
      if (bump[i] > 0) bump[i] = max(0, bump[i] - step);
      if (wobble[i] > 0) wobble[i] = max(0, wobble[i] - step);
      if (flash[i] > 0) flash[i] = max(0, flash[i] - step);
    }
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
