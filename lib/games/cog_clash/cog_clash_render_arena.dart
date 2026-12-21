part of 'cog_clash_game.dart';

/// Drawing of the fight arena: fighter, enemies, countdown and effects.
extension _CogClashRenderArena on CogClashGame {
  // ----------------------------------------------------------------- arena

  double get _groundY => _arena.bottom - _arena.height * 0.18;

  Offset _arenaPoint(double x, double lift) {
    final a = _arena;
    return Offset(
      a.left + 16 + (x / CogBattle.arenaLength) * (a.width - 32),
      _groundY - lift,
    );
  }

  void _renderArena(Canvas canvas) {
    final b = battle;
    final a = _arena;
    final panel = RRect.fromRectAndRadius(
      a,
      const Radius.circular(AppRadii.card),
    );
    _glassPanel(canvas, panel);
    canvas.save();
    canvas.clipRRect(panel);
    // A kill shakes the arena for a moment.
    if (_shake > 0 && !setup.reduceMotion) {
      final k = _shake / _shakeLife;
      canvas.translate(sin(_time * 70) * 3 * k, cos(_time * 55) * 2 * k);
    }
    // Ground.
    canvas.drawLine(
      Offset(a.left + 12, _groundY),
      Offset(a.right - 12, _groundY),
      _stroke(AppColors.glassBorder, 2),
    );
    final unit = _arenaUnit;
    _renderFighter(canvas, b, unit);
    if (b.isWaiting) {
      _renderCountdown(canvas, b);
    } else {
      _renderWave(canvas, b, unit);
      _renderNextNote(canvas, b);
    }
    canvas.restore();
  }

  /// Big "Wave 2 in 3" while the board is built between waves, with the
  /// kind of the coming wave and how to beat it.
  void _renderCountdown(Canvas canvas, CogBattle b) {
    final secs = b.waitLeft.ceil();
    final k = b.waitLeft - b.waitLeft.floor();
    final wave = b.wave;
    final named = _hasTraits;
    final center = Offset(
      _arena.center.dx + _arena.width * 0.12,
      _arena.center.dy - (named ? 14 : 8),
    );
    final title = _text.get(
      named
          ? 'Wave ${b.waveIndex + 1} · ${_traitText(wave)}'
          : 'Wave ${b.waveIndex + 1}',
      size: 15,
      color: _traitColor(wave.trait) ?? AppColors.textMuted,
      weight: FontWeight.w700,
    );
    title.paint(canvas, center - Offset(title.width / 2, title.height + 18));
    final number = _text.get(
      '$secs',
      size: 40,
      color: AppColors.text,
      weight: FontWeight.w800,
    );
    canvas.saveLayer(
      Rect.fromCenter(center: center, width: 120, height: 80),
      _layerPaint..color = _alpha(0.4 + 0.6 * k),
    );
    number.paint(canvas, center - Offset(number.width / 2, number.height / 2));
    canvas.restore();
    if (named && wave.trait.hint.isNotEmpty) {
      _text.paintCentered(
        canvas,
        wave.trait.hint,
        center + Offset(0, number.height / 2 + 10),
        size: 13,
        color: AppColors.text,
        weight: FontWeight.w600,
      );
    }
  }

  /// "Next: Swarm" in the top-left corner while a wave walks, so the
  /// player can start the rebuild early.
  void _renderNextNote(Canvas canvas, CogBattle b) {
    final next = b.nextWave;
    if (!_hasTraits || next == null) return;
    final label = _text.get(
      'Next: ${_traitText(next)}',
      size: 12,
      color: _traitColor(next.trait) ?? AppColors.textMuted,
      weight: FontWeight.w600,
    );
    label.paint(canvas, Offset(_arena.left + 22, _arena.top + 10));
  }

