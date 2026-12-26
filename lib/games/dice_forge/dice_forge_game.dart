import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import 'forge_levels.dart';
import 'forge_model.dart';
import 'forge_painter.dart';

/// A floating number over the foe or over your health bar.
class ForgePop {
  ForgePop(this.text, this.color, {required this.onFoe});

  final String text;
  final Color color;
  final bool onFoe;
  double age = 0;
}

/// Dice Forge: roll five dice and feed them into the parts of your
/// machine, then fire it at the foe.
///
/// Every part has a rule (any die, a pair, a 5 or 6, a run of three...)
/// and an effect (deal damage, block, heal, double the next part, give a
/// reroll). The foe shows what it will do this round, so you choose
/// between hitting hard and blocking. Dice left in the tray are lost.
/// A tap picks a die and a tap on a part puts it in; dice can also be
/// dragged. A tap on a placed die sends it back.
///
/// [ForgeBattle] holds every rule; this class lays the screen out and
/// passes the taps on. The level is won when the last foe falls, with
/// stars from the health left, see [forgeStars]; it is lost when your
/// health runs out.
class DiceForgeGame extends ArcadeLevelGame with TapCallbacks, DragCallbacks {
  DiceForgeGame(super.setup)
    : battle = ForgeBattle(buildForgeLevel(setup.level)) {
    _updateStatus();
  }

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  /// Seconds a floating number lives.
  static const double popLife = 1.1;

  final ForgeBattle battle;
  final ForgePainter _painter = ForgePainter();

  /// Die picked by a tap, waiting for a part.
  int? selected;

  /// Die being dragged and where the finger is.
  int? dragDie;
  Offset dragAt = Offset.zero;
  int? _pointer;

  /// What the last firing did, in words.
  String log = '';

  /// Shake of the foe card and of your health bar, from 1 down to 0.
  double foeHit = 0;
  double youHit = 0;

  /// Outline around the tray dice that says "pick one first", from 1 down
  /// to 0.
  double pickHint = 0;

  final List<ForgePop> pops = [];
  double clock = 0;

  /// A second tap on Fire this soon belongs to a double tap.
  static const double _doubleTapSeconds = 0.4;
  double _firedAt = double.negativeInfinity;
  bool _touched = false;

  // Screen layout, set in onGameResize.
  Rect foeRect = Rect.zero;
  Rect logRect = Rect.zero;
  Rect machineRect = Rect.zero;
  Rect playerRect = Rect.zero;
  Rect trayRect = Rect.zero;
  Rect rerollRect = Rect.zero;
  Rect fireRect = Rect.zero;
  double dieSize = 0;

