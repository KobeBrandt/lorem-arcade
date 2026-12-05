import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'dice_forge_game.dart';
import 'forge_model.dart';

/// Draws Dice Forge in the glass look of the hub: the foe card on top,
/// the machine parts in two columns, your health bar, the dice tray and
/// the two buttons at the bottom.
class ForgePainter {
  static const Color hitColor = Color(0xFFFF9F6B);
  static const Color blockColor = Color(0xFF6FA8FF);
  static const Color healColor = AppColors.accentMint;
  static const Color _ember = Color(0xFFFFD36E);

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  TextPainter _text(
    String value,
    double size,
    Color color, {
    double? maxWidth,
    FontWeight weight = FontWeight.w700,
  }) {
    final key = '$value|$size|${color.toARGB32()}|$maxWidth|${weight.value}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 160) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(fontSize: size, fontWeight: weight, color: color),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    return _texts[key] = painter;
  }

  void _centerText(Canvas canvas, TextPainter t, Offset center) =>
      t.paint(canvas, center - Offset(t.width / 2, t.height / 2));

  void _panel(Canvas canvas, Rect rect, double radius, {Color? edge}) {
    final r = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(r, _panelFill);
    if (edge != null) {
      _stroke
        ..color = edge
        ..strokeWidth = 2;
      canvas.drawRRect(r, _stroke);
    } else {
      canvas.drawRRect(r, _border);
    }
  }

  void render(Canvas canvas, DiceForgeGame game) {
    _foe(canvas, game);
    if (game.log.isNotEmpty) {
      _centerText(
        canvas,
        _text(
          game.log,
          13,
          AppColors.textMuted,
          maxWidth: game.logRect.width,
          weight: FontWeight.w500,
        ),
        game.logRect.center,
      );
    }
    final battle = game.battle;
    if (battle.phase == ForgePhase.choosing) {
      _offers(canvas, game);
    } else {
      for (var s = 0; s < battle.machine.length; s++) {
        _slot(canvas, game, s);
      }
    }
    _player(canvas, game);
    _tray(canvas, game);
    _buttons(canvas, game);
    _pops(canvas, game);
  }

  /// Sideways shake of a card that was just hit, [strength] px at full
  /// [hit]; none with reduced motion (the numbers still pop up).
  double _shakeX(DiceForgeGame game, double strength, double hit) =>
      game.setup.reduceMotion ? 0 : sin(game.clock * 60) * strength * hit;