  void _renderWave(Canvas canvas, CogBattle b, double unit) {
    final a = _arena;
    // Enemies, front first.
    for (var i = b.front; i < b.enemyX.length; i++) {
      final x = b.enemyX[i];
      if (x > CogBattle.arenaLength + 6) continue;
      final bob = (sin(_time * 9 + i) * 0.5 + 0.5) * unit * 0.15;
      // The front enemy flashes white when a shot lands.
      _drawEnemy(
        canvas,
        _arenaPoint(x, bob),
        unit,
        i,
        b.wave.trait,
        hit: i == b.front && _hitFlash > 0,
      );
    }
    // Shots.
    for (final shot in b.shots) {
      final p = _arenaPoint(shot.x, unit * 1.0);
      final color = _weaponColor(shot.weapon);
      canvas.drawCircle(p, unit * 0.32, _fill(color.withValues(alpha: 0.25)));
      canvas.drawCircle(p, unit * 0.16, _fill(color));
    }
    // Shared wave HP above the wave.
    if (b.aliveCount > 0) {
      final frontX = b.enemyX[b.front];
      final backX = min(b.enemyX.last, CogBattle.arenaLength);
      final mid = _arenaPoint((frontX + max(frontX, backX)) / 2, unit * 2.3);
      final label = _text.get(
        'Wave HP ${b.waveHp}',
        size: 14,
        color: AppColors.text,
      );
      final x = mid.dx.clamp(
        a.left + 12 + label.width / 2,
        a.right - 12 - label.width / 2,
      );
      final y = max(a.top + 6 + label.height, mid.dy);
      label.paint(canvas, Offset(x - label.width / 2, y - label.height));
      _traitPill(canvas, b.wave, x, y - label.height - 4);
      _bar(
        canvas,
        Rect.fromCenter(center: Offset(x, y + 6), width: 90, height: 6),
        b.waveHp / b.wave.hp,
        _palette[0],
      );
    }
  }