  @override
  bool get hasProgress => _touched;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    final args = move.substring(1).split(' ');
    int at(int i) => int.parse(args[i]);
    switch (move[0]) {
      case _placeMove:
        placeDie(at(0), at(1));
      case _takeMove:
        _takeBack(at(0));
      case _rerollMove:
        rerollDie(at(0));
      case _chooseMove:
        choose(at(0));
      case _fireMove:
        fire();
    }
  }

  static const String _placeMove = 'p';
  static const String _takeMove = 'u';
  static const String _rerollMove = 'r';
  static const String _chooseMove = 'c';
  static const String _fireMove = 'f';

  /// Takes [die] out of its part. False when the part is locked.
  bool _takeBack(int die) {
    if (!battle.unplace(die)) return false;
    logMove('$_takeMove$die');
    return true;
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  bool get laidOut => dieSize > 0;

  /// Below 1 on a screen too short for every part. Every rectangle is in
  /// the unscaled layout.
  double _scale = 1;
  double get viewScale => _scale;

  /// Height of the foe card: a share of the screen between two limits.
  static const double _foeShare = 0.16;
  static const double _minFoe = 100;

  /// Smallest part that still holds its texts and dice wells.
  static const double minSlotHeight = 88;

  /// Where the rule of a part ends, from the top of the part.
  static const double _ruleBottom = 45;
  static const double _wellMargin = 10;

  /// A machine of three rows with parts at their full height.
  static const double _fullHeight = 760;

  @override
  Size get fullSize => const Size(maxWidth, _fullHeight);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _layOut();
  }

  /// Lays the screen out for the parts the machine has now.
  void _layOut() {
    const pad = 12.0, gap = 10.0, buttonH = 58.0, playerH = 46.0;
    const dieMax = 72.0, logH = 24.0 + 4 + 4;
    final rows = _machineRows;
    final machineH = max(
      _minOffersHeight,
      rows * minSlotHeight + (rows - 1) * gap,
    );
    final rest =
        pad * 2 + logH + gap * 3 + playerH + dieMax + 16 + buttonH + machineH;
    _scale = ArcadeLevelGame.fitScale(
      size.y,
      max(rest + _minFoe, rest / (1 - _foeShare)),
    );
    final screenW = size.x / _scale;
    final h = size.y / _scale;
    final width = min(screenW, maxWidth) - pad * 2;
    final left = (screenW - width) / 2;
    final foeH = (h * _foeShare).clamp(_minFoe, 140.0);
    foeRect = Rect.fromLTWH(left, pad, width, foeH);
    logRect = Rect.fromLTWH(left, foeRect.bottom + 4, width, 24);
    rerollRect = Rect.fromLTWH(
      left,
      h - pad - buttonH,
      width * 0.42 - gap / 2,
      buttonH,
    );
    fireRect = Rect.fromLTRB(
      rerollRect.right + gap,
      rerollRect.top,
      left + width,
      rerollRect.bottom,
    );
    if (setup.leftHanded) {
      final right = left + width;
      fireRect = fireRect.shift(Offset(left - fireRect.left, 0));
      rerollRect = rerollRect.shift(Offset(right - rerollRect.right, 0));
    }
    dieSize = min(dieMax, (width - gap * 4) / forgeDiceCount);
    trayRect = Rect.fromLTWH(
      left,
      rerollRect.top - gap - dieSize - 16,
      width,
      dieSize + 16,
    );
    playerRect = Rect.fromLTWH(
      left,
      trayRect.top - gap - playerH,
      width,
      playerH,
    );
    machineRect = Rect.fromLTRB(
      left,
      logRect.bottom + 4,
      left + width,
      playerRect.top - gap,
    );
  }

  int get _machineRows => max(2, (battle.machine.length + 1) ~/ 2);

  /// Room for the three cards of a new part and the line above them.
  static const double _minOffersHeight = 250;

  /// Rectangle of part [slot] of the machine: two columns, as many rows
  /// as needed.
  Rect slotRect(int slot) {
    const gap = 10.0;
    final rows = _machineRows;
    final h = min(108.0, (machineRect.height - gap * (rows - 1)) / rows);
    final w = (machineRect.width - gap) / 2;
    final top =
        machineRect.top +
        (machineRect.height - rows * h - (rows - 1) * gap) / 2;
    return Rect.fromLTWH(
      machineRect.left + (slot % 2) * (w + gap),
      top + (slot ~/ 2) * (h + gap),
      w,
      h,
    );
  }

  /// Size of a die well inside a part.
  double wellSize(int slot) {
    final r = slotRect(slot);
    final underRule = r.height - _ruleBottom - _wellMargin;
    return min(40.0, min(underRule, (r.width - 64) / 3 - 6));
  }

  /// Rectangle of well [index] of part [slot].
  Rect wellRect(int slot, int index) {
    final r = slotRect(slot);
    final s = wellSize(slot);
    return Rect.fromLTWH(
      r.left + 10 + index * (s + 6),
      r.bottom - _wellMargin - s,
      s,
      s,
    );
  }

  /// Rectangle of die [die] in the tray.
  Rect trayDieRect(int die) {
    final gap =
        (trayRect.width - dieSize * forgeDiceCount) / (forgeDiceCount - 1);
    return Rect.fromLTWH(
      trayRect.left + die * (dieSize + gap),
      trayRect.top + 8,
      dieSize,
      dieSize,
    );
  }

  /// Where die [die] is drawn now: in the tray or in a well.
  Rect dieRect(int die) {
    final slot = battle.slotOf(die);
    if (slot < 0) return trayDieRect(die);
    return wellRect(slot, battle.machine[slot].dice.indexOf(die));
  }

  /// Rectangle of offer card [index] while picking a new part.
  Rect offerRect(int index) {
    const gap = 12.0;
    final top = machineRect.top + 36;
    final h = min(96.0, (machineRect.bottom - top - gap * 2) / 3);
    return Rect.fromLTWH(
      machineRect.left,
      top + index * (h + gap),
      machineRect.width,
      h,
    );
  }

  int? _dieAt(Offset p) {
    for (var d = 0; d < battle.dice.length; d++) {
      if (dieRect(d).inflate(4).contains(p)) return d;
    }
    return null;
  }

  int? _slotAt(Offset p) {
    for (var s = 0; s < battle.machine.length; s++) {
      if (slotRect(s).contains(p)) return s;
    }
    return null;
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (!laidOut || result.value != null) return;
    tapAt(event.canvasPosition.toOffset() / _scale);
  }

  /// Handles a tap at [p] on the screen. Public for tests.
  @visibleForTesting
  void tapAt(Offset p) {
    if (battle.phase == ForgePhase.choosing) {
      for (var i = 0; i < battle.offers.length; i++) {
        if (offerRect(i).contains(p)) choose(i);
      }
      return;
    }
    if (battle.phase != ForgePhase.placing) return;
    if (fireRect.contains(p)) {
      tapFire();
      return;
    }
    if (rerollRect.contains(p)) {
      _tapReroll();
      return;
    }
    final die = _dieAt(p);
    if (die != null) {
      tapDie(die);
      return;
    }
    final slot = _slotAt(p);
    if (slot != null) tapSlot(slot);
  }

  /// A tap on Fire. The next round is dealt at once, so without a short
  /// wait a double tap would play it with an empty machine.
  void tapFire() {
    if (clock - _firedAt < _doubleTapSeconds) return;
    _firedAt = clock;
    fire();
  }

  void _tapReroll() {
    final die = selected;
    if (die != null && rerollDie(die)) return;
    setup.sounds.blocked();
    if (die == null && battle.rerollsLeft > 0) pickHint = 1;
  }

  /// A tap on die [die]: a tray die gets picked (or unpicked), a placed
  /// die goes back to the tray.
  void tapDie(int die) {
    if (battle.inTray(die)) {
      selected = selected == die ? null : die;
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      return;
    }
    if (_takeBack(die)) {
      _touched = true;
      setup.sounds.tap();
      _updateStatus();
    } else {
      setup.sounds.blocked();
    }
  }

  /// A tap on part [slot]: puts the picked die in.
  void tapSlot(int slot) {
    final die = selected;
    if (die == null) return;
    placeDie(die, slot);
  }

  /// Puts die [die] into part [slot]. Returns false when it does not fit.
  bool placeDie(int die, int slot) {
    final ok = battle.place(die, slot);
    if (ok) {
      logMove('$_placeMove$die $slot');
      _touched = true;
      selected = null;
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    } else {
      setup.sounds.blocked();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    }
    _updateStatus();
    return ok;
  }

  /// Rerolls die [die] in the tray. Returns false without rerolls.
  bool rerollDie(int die) {
    if (!battle.reroll(die)) return false;
    logMove('$_rerollMove$die');
    _touched = true;
    setup.sounds.whoosh();
    _updateStatus();
    return true;
  }

  /// Fires the machine; the foe acts after.
  void fire() {
    final foeName = battle.foe.name;
    final report = battle.fire();
    if (report == null) return;
    logMove(_fireMove);
    _touched = true;
    selected = null;
    final parts = <String>[];
    if (report.dealt > 0 || report.soaked > 0) {
      parts.add(
        report.soaked > 0
            ? 'Hit ${report.dealt} (${report.soaked} guarded)'
            : 'Hit ${report.dealt}',
      );
      pops.add(
        ForgePop('-${report.dealt}', ForgePainter.hitColor, onFoe: true),
      );
      if (report.dealt > 0) foeHit = 1;
    }
    if (report.healed > 0) {
      parts.add('Healed ${report.healed}');
      pops.add(
        ForgePop('+${report.healed}', ForgePainter.healColor, onFoe: false),
      );
    }
    if (report.killed) {
      parts.add('$foeName is down!');
    } else {
      if (report.taken > 0 || report.blocked > 0) {
        parts.add(
          report.blocked > 0
              ? 'Took ${report.taken} (${report.blocked} blocked)'
              : 'Took ${report.taken}',
        );
      }
      if (report.taken > 0) {
        youHit = 1;
        pops.add(
          ForgePop('-${report.taken}', ForgePainter.hitColor, onFoe: false),
        );
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
      }
      if (report.foeHealed > 0) parts.add('Foe healed ${report.foeHealed}');
    }
    log = parts.isEmpty ? 'The machine idled' : parts.join(' · ');
    if (report.killed) {
      setup.sounds.complete(min(battle.fight + 2, 5));
    } else if (report.dealt > 0) {
      setup.sounds.complete(1);
    } else {
      setup.sounds.whoosh();
    }
    _afterFire();
  }

  void _afterFire() {
    _updateStatus();
    switch (battle.phase) {
      case ForgePhase.won:
        if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
        finish(ArcadeResult.won(forgeStars(battle.hp, battle.maxHp)));
      case ForgePhase.lost:
        finish(ArcadeResult.lost('${battle.foe.name} broke your forge'));
      case ForgePhase.placing || ForgePhase.choosing:
        break;
    }
  }

  /// Picks offer [index] while choosing a new part.
  void choose(int index) {
    if (!battle.choose(index)) return;
    logMove('$_chooseMove$index');
    // The new part may need another row.
    if (laidOut) _layOut();
    setup.sounds.complete(2);
    if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    log = 'New foe: ${battle.foe.name}';
    _updateStatus();
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || !laidOut || result.value != null) return;
    if (battle.phase != ForgePhase.placing) return;
    final p = event.canvasPosition.toOffset() / _scale;
    final die = _dieAt(p);
    if (die == null) return;
    final slot = battle.slotOf(die);
    if (slot >= 0 && battle.machine[slot].locked) return;
    _pointer = event.pointerId;
    dragDie = die;
    dragAt = p;
    selected = null;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (event.pointerId != _pointer) return;
    dragAt += event.localDelta.toOffset() / _scale;
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    _pointer = null;
    final die = dragDie;
    dragDie = null;
    if (die != null) dropDie(die, dragAt);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) {
      _pointer = null;
      dragDie = null;
    }
    super.onDragCancel(event);
  }

  /// Drops die [die] at [p]: into the part there, or back to the tray
  /// when not over a part.
  @visibleForTesting
  void dropDie(int die, Offset p) {
    final from = battle.slotOf(die);
    final target = _slotAt(p);
    if (target == null) {
      if (from >= 0) tapDie(die);
      return;
    }
    if (target == from) return;
    if (from >= 0) _takeBack(die);
    if (!placeDie(die, target) && from >= 0 && battle.place(die, from)) {
      logMove('$_placeMove$die $from');
    }
  }

  @override
  String get semanticsSummary {
    final b = battle;
    final fights = b.level.foes.length;
    return [
      if (fights > 1) 'Fight ${b.fight + 1} of $fights',
      'health ${b.hp} of ${b.maxHp}',
      'round ${b.round}',
      '${b.foe.name} ${b.foeHp} health, ${spokenStatus(b.intent.label)}',
      if (b.rerollsLeft > 0) plural(b.rerollsLeft, 'reroll'),
    ].join(', ');
  }

  /// Nodes for the foe, every part, every die, reroll and fire, or the
  /// offer cards while picking a new part. A tap does what a finger tap
  /// on it does.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes => [
    for (final node in _layoutNodes) node.scaled(_scale),
  ];

  List<ArcadeSemanticsNode> get _layoutNodes {
    if (!laidOut || result.value != null) return const [];
    final b = battle;
    if (b.phase == ForgePhase.choosing) {
      return [
        for (var i = 0; i < b.offers.length; i++)
          ArcadeSemanticsNode(
            rect: offerRect(i),
            label: 'New part: ${_partWords(b.offers[i])}',
            onTap: () => tapAt(offerRect(i).center),
          ),
      ];
    }
    if (b.phase != ForgePhase.placing) return const [];
    return [
      ArcadeSemanticsNode(
        rect: foeRect,
        label:
            '${b.foe.name}, ${b.foeHp} health, '
            'next: ${spokenStatus(b.intent.label)}',
      ),
      for (var s = 0; s < b.machine.length; s++)
        ArcadeSemanticsNode(
          rect: slotRect(s),
          label: _slotLabel(s),
          onTap: () => tapSlot(s),
        ),
      for (var d = 0; d < b.dice.length; d++)
        ArcadeSemanticsNode(
          rect: dieRect(d),
          label: b.inTray(d)
              ? 'Die ${b.dice[d]}, in tray${selected == d ? ', picked' : ''}'
              : 'Die ${b.dice[d]}, in ${b.machine[b.slotOf(d)].kind.title}, '
                    'tap to take it back',
          onTap: () => tapDie(d),
        ),
      if (b.rerollsLeft > 0)
        ArcadeSemanticsNode(
          rect: rerollRect,
          label: 'Reroll picked die, ${plural(b.rerollsLeft, 'reroll')} left',
          onTap: () => tapAt(rerollRect.center),
        ),
      ArcadeSemanticsNode(rect: fireRect, label: 'Fire', onTap: tapFire),
    ];
  }

  static String _partWords(SlotKind kind) =>
      '${kind.title}, takes ${kind.rule.toLowerCase()}, '
      '${spokenStatus(kind.effect).toLowerCase()}';

  String _slotLabel(int s) {
    final slot = battle.machine[s];
    final dice = [for (final d in slot.dice) battle.dice[d]];
    return [
      'Part: ${_partWords(slot.kind)}',
      if (dice.isEmpty) 'empty' else 'holds ${dice.join(' and ')}',
      if (selected != null) 'tap to put the picked die in',
    ].join(', ');
  }

  void _updateStatus() {
    final b = battle;
    final fights = b.level.foes.length;
    final fight = fights > 1 ? 'Fight ${b.fight + 1}/$fights · ' : '';
    status.value = '${fight}HP ${b.hp}/${b.maxHp} · Round ${b.round}';
  }

  @override
  bool get isMoving =>
      foeHit > 0 ||
      youHit > 0 ||
      pickHint > 0 ||
      pops.isNotEmpty ||
      clock - _firedAt < _doubleTapSeconds;

  @override
  void update(double dt) {
    super.update(dt);
    final frame = min(dt, 0.05);
    clock += frame;
    foeHit = max(0, foeHit - frame * 2.5);
    youHit = max(0, youHit - frame * 2.5);
    pickHint = max(0, pickHint - frame);
    for (final pop in pops) {
      pop.age += frame;
    }
    pops.removeWhere((pop) => pop.age > popLife);
  }

  @override
  void render(Canvas canvas) {
    if (laidOut) {
      canvas.save();
      canvas.scale(_scale);
      _painter.render(canvas, this);
      canvas.restore();
    }
    super.render(canvas);
  }
}