  void _foe(Canvas canvas, DiceForgeGame game) {
    final battle = game.battle;
    final shake = _shakeX(game, 6, game.foeHit);
    final rect = game.foeRect.shift(Offset(shake, 0));
    _panel(canvas, rect, 22);
    // The foe: a little furnace creature with glowing eyes.
    final body = Rect.fromLTWH(
      rect.left + 14,
      rect.top + 14,
      rect.height - 28,
      rect.height - 28,
    );
    final palette = game.setup.style.palette;
    final tint = palette[battle.fight % palette.length];
    _fill.color = AppColors.well;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(body.width * 0.3)),
      _fill,
    );
    _fill.color = tint.withValues(alpha: 0.35 + 0.65 * game.foeHit);
    final mouth = Rect.fromCenter(
      center: body.center + Offset(0, body.height * 0.22),
      width: body.width * 0.5,
      height: body.height * 0.16,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(mouth, Radius.circular(mouth.height / 2)),
      _fill,
    );
    _fill.color = tint;
    final eyeR = body.width * 0.08;
    final blink = (game.clock % 4) < 0.12 ? 0.25 : 1.0;
    for (final dx in [-0.18, 0.18]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: body.center + Offset(body.width * dx, -body.height * 0.1),
          width: eyeR * 2,
          height: eyeR * 2 * blink,
        ),
        _fill,
      );
    }

    final textLeft = body.right + 14;
    final textWidth = rect.right - 14 - textLeft;
    _text(
      battle.foe.name,
      18,
      AppColors.text,
      maxWidth: textWidth,
    ).paint(canvas, Offset(textLeft, rect.top + 12));
    final bar = Rect.fromLTWH(textLeft, rect.top + 42, textWidth, 14);
    _bar(canvas, bar, battle.foeHp / battle.foe.hp, AppColors.danger);
    _centerText(
      canvas,
      _text('${battle.foeHp}/${battle.foe.hp}', 11, AppColors.text),
      bar.center,
    );
    if (battle.phase == ForgePhase.placing) {
      final intent = battle.intent;
      final color = intent.charging
          ? _ember
          : (intent.attack > 0 ? hitColor : blockColor);
      final label = _text(intent.label, 14, color, maxWidth: textWidth - 16);
      final pill = Rect.fromLTWH(
        textLeft,
        bar.bottom + 8,
        label.width + 18,
        label.height + 8,
      );
      _fill.color = color.withValues(alpha: 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
        _fill,
      );
      _centerText(canvas, label, pill.center);
      if (pill.bottom + 18 < rect.bottom) {
        _text(
          'Then: ${battle.nextIntent.label}',
          11,
          AppColors.textMuted,
          maxWidth: textWidth,
          weight: FontWeight.w500,
        ).paint(canvas, Offset(textLeft, pill.bottom + 4));
      }
    }
  }

  void _bar(Canvas canvas, Rect rect, double fraction, Color color) {
    final radius = Radius.circular(rect.height / 2);
    _fill.color = AppColors.well;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), _fill);
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return;
    _fill.color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, rect.top, rect.width * f, rect.height),
        radius,
      ),
      _fill,
    );
  }

  void _slot(Canvas canvas, DiceForgeGame game, int slot) {
    final battle = game.battle;
    final s = battle.machine[slot];
    final rect = game.slotRect(slot);
    final picked = game.selected ?? game.dragDie;
    Color? edge;
    if (picked != null && battle.inTray(picked) || game.dragDie != null) {
      edge = picked != null && _fits(battle, picked, slot)
          ? AppColors.accentMint
          : null;
    }
    if (s.isFull) edge ??= AppColors.accentLavender.withValues(alpha: 0.7);
    _panel(canvas, rect, 18, edge: edge);
    final w = rect.width - 20;
    _text(
      s.kind.title,
      15,
      AppColors.text,
      maxWidth: w,
    ).paint(canvas, Offset(rect.left + 10, rect.top + 8));
    _text(
      '${s.kind.rule} → ${s.kind.effect}',
      11.5,
      AppColors.textMuted,
      maxWidth: w,
      weight: FontWeight.w500,
    ).paint(canvas, Offset(rect.left + 10, rect.top + 28));

    for (var i = 0; i < s.kind.capacity; i++) {
      final well = game.wellRect(slot, i);
      _fill.color = AppColors.well;
      canvas.drawRRect(
        RRect.fromRectAndRadius(well, Radius.circular(well.width * 0.22)),
        _fill,
      );
    }
    for (final die in s.dice) {
      if (die == game.dragDie) continue;
      _die(canvas, game, game.dieRect(die), battle.dice[die]);
    }
    if (s.locked) {
      _text(
        'used',
        11,
        AppColors.textMuted,
      ).paint(canvas, game.wellRect(slot, 0).topRight + const Offset(6, 4));
    }

    final out = battle.slotOutput(slot);
    final boost = battle.boosts[slot];
    final (String label, Color color) = out.damage > 0
        ? ('${out.damage}', hitColor)
        : out.block > 0
        ? ('${out.block}', blockColor)
        : out.heal > 0
        ? ('+${out.heal}', healColor)
        : (s.kind == SlotKind.bellows && s.isFull)
        ? ('×2 ▸', _ember)
        : (boost > 1 ? '×$boost' : '', _ember);
    if (label.isNotEmpty) {
      final t = _text(label, 20, color);
      t.paint(
        canvas,
        Offset(rect.right - 10 - t.width, rect.bottom - 8 - t.height),
      );
    }
  }

  bool _fits(ForgeBattle battle, int die, int slot) {
    final from = battle.slotOf(die);
    if (from == slot) return false;
    if (from < 0) return battle.canPlace(die, slot);
    final s = battle.machine[slot];
    return s.kind.acceptsSet([
      for (final d in s.dice) battle.dice[d],
      battle.dice[die],
    ]);
  }

  void _offers(Canvas canvas, DiceForgeGame game) {
    final battle = game.battle;
    _centerText(
      canvas,
      _text('Foe down! Add a part to your forge', 16, AppColors.text),
      Offset(game.machineRect.center.dx, game.machineRect.top + 16),
    );
    for (var i = 0; i < battle.offers.length; i++) {
      final kind = battle.offers[i];
      final rect = game.offerRect(i);
      _panel(canvas, rect, 20, edge: AppColors.accentLavender);
      _text(
        kind.title,
        18,
        AppColors.text,
      ).paint(canvas, Offset(rect.left + 16, rect.top + 14));
      _text(
        '${kind.rule} → ${kind.effect}',
        14,
        AppColors.textMuted,
        maxWidth: rect.width - 32,
        weight: FontWeight.w500,
      ).paint(canvas, Offset(rect.left + 16, rect.top + 42));
    }
  }

  void _player(Canvas canvas, DiceForgeGame game) {
    final battle = game.battle;
    final shake = _shakeX(game, 5, game.youHit);
    final rect = game.playerRect.shift(Offset(shake, 0));
    _panel(canvas, rect, 16);
    final half = rect.width * 0.48;
    final bar = Rect.fromLTWH(
      rect.left + 12,
      rect.center.dy - 8,
      half - 12,
      16,
    );
    _bar(canvas, bar, battle.hp / battle.maxHp, healColor);
    _centerText(
      canvas,
      _text('HP ${battle.hp}/${battle.maxHp}', 11, AppColors.textOnAccent),
      bar.center,
    );
    if (battle.phase != ForgePhase.placing) return;
    final out = battle.output;
    final parts = [
      ('Deal ${out.damage}', hitColor),
      ('Block ${out.block}', blockColor),
      if (out.heal > 0) ('Heal ${out.heal}', healColor),
    ];
    var x = rect.right - 12;
    for (final (label, color) in parts.reversed) {
      final t = _text(label, 13, color);
      x -= t.width;
      t.paint(canvas, Offset(x, rect.center.dy - t.height / 2));
      x -= 10;
    }
  }

  void _tray(Canvas canvas, DiceForgeGame game) {
    final battle = game.battle;
    _fill.color = AppColors.well;
    canvas.drawRRect(
      RRect.fromRectAndRadius(game.trayRect, const Radius.circular(18)),
      _fill,
    );
    if (battle.phase != ForgePhase.placing) return;
    for (var d = 0; d < battle.dice.length; d++) {
      if (!battle.inTray(d) || d == game.dragDie) continue;
      var rect = game.trayDieRect(d);
      final picked = game.selected == d;
      if (picked) rect = rect.shift(const Offset(0, -6));
      _die(canvas, game, rect, battle.dice[d], picked: picked);
    }
    final drag = game.dragDie;
    if (drag != null) {
      final s = game.dieSize;
      _die(
        canvas,
        game,
        Rect.fromCenter(center: game.dragAt, width: s, height: s),
        battle.dice[drag],
        picked: true,
      );
    }
  }

  /// Draws a die showing [value] in [rect], colored by its value so
  /// pairs stand out.
  void _die(
    Canvas canvas,
    DiceForgeGame game,
    Rect rect,
    int value, {
    bool picked = false,
  }) {
    final palette = game.setup.style.palette;
    final r = RRect.fromRectAndRadius(rect, Radius.circular(rect.width * 0.2));
    _fill.color = palette[(value - 1) % palette.length];
    canvas.drawRRect(r, _fill);
    if (picked) {
      _stroke
        ..color = AppColors.text
        ..strokeWidth = 3;
      canvas.drawRRect(r.inflate(2), _stroke);
    }
    _fill.color = AppColors.textOnAccent;
    final pip = rect.width * 0.09;
    for (final (px, py) in _pips[value - 1]) {
      canvas.drawCircle(
        Offset(
          rect.left + rect.width * (0.5 + px * 0.27),
          rect.top + rect.height * (0.5 + py * 0.27),
        ),
        pip,
        _fill,
      );
    }
  }

  static const List<List<(int, int)>> _pips = [
    [(0, 0)],
    [(-1, -1), (1, 1)],
    [(-1, -1), (0, 0), (1, 1)],
    [(-1, -1), (1, -1), (-1, 1), (1, 1)],
    [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)],
    [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)],
  ];

  void _buttons(Canvas canvas, DiceForgeGame game) {
    final battle = game.battle;
    final placing = battle.phase == ForgePhase.placing;
    final sel = game.selected;
    final canReroll =
        placing && battle.rerollsLeft > 0 && sel != null && battle.inTray(sel);
    _panel(canvas, game.rerollRect, 20);
    final rerollLabel = battle.level.rerolls == 0 && battle.rerollsLeft == 0
        ? 'No rerolls'
        : 'Reroll ×${battle.rerollsLeft}';
    _centerText(
      canvas,
      _text(rerollLabel, 16, canReroll ? AppColors.text : AppColors.textMuted),
      game.rerollRect.center,
    );
    final fire = RRect.fromRectAndRadius(
      game.fireRect,
      const Radius.circular(20),
    );
    _fill.color = placing
        ? AppColors.accentMint
        : AppColors.accentMint.withValues(alpha: 0.3);
    canvas.drawRRect(fire, _fill);
    _centerText(
      canvas,
      _text('Fire the forge', 17, AppColors.textOnAccent),
      game.fireRect.center,
    );
  }

  void _pops(Canvas canvas, DiceForgeGame game) {
    for (final pop in game.pops) {
      final t = pop.age / DiceForgeGame.popLife;
      final anchor = pop.onFoe
          ? game.foeRect.center + Offset(game.foeRect.width * 0.3, 0)
          : game.playerRect.center;
      final alpha = (1 - t).clamp(0.0, 1.0);
      _centerText(
        canvas,
        _text(pop.text, 26, pop.color.withValues(alpha: alpha)),
        anchor - Offset(0, 30 * t),
      );
    }
  }
}