  /// Pill with the kind of [wave], centered on [x] with its bottom at
  /// [bottom] (kept inside the arena). Nothing for plain waves.
  void _traitPill(Canvas canvas, CogWave wave, double x, double bottom) {
    final color = _traitColor(wave.trait);
    if (color == null) return;
    final p = _text.get(
      _traitText(wave),
      size: 12,
      color: color,
      weight: FontWeight.w700,
    );
    final a = _arena;
    final w = p.width + 18;
    final h = p.height + 4;
    final left = (x - w / 2).clamp(a.left + 12, a.right - 12 - w);
    final top = max(a.top + 4, bottom - h);
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, h),
      const Radius.circular(999),
    );
    canvas.drawRRect(r, _fill(AppColors.well.withValues(alpha: 0.7)));
    canvas.drawRRect(r, _stroke(color.withValues(alpha: 0.7), 1.5));
    p.paint(canvas, Offset(left + 9, top + 2));
  }

  /// One enemy standing on [base]. Its look tells the kind of wave:
  /// armored ones are wide and steel gray with a visor, a swarm is small
  /// and amber, runners are slim, lean forward and leave speed lines.
  void _drawEnemy(
    Canvas canvas,
    Offset base,
    double unit,
    int index,
    CogTrait trait, {
    required bool hit,
  }) {
    final tint =
        _traitColor(trait) ??
        _palette[(index.isEven ? 0 : 4) % _palette.length];
    final shade = index.isEven ? tint : Color.lerp(tint, AppColors.well, 0.2)!;
    final color = hit
        ? Color.lerp(shade, const Color(0xFFFFFFFF), 0.6)!
        : shade;
    final (wide, tall) = switch (trait) {
      CogTrait.plain => (1.3, 1.5),
      CogTrait.armored => (1.5, 1.6),
      CogTrait.swarm => (0.9, 1.0),
      CogTrait.runners => (1.0, 1.5),
    };
    canvas.save();
    canvas.translate(base.dx, base.dy);
    if (trait == CogTrait.runners) {
      // Speed lines behind, then lean into the walk (to the left).
      for (var k = 0; k < 2; k++) {
        final y = -unit * (0.5 + 0.45 * k);
        canvas.drawLine(
          Offset(unit * 0.7, y),
          Offset(unit * (1.2 + 0.25 * k), y),
          _stroke(tint.withValues(alpha: 0.5), 2),
        );
      }
      canvas.rotate(-0.18);
    }
    final body = Rect.fromCenter(
      center: Offset(0, -unit * tall / 2),
      width: unit * wide,
      height: unit * tall,
    );
    final round = Radius.circular(unit * wide / 2);
    final rbody = RRect.fromRectAndCorners(
      body,
      topLeft: round,
      topRight: round,
      bottomLeft: Radius.circular(unit * 0.2),
      bottomRight: Radius.circular(unit * 0.2),
    );
    canvas.drawRRect(rbody, _fill(color));
    final eyeY = body.center.dy - unit * 0.2 * tall / 1.5;
    final eyeR = unit * 0.1 * (trait == CogTrait.swarm ? 0.8 : 1);
    if (trait == CogTrait.armored) {
      // Plate rim and a dark visor with light eyes.
      canvas.drawRRect(
        rbody,
        _stroke(AppColors.well.withValues(alpha: 0.5), 2),
      );
      final visor = Rect.fromCenter(
        center: Offset(-unit * 0.1, eyeY),
        width: unit * 1.0,
        height: unit * 0.3,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(visor, Radius.circular(unit * 0.15)),
        _fill(AppColors.well),
      );
      for (final dx in [-0.3, 0.05]) {
        canvas.drawCircle(
          Offset(unit * dx, eyeY),
          eyeR * 0.8,
          _fill(AppColors.danger),
        );
      }
    } else {
      final eye = _fill(AppColors.well);
      final spread = unit * wide / 1.3;
      canvas.drawCircle(Offset(-spread * 0.28, eyeY), eyeR, eye);
      canvas.drawCircle(Offset(spread * 0.05, eyeY), eyeR, eye);
    }
    canvas.restore();
  }

  void _renderFighter(Canvas canvas, CogBattle b, double unit) {
    final base = _arenaPoint(CogBattle.fighterX, 0);
    final shake = b.inContact && !setup.reduceMotion
        ? sin(_time * 40) * 1.5
        : 0.0;
    final body = Rect.fromCenter(
      center: base - Offset(-shake, unit * 0.85),
      width: unit * 1.1,
      height: unit * 1.7,
    );
    final rbody = RRect.fromRectAndRadius(body, Radius.circular(unit * 0.55));
    canvas.drawRRect(
      rbody,
      _shaded(
        ui.Gradient.linear(body.topCenter, body.bottomCenter, [
          AppColors.accentMint,
          AppColors.accentLavender,
        ]),
      ),
    );
    // Red pulse while the front enemy hurts the fighter.
    if (b.inContact) {
      final pulse = 0.5 + 0.5 * sin(_time * 18);
      canvas.drawRRect(
        rbody,
        _fill(AppColors.danger.withValues(alpha: 0.25 + 0.25 * pulse)),
      );
    }
    canvas.drawCircle(
      body.center + Offset(unit * 0.2, -unit * 0.35),
      unit * 0.1,
      _fill(AppColors.well),
    );
    // Small gear cannon on the fighter's side.
    canvas.save();
    canvas.translate(body.right, body.center.dy + unit * 0.15);
    canvas.rotate(_time * 3);
    canvas.scale(unit * 0.32 / (_cell * 0.42));
    canvas.drawPath(_gearSmall, _fill(AppColors.well));
    canvas.restore();
    // Fighter HP.
    final hp = b.fighterHp / CogBattle.fighterMaxHp;
    _text.paintCentered(
      canvas,
      '${b.fighterHp.ceil()}',
      Offset(body.center.dx, body.top - 18),
      size: 13,
      color: AppColors.text,
    );
    _bar(
      canvas,
      Rect.fromCenter(
        center: Offset(body.center.dx, body.top - 7),
        width: unit * 1.6,
        height: 5,
      ),
      hp,
      hp > 1 / 3 ? AppColors.accentMint : AppColors.danger,
    );
  }

  void _bar(Canvas canvas, Rect rect, double fraction, Color color) {
    final r = Radius.circular(rect.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, r), _fill(AppColors.well));
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, rect.top, rect.width * f, rect.height),
        r,
      ),
      _fill(color),
    );
  }

  void _renderBursts(Canvas canvas) {
    for (final burst in _bursts) {
      final k = burst.age / _Burst.life;
      canvas.drawCircle(
        burst.center,
        12 + 26 * k,
        _stroke(AppColors.accentMint.withValues(alpha: 1 - k), 3 * (1 - k)),
      );
    }
  }

  /// Damage numbers, coins from kills and sales that float up and fade.
  void _renderPopups(Canvas canvas) {
    for (final popup in _popups) {
      final k = popup.age / _Popup.life;
      final p = _text.get(
        popup.text,
        size: 15,
        color: popup.color,
        weight: FontWeight.w800,
      );
      canvas.saveLayer(
        Rect.fromCenter(
          center: popup.at,
          width: p.width + 8,
          height: p.height + 40,
        ).shift(Offset(0, -14 * k)),
        _layerPaint..color = _alpha(1 - k * k),
      );
      p.paint(canvas, popup.at - Offset(p.width / 2, p.height / 2 + 28 * k));
      canvas.restore();
    }
  }
}
