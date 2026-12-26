import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../ui/app_theme.dart';
import '../cog_clash/cog_painter.dart' show TextCache;
import 'muster_battle.dart';
import 'muster_model.dart';
import 'muster_painter.dart';
import 'muster_run.dart';

/// Merge Muster: buy units for your half of the field, drag equal units
/// together to merge them into a stronger tier, place them against the
/// enemy army you can see, then tap Fight and watch. A level has 1 to 3
/// battles; survivors fight on and coins come in between. Stars by the
/// army and coins left at the end, see [musterStars]. In Zen
/// ([ArcadeSetup.zen]) a lost battle goes back to planning, see
/// [MusterRun.zen].
class MergeMusterGame extends ArcadeLevelGame
    with TapCallbacks, DragCallbacks, FingerDrags {
  MergeMusterGame(super.setup)
    : run = MusterRun(MusterLevel.forLevel(setup.level), zen: setup.zen) {
    _updateStatus();
  }

  final MusterRun run;

  /// Battle seconds per real second.
  static const double battleSpeed = 1.3;

  /// Seconds the finished battle stays on screen.
  static const double afterBattle = 1.0;

  static const double maxFrame = 0.1;

  bool _touched = false;
  double _time = 0;
  double _endWait = 0;
  final TextCache _text = TextCache();
  late final MusterPainter _paint = MusterPainter(_text);
  final List<_Burst> _bursts = [];

  // Drag state: a unit from a cell, or a kind from the shop.
  int? _pointer;
  int? _dragCell;
  UnitKind? _dragKind;
  Offset _dragAt = Offset.zero;

  Rect? _rejectRect;
  double _rejectAge = 9;

  MusterLevel get config => run.config;

  @override
  bool get isRealTime => true;

  /// Planning waits for the player.
  @override
  bool get isMoving => run.phase == MusterPhase.battle;

  @override
  bool get hasProgress =>
      _touched || run.battleIndex > 0 || run.phase != MusterPhase.plan;

  @override
  Color backgroundColor() => const Color(0x00000000);

  // ---------------------------------------------------------------- layout

  bool _layoutReady = false;
  double _cell = 64;
  late Rect _field;
  late Rect _caption;
  late Rect _shop;
  late List<Rect> _shopRects;
  late Rect _fightRect;

  static const double _top = 8;
  static const double _captionHeight = 28;
  static const double _shopHeight = 74;
  static const double _buttonHeight = 56;

  static const double _bottom = 12;

  /// With smaller cells than this the shop and the Fight button go beside
  /// the field, when that leaves more room for it.
  static const double _smallCell = 36;
  static const double _gap = 10;
  static const double _shopGap = 8;

  /// Width of the shop and the button beside the field.
  static const double _sideWidth = 168;

  /// The field at its full width, with the shop and the button.
  static const double _fullWidth = 460 + 24;
  static const double _fullHeight =
      _top +
      460 / MusterField.width * MusterField.height +
      _captionHeight +
      _shopHeight +
      _gap +
      _buttonHeight +
      _bottom;

  @override
  Size get fullSize => const Size(_fullWidth, _fullHeight);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final w = size.x;
    final width = min(w - 24, 460.0);
    final height = size.y - _top - _captionHeight - _bottom;
    final below = _cellFor(width, height - _shopHeight - _gap - _buttonHeight);
    final beside = _cellFor(w - 24 - _gap - _sideWidth, height);
    if (below >= _smallCell || below >= beside) {
      _layOutBelow(Rect.fromLTWH((w - width) / 2, _top, width, 0), below);
    } else {
      _layOutBeside(size, beside);
    }
    _layoutReady = true;
  }

  static double _cellFor(double width, double height) =>
      max(1, min(width / MusterField.width, height / MusterField.height));

  /// The field with the shop and the button under it. [area] gives the
  /// left edge, the top and the width.
  void _layOutBelow(Rect area, double cell) {
    _placeField(area.center.dx, cell);
    final (left, width) = (area.left, area.width);
    _caption = Rect.fromLTWH(left, _field.bottom, width, _captionHeight);
    _shop = Rect.fromLTWH(left, _caption.bottom, width, _shopHeight);
    _shopRects = _split(_shop, columns: config.kinds.length);
    _fightRect = Rect.fromLTWH(left, _shop.bottom + _gap, width, _buttonHeight);
  }

  /// The shop, two cards wide, and the button beside the field.
  void _layOutBeside(Vector2 size, double cell) {
    final fieldWidth = cell * MusterField.width;
    final all = fieldWidth + _gap + _sideWidth;
    final left = (size.x - all) / 2;
    final sideFirst = setup.leftHanded;
    _placeField(
      left + fieldWidth / 2 + (sideFirst ? _sideWidth + _gap : 0),
      cell,
    );
    _caption = Rect.fromLTWH(left, _field.bottom, all, _captionHeight);
    final sideLeft = sideFirst ? left : _field.right + _gap;
    final rows = (config.kinds.length + 1) ~/ 2;
    final room = _field.height - _gap - _buttonHeight;
    final shopHeight = min(room, rows * _shopHeight + (rows - 1) * _shopGap);
    final top = _top + (room - shopHeight) / 2;
    _shop = Rect.fromLTWH(sideLeft, top, _sideWidth, shopHeight);
    _shopRects = _split(_shop, columns: 2);
    _fightRect = Rect.fromLTWH(
      sideLeft,
      _shop.bottom + _gap,
      _sideWidth,
      _buttonHeight,
    );
  }

  void _placeField(double centerX, double cell) {
    _cell = cell;
    final width = cell * MusterField.width;
    _field = Rect.fromLTWH(
      centerX - width / 2,
      _top,
      width,
      cell * MusterField.height,
    );
  }

  /// One card per kind in [area], [columns] beside each other.
  List<Rect> _split(Rect area, {required int columns}) {
    final count = config.kinds.length;
    final rows = (count / columns).ceil();
    final width = (area.width - (columns - 1) * _shopGap) / columns;
    final height = (area.height - (rows - 1) * _shopGap) / rows;
    return [
      for (var i = 0; i < count; i++)
        Rect.fromLTWH(
          area.left + (i % columns) * (width + _shopGap),
          area.top + (i ~/ columns) * (height + _shopGap),
          width,
          height,
        ),
    ];
  }

  Offset _toScreen(double x, double y) =>
      _field.topLeft + Offset(x * _cell, y * _cell);

  /// Screen area of the player's grid [cell].
  Rect cellRect(int cell) => Rect.fromCenter(
    center: _toScreen(MusterField.cellX(cell), MusterField.playerY(cell)),
    width: _cell,
    height: _cell,
  );

  Rect _enemyCellRect(int cell) => Rect.fromCenter(
    center: _toScreen(MusterField.cellX(cell), MusterField.enemyY(cell)),
    width: _cell,
    height: _cell,
  );

  /// Shop button of [kind].
  Rect shopRect(UnitKind kind) => _shopRects[config.kinds.indexOf(kind)];

  Rect get fightRect => _fightRect;

  int? _cellAt(Offset p) {
    for (var c = 0; c < MusterGrid.cellCount; c++) {
      if (cellRect(c).contains(p)) return c;
    }
    return null;
  }

  UnitKind? _kindAt(Offset p) {
    for (var i = 0; i < _shopRects.length; i++) {
      if (_shopRects[i].contains(p)) return config.kinds[i];
    }
    return null;
  }

  // ----------------------------------------------------------------- input

  @override
  void onTapUp(TapUpEvent event) {
    if (!_layoutReady || isOver) return;
    final p = event.canvasPosition.toOffset();
    if (_fightRect.contains(p)) {
      if (!fight()) _shakeAt(_fightRect);
      return;
    }
    final kind = _kindAt(p);
    if (kind != null && buy(kind) == null) _shakeAt(shopRect(kind));
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (!_layoutReady || isOver || !run.isPlanning || _pointer != null) {
      return;
    }
    final p = event.canvasPosition.toOffset();
    final cell = _cellAt(p);
    if (cell != null && run.grid[cell] != null) {
      _pointer = event.pointerId;
      _dragCell = cell;
      _dragAt = p;
      return;
    }
    final kind = _kindAt(p);
    if (kind != null) {
      if (!run.canBuy(kind)) {
        _reject();
        _shakeAt(shopRect(kind));
        return;
      }
      _pointer = event.pointerId;
      _dragKind = kind;
      _dragAt = p;
    }
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    _dragAt = fingerOf(event);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    final from = _dragCell;
    final kind = _dragKind;
    final to = _cellAt(_dragAt);
    final overShop = _shop.contains(_dragAt);
    _endDrag();
    if (from != null) {
      if (overShop) {
        sellUnit(from);
      } else if (to != null && to != from) {
        moveUnit(from, to);
      }
    } else if (kind != null && to != null) {
      if (buy(kind, to) == null) _shakeAt(cellRect(to));
    }
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) _endDrag();
    super.onDragCancel(event);
  }

  void _endDrag() {
    _pointer = null;
    _dragCell = null;
    _dragKind = null;
  }

  void _shakeAt(Rect rect) {
    _rejectRect = rect;
    _rejectAge = 0;
  }

  // ---------------------------------------------------------------- actions

  bool get isOver => result.value != null;

  /// Buys [kind] into [cell] (or the first free cell that suits it).
  int? buy(UnitKind kind, [int? cell]) {
    if (isOver) return null;
    final before = cell == null ? null : run.grid[cell];
    final at = run.buy(kind, cell);
    if (at == null) {
      _reject();
      return null;
    }
    _touched = true;
    if (before != null) {
      _merged(at);
    } else {
      setup.sounds.tap();
      _haptic();
    }
    _updateStatus();
    return at;
  }

  /// Moves, merges or swaps units on the player's grid.
  GridMove moveUnit(int from, int to) {
    if (isOver) return GridMove.none;
    final move = run.move(from, to);
    switch (move) {
      case GridMove.none:
        _reject();
      case GridMove.merged:
        _touched = true;
        _merged(to);
      case GridMove.moved || GridMove.swapped:
        _touched = true;
        setup.sounds.tap();
        _haptic();
    }
    _updateStatus();
    return move;
  }

  /// Sells the unit in [cell] for its full value.
  bool sellUnit(int cell) {
    if (isOver || !run.sell(cell)) {
      _reject();
      return false;
    }
    _touched = true;
    setup.sounds.whoosh();
    _haptic();
    _updateStatus();
    return true;
  }

  /// Starts the next battle.
  bool fight() {
    if (isOver || !run.fight()) {
      _reject();
      return false;
    }
    _endDrag();
    _endWait = 0;
    setup.sounds.whoosh();
    _haptic();
    _updateStatus();
    return true;
  }

  void _merged(int cell) {
    setup.sounds.complete(min(run.grid[cell]!.tier, 6));
    if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    if (_layoutReady) _bursts.add(_Burst(cellRect(cell).center));
  }

  void _reject() => setup.sounds.blocked();

  void _haptic() {
    if (setup.haptics) unawaited(HapticFeedback.lightImpact());
  }

  void _updateStatus() {
    final n = config.battleCount;
    final battle = n > 1 ? ' · Battle ${run.battleIndex + 1}/$n' : '';
    status.value = 'Coins ${run.coins}$battle · Army ${run.grid.unitCount}';
  }

  // ------------------------------------------------------- screen reader

  /// Unit picked by a screen reader tap, waiting for a cell to move to.
  int? _pickedCell;

  /// [_pickedCell] while it still holds a unit in planning, else null.
  int? get pickedCell {
    final c = _pickedCell;
    if (c == null || !run.isPlanning || run.grid[c] == null) return null;
    return c;
  }

  /// Screen reader tap on own [cell]: picks a unit, or moves (merges,
  /// swaps) the picked one there. Tapping the picked unit drops it.
  void tapCellForReader(int cell) {
    if (isOver || !run.isPlanning) return;
    final from = pickedCell;
    _pickedCell = null;
    if (from == null) {
      if (run.grid[cell] == null) {
        _reject();
        _shakeAt(cellRect(cell));
        return;
      }
      _pickedCell = cell;
      setup.sounds.tap();
    } else if (from == cell) {
      setup.sounds.tap();
    } else if (moveUnit(from, cell) == GridMove.none) {
      _shakeAt(cellRect(cell));
    }
  }

  static const List<String> _rowNames = ['front', 'middle', 'back'];

  String _unitName(Unit u) => '${u.kind.title.toLowerCase()} tier ${u.tier}';

  String _cellText(int cell, {required bool enemy}) =>
      '${enemy ? 'Enemy' : 'Your'} ${_rowNames[MusterGrid.rowOf(cell)]} '
      'row, column ${MusterGrid.colOf(cell) + 1}';

  /// 'brawler tier 1 times 2, archer tier 2' for the units of [grid].
  String _armyText(MusterGrid grid) {
    final counts = <Unit, int>{};
    for (final u in grid.cells) {
      if (u != null) counts[u] = (counts[u] ?? 0) + 1;
    }
    if (counts.isEmpty) return 'no units';
    return [
      for (final e in counts.entries)
        e.value > 1 ? '${_unitName(e.key)} times ${e.value}' : _unitName(e.key),
    ].join(', ');
  }

  @override
  String get semanticsSummary {
    final n = config.battleCount;
    final battle = n > 1 ? 'Battle ${run.battleIndex + 1} of $n. ' : '';
    if (run.phase == MusterPhase.battle) {
      final b = run.battle!;
      return '${battle}Fighting: your army ${b.aliveCount(true)}, '
          'enemy ${b.aliveCount(false)}';
    }
    final picked = pickedCell;
    return [
      '${battle}Coins ${run.coins}',
      'Your army: ${_armyText(run.grid)}',
      'Enemy army: ${_armyText(run.enemy)}',
      if (picked != null)
        '${_unitName(run.grid[picked]!)} picked, tap a cell to move or merge',
    ].join('. ');
  }

  /// While planning: own cells (tap to pick, tap another to move or
  /// merge, long press to sell), enemy cells (read only), the shop and
  /// Fight. During a battle: the field with the counts.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (!_layoutReady) return const [];
    if (!run.isPlanning) {
      return [ArcadeSemanticsNode(rect: _field, label: semanticsSummary)];
    }
    final picked = pickedCell;
    final enemy = run.enemy;
    return [
      for (var c = 0; c < MusterGrid.cellCount; c++)
        if (enemy[c] != null)
          ArcadeSemanticsNode(
            rect: _enemyCellRect(c),
            label: '${_cellText(c, enemy: true)}, ${_unitName(enemy[c]!)}',
          ),
      for (var c = 0; c < MusterGrid.cellCount; c++)
        ArcadeSemanticsNode(
          rect: cellRect(c),
          label: _ownCellLabel(c, picked),
          onTap: () => tapCellForReader(c),
          onLongPress: run.grid[c] == null
              ? null
              : () {
                  if (_pickedCell == c) _pickedCell = null;
                  sellUnit(c);
                },
        ),
      for (final kind in config.kinds)
        ArcadeSemanticsNode(
          rect: shopRect(kind),
          label:
              'Buy ${kind.title.toLowerCase()} for '
              '${plural(kind.price, 'coin')}'
              '${run.canBuy(kind) ? '' : ', not enough coins'}',
          onTap: () {
            if (buy(kind) == null) _shakeAt(shopRect(kind));
          },
        ),
      ArcadeSemanticsNode(
        rect: _fightRect,
        label: run.grid.unitCount == 0
            ? 'Fight, buy a unit first'
            : 'Fight with ${plural(run.grid.unitCount, 'unit')}',
        onTap: () {
          if (!fight()) _shakeAt(_fightRect);
        },
      ),
    ];
  }

  String _ownCellLabel(int c, int? picked) {
    final u = run.grid[c];
    final name = _cellText(c, enemy: false);
    if (u == null) {
      return picked == null ? '$name, empty' : '$name, empty, tap to move here';
    }
    if (picked == c) return '$name, ${_unitName(u)}, picked, tap to drop';
    if (picked != null) {
      final action = run.grid[picked]!.canMergeWith(u) ? 'merge' : 'swap';
      return '$name, ${_unitName(u)}, tap to $action';
    }
    return '$name, ${_unitName(u)}, long press to sell for '
        '${plural(u.value, 'coin')}';
  }

  // ---------------------------------------------------------------- update

  @override
  void update(double dt) {
    super.update(dt);
    final frame = setup.frame(dt, maxFrame);
    _time += frame;
    _rejectAge += frame;
    for (final b in _bursts) {
      b.age += frame;
    }
    _bursts.removeWhere((b) => b.age >= _Burst.life);
    if (isOver || run.phase != MusterPhase.battle) return;
    final battle = run.battle!;
    if (!battle.isOver) {
      battle.advance(frame * battleSpeed);
      return;
    }
    battle.advance(frame);
    _endWait += frame;
    if (_endWait < afterBattle) return;
    final timedOut = battle.time >= MusterBattle.timeLimit;
    final retriesBefore = run.retries;
    run.settle();
    _updateStatus();
    switch (run.phase) {
      case MusterPhase.won:
        finish(ArcadeResult.won(run.stars));
      case MusterPhase.lost:
        finish(ArcadeResult.lost(timedOut ? 'Time ran out' : 'Your army fell'));
      case MusterPhase.plan when run.retries > retriesBefore:
        // Zen: the lost battle goes back to planning.
        setup.sounds.whoosh();
      case MusterPhase.plan:
        setup.sounds.complete(run.battleIndex + 1);
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
      case MusterPhase.battle:
        break;
    }
  }

  // ---------------------------------------------------------------- render

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!_layoutReady) return;
    _text.scaler = setup.textScaler;
    _renderField(canvas);
    if (run.phase == MusterPhase.battle) {
      _renderBattle(canvas, run.battle!);
    } else {
      _renderPlan(canvas);
    }
    _renderBursts(canvas);
    _renderControls(canvas);
    _renderDrag(canvas);
    _renderReject(canvas);
  }

  void _glass(Canvas canvas, RRect r) {
    canvas.drawRRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.outerRect.topCenter,
          r.outerRect.bottomCenter,
          [AppColors.glassFill, AppColors.glassFillLow],
        ),
    );
    canvas.drawRRect(r, _paint.stroke(AppColors.glassBorder));
  }

  void _renderField(Canvas canvas) {
    final panel = RRect.fromRectAndRadius(
      _field.inflate(4),
      const Radius.circular(AppRadii.card),
    );
    _glass(canvas, panel);
    // The gap between the armies.
    final mid = _toScreen(0, MusterGrid.rows + MusterField.gap / 2).dy;
    canvas.drawLine(
      Offset(_field.left + 12, mid),
      Offset(_field.right - 12, mid),
      _paint.stroke(AppColors.glassBorder, 2),
    );
    final planning = run.isPlanning;
    for (var c = 0; c < MusterGrid.cellCount; c++) {
      final pr = cellRect(c).deflate(5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(pr, const Radius.circular(14)),
        _paint.fill(AppColors.well.withValues(alpha: planning ? 0.7 : 0.3)),
      );
      final er = _enemyCellRect(c).deflate(5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(er, const Radius.circular(14)),
        _paint.fill(AppColors.well.withValues(alpha: 0.3)),
      );
    }
  }

  void _renderPlan(Canvas canvas) {
    final enemy = run.enemy;
    for (var c = 0; c < MusterGrid.cellCount; c++) {
      final u = enemy[c];
      if (u == null) continue;
      _paint.unit(
        canvas,
        _enemyCellRect(c).center,
        u.radius * _cell,
        u,
        player: false,
      );
    }
    final target = _pointer != null ? _cellAt(_dragAt) : null;
    final dragged = _dragCell != null ? run.grid[_dragCell!] : null;
    final dragUnit = dragged ?? (_dragKind != null ? Unit(_dragKind!) : null);
    for (var c = 0; c < MusterGrid.cellCount; c++) {
      final rect = cellRect(c);
      final u = run.grid[c];
      // Where a drag would land, and whether it merges there.
      if (target == c && dragUnit != null && c != _dragCell) {
        final merges = u != null && u.canMergeWith(dragUnit);
        final ok = u == null || merges || dragged != null;
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(5), const Radius.circular(14)),
          _paint.stroke(ok ? AppColors.accentMint : AppColors.danger, 2.5),
        );
      } else if (dragUnit != null &&
          u != null &&
          u.canMergeWith(dragUnit) &&
          c != _dragCell) {
        final pulse = 0.4 + 0.4 * sin(_time * 6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(5), const Radius.circular(14)),
          _paint.stroke(AppColors.accentLavender.withValues(alpha: pulse), 2),
        );
      }
      if (u == null || c == _dragCell) continue;
      _paint.unit(canvas, rect.center, u.radius * _cell, u, player: true);
    }
  }

  void _renderBattle(Canvas canvas, MusterBattle b) {
    for (final f in b.fighters) {
      if (!f.alive && f.deadAge > 0.4) continue;
      final alpha = f.alive ? 1.0 : 1 - f.deadAge / 0.4;
      final c = _toScreen(f.x, f.y);
      final r = f.radius * _cell;
      final flash = f.hitAge < 0.12 ? 0.6 : 0.0;
      _paint.unit(
        canvas,
        c,
        r,
        f.unit,
        player: f.isPlayer,
        alpha: alpha,
        flash: flash,
      );
      if (f.alive && f.hp < f.unit.maxHp) {
        final share = f.hp / f.unit.maxHp;
        _paint.bar(
          canvas,
          Rect.fromCenter(
            center: c - Offset(0, r + 7),
            width: r * 1.8,
            height: 4,
          ),
          share,
          f.isPlayer ? MusterPainter.playerColor : MusterPainter.enemyColor,
        );
      }
    }
    for (final e in b.fx) {
      final k = e.age / BattleFx.life;
      final from = _toScreen(e.fromX, e.fromY);
      final to = _toScreen(e.toX, e.toY);
      final color = e.player
          ? MusterPainter.playerColor
          : MusterPainter.enemyColor;
      switch (e.kind) {
        case FxKind.arrow:
          final head = Offset.lerp(from, to, min(1, k * 1.6))!;
          final tail = Offset.lerp(from, to, max(0, k * 1.6 - 0.25))!;
          canvas.drawLine(tail, head, _paint.stroke(color, 2.5));
        case FxKind.hit:
          canvas.drawCircle(
            to,
            6 + 12 * k,
            _paint.stroke(color.withValues(alpha: 1 - k), 3 * (1 - k)),
          );
        case FxKind.heal:
          final p = to - Offset(0, 10 + 16 * k);
          final s = 6.0;
          final heal = AppColors.accentMint.withValues(alpha: 1 - k);
          canvas.drawLine(
            p - Offset(s, 0),
            p + Offset(s, 0),
            _paint.stroke(heal, 3),
          );
          canvas.drawLine(
            p - Offset(0, s),
            p + Offset(0, s),
            _paint.stroke(heal, 3),
          );
      }
    }
    if (b.isOver) {
      _text.paintCentered(
        canvas,
        b.playerWon! ? 'Victory!' : 'Defeat',
        _field.center,
        size: 34,
        color: b.playerWon! ? AppColors.accentMint : AppColors.danger,
        weight: FontWeight.w800,
      );
    }
  }

  String get _captionText {
    if (run.phase == MusterPhase.battle) {
      final b = run.battle!;
      return 'Your army ${b.aliveCount(true)} · Enemy ${b.aliveCount(false)}';
    }
    if (_dragCell != null) {
      return 'Drop on an equal unit to merge · on the shop to sell';
    }
    final hint = config.hint;
    if (hint != null && run.battleIndex == 0) return hint;
    if (run.battleIndex > 0) {
      return 'Survivors fight on · +${config.reward} coins';
    }
    return 'Drag units to move or merge them';
  }

  void _renderControls(Canvas canvas) {
    _text.paintCentered(
      canvas,
      _captionText,
      _caption.center,
      size: 13,
      color: AppColors.textMuted,
      weight: FontWeight.w600,
      maxWidth: _caption.width,
    );
    final selling = _dragCell != null && run.grid[_dragCell!] != null;
    if (selling) {
      final r = RRect.fromRectAndRadius(_shop, const Radius.circular(20));
      final over = _shop.contains(_dragAt);
      _glass(canvas, r);
      canvas.drawRRect(
        r,
        _paint.stroke(over ? AppColors.danger : AppColors.glassBorder, 2),
      );
      _text.paintCentered(
        canvas,
        'Sell +${run.grid[_dragCell!]!.value}',
        _shop.center,
        size: 18,
        color: AppColors.text,
      );
    } else {
      for (var i = 0; i < _shopRects.length; i++) {
        final rect = _shopRects[i];
        final kind = config.kinds[i];
        final afford = run.canBuy(kind);
        final r = RRect.fromRectAndRadius(rect, const Radius.circular(20));
        _glass(canvas, r);
        _paint.unit(
          canvas,
          Offset(rect.center.dx, rect.top + rect.height * 0.33),
          min(15, rect.height * 0.21),
          Unit(kind),
          player: true,
          alpha: afford ? 1 : 0.35,
        );
        _text.paintCentered(
          canvas,
          '${kind.title} ${kind.price}',
          Offset(rect.center.dx, rect.bottom - rect.height * 0.2),
          size: 12,
          maxWidth: rect.width - 8,
          color: afford ? AppColors.text : AppColors.textMuted,
          weight: FontWeight.w600,
        );
      }
    }
    final planning = run.isPlanning;
    final ready = planning && run.grid.unitCount > 0;
    final button = RRect.fromRectAndRadius(
      _fightRect,
      const Radius.circular(AppRadii.pill),
    );
    if (ready) {
      canvas.drawRRect(
        button,
        Paint()
          ..shader = ui.Gradient.linear(
            _fightRect.centerLeft,
            _fightRect.centerRight,
            [AppColors.accentMint, AppColors.accentLavender],
          ),
      );
    } else {
      canvas.drawRRect(button, _paint.fill(AppColors.glassStrong));
      canvas.drawRRect(button, _paint.stroke(AppColors.glassBorder));
    }
    final n = config.battleCount;
    final label = planning
        ? (n > 1
              ? '${setup.l10n.fightButton} ${run.battleIndex + 1}/$n · Coins ${run.coins}'
              : '${setup.l10n.fightButton} · Coins ${run.coins}')
        : 'Battle ${run.battleIndex + 1}/$n';
    _text.paintCentered(
      canvas,
      label,
      _fightRect.center,
      size: 18,
      maxWidth: _fightRect.width - 24,
      color: ready ? AppColors.textOnAccent : AppColors.textMuted,
      weight: FontWeight.w800,
    );
  }

  void _renderDrag(Canvas canvas) {
    if (_pointer == null) return;
    final unit = _dragCell != null
        ? run.grid[_dragCell!]
        : (_dragKind != null ? Unit(_dragKind!) : null);
    if (unit == null) return;
    _paint.unit(
      canvas,
      _dragAt - const Offset(0, 24),
      unit.radius * _cell * 1.1,
      unit,
      player: true,
      alpha: 0.9,
    );
  }

  void _renderBursts(Canvas canvas) {
    for (final b in _bursts) {
      final k = b.age / _Burst.life;
      canvas.drawCircle(
        b.center,
        14 + 30 * k,
        _paint.stroke(AppColors.accentLavender.withValues(alpha: 1 - k), 3),
      );
    }
  }

  void _renderReject(Canvas canvas) {
    final rect = _rejectRect;
    if (rect == null || _rejectAge >= 0.35) return;
    final k = _rejectAge / 0.35;
    final dx = sin(_rejectAge * 60) * 4 * (1 - k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(Offset(dx, 0)).inflate(2),
        const Radius.circular(20),
      ),
      _paint.stroke(AppColors.danger.withValues(alpha: 1 - k), 2.5),
    );
  }
}

/// Ring shown on a merge.
class _Burst {
  _Burst(this.center);

  static const double life = 0.45;

  final Offset center;
  double age = 0;
}
