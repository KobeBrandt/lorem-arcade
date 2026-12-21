part of 'cog_clash_game.dart';

/// Drawing of the header, the gear board, the shop and rejected taps.
extension _CogClashRenderBoard on CogClashGame {
  void _glassPanel(Canvas canvas, RRect r) {
    canvas.drawRRect(
      r,
      _shaded(
        ui.Gradient.linear(r.outerRect.topCenter, r.outerRect.bottomCenter, [
          AppColors.glassFill,
          AppColors.glassFillLow,
        ]),
      ),
    );
    canvas.drawRRect(r, _stroke(AppColors.glassBorder));
  }

  void _renderHeader(Canvas canvas) {
    for (var i = 0; i < board.weapons.length; i++) {
      final w = board.weapons[i];
      final label = board.isJammed(w)
          ? 'Jammed'
          : '${_roleOf(i)} ${board.powerOf(w)}';
      final p = _text.get(label, size: 14, color: AppColors.text);
      final onLeft = board.colOf(w) < board.cols / 2;
      final pill = Rect.fromLTWH(
        onLeft ? _header.left : _header.right - p.width - 24,
        _header.top + 2,
        p.width + 24,
        _headerHeight - 6,
      );
      final r = RRect.fromRectAndRadius(pill, const Radius.circular(999));
      canvas.drawRRect(r, _fill(AppColors.glassStrong));
      canvas.drawRRect(r, _stroke(_weaponColor(i).withValues(alpha: 0.6)));
      p.paint(canvas, pill.center - Offset(p.width / 2, p.height / 2));
    }
  }

  /// Header name of weapon [weapon]: its job when there are two.
  String _roleOf(int weapon) {
    if (board.weapons.length < 2) return 'Power';
    return CogBattle.isBurst(weapon) ? 'Burst' : 'Front';
  }

  Color _weaponColor(int weapon) =>
      weapon == 0 ? AppColors.accentMint : AppColors.accentLavender;

  Color _gearColor(Gear gear) {
    if (!gear.isNumber) {
      return _palette[(gear.value == 2 ? 5 : 1) % _palette.length];
    }
    return _palette[(min(gear.value, 8) - 1) % 5];
  }

  void _renderBoard(Canvas canvas) {
    final panel = RRect.fromRectAndRadius(
      _boardPanel,
      const Radius.circular(AppRadii.card),
    );
    _glassPanel(canvas, panel);
    final powered = board.turning;
    final glowing = <int>{
      if (selectedOffer != null) ...board.linkedEmptySockets,
      if (!_placed && config.hintSocket != null) config.hintSocket!,
    };
    final pulse = 0.5 + 0.5 * sin(_time * 4);
    for (var s = 0; s < board.socketCount; s++) {
      final rect = socketRect(s);
      final c = rect.center;
      // Socket well.
      canvas.drawCircle(c, _cell * 0.34, _fill(AppColors.well));
      final glow = glowing.contains(s);
      canvas.drawCircle(
        c,
        _cell * 0.34,
        glow
            ? _stroke(
                AppColors.accentMint.withValues(alpha: 0.45 + 0.55 * pulse),
                2.5,
              )
            : _stroke(AppColors.glassBorder),
      );
      final spin =
          ((board.colOf(s) + board.rowOf(s)).isEven ? 1 : -1) * _time * 1.4;
      final weaponIndex = board.weapons.indexOf(s);
      if (weaponIndex >= 0) {
        _drawWeapon(canvas, c, weaponIndex, spin);
        continue;
      }
      final gear = board.gearAt(s);
      if (gear == null) {
        _drawPreview(canvas, s, c, pulse);
        continue;
      }
      final on = powered.contains(s);
      _drawGear(
        canvas,
        c,
        gear,
        _gearSmall,
        on ? spin : 0.0,
        on ? 1.0 : 0.35,
        _cell * 0.26,
      );
    }
  }

  /// What the picked offer would do in empty [socket]: the exact change
  /// in early levels, later only a red warning on a jam.
  void _drawPreview(Canvas canvas, int socket, Offset c, double pulse) {
    final label = previewLabel(socket);
    if (label == null) return;
    final jam = previewGain(socket) < 0;
    final color = jam ? AppColors.danger : AppColors.accentMint;
    if (jam) {
      canvas.drawCircle(c, _cell * 0.34, _stroke(AppColors.danger, 2.5));
    }
    _text.paintCentered(
      canvas,
      label,
      c,
      size: _cell * 0.2,
      color: color.withValues(alpha: 0.6 + 0.4 * pulse),
    );
  }

  void _drawWeapon(Canvas canvas, Offset c, int weapon, double angle) {
    final power = board.powerOf(board.weapons[weapon]);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.save();
    canvas.rotate(power > 0 ? angle : 0);
    final r = _cell * 0.47;
    canvas.drawPath(
      _gearWeapon,
      _shaded(
        ui.Gradient.linear(Offset(-r, -r), Offset(r, r), [
          AppColors.accentMint,
          AppColors.accentLavender,
        ]),
      ),
    );
    canvas.restore();
    canvas.drawCircle(Offset.zero, r * 0.5, _fill(AppColors.well));
    _text.paintCentered(
      canvas,
      '$power',
      Offset.zero,
      size: _cell * 0.24,
      color: _weaponColor(weapon),
    );
    canvas.restore();
  }

  void _drawGear(
    Canvas canvas,
    Offset c,
    Gear gear,
    Path path,
    double angle,
    double alpha,
    double fontSize,
  ) {
    final color = _gearColor(gear).withValues(alpha: alpha);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.save();
    canvas.rotate(angle);
    canvas.drawPath(path, _fill(color));
    if (!gear.isNumber) {
      // Multipliers get a dark ring so they read apart from numbers.
      canvas.drawPath(
        path,
        _stroke(AppColors.well.withValues(alpha: 0.6 * alpha), 2),
      );
    }
    canvas.restore();
    _text.paintCentered(
      canvas,
      gear.label,
      Offset.zero,
      size: fontSize,
      color: AppColors.textOnAccent.withValues(alpha: alpha),
      weight: FontWeight.w800,
    );
    canvas.restore();
  }

  String get _captionText {
    if (selectedOffer != null) return 'Tap a glowing socket to place it';
    if (config.hintSocket != null && !_placed) {
      return 'Tap a gear below, then the glowing socket';
    }
    if (board.hasGears) return 'Buy a gear, or tap a placed gear to sell it';
    return 'Tap a gear to buy it · Coins ${shop.coins}';
  }

  void _renderShop(Canvas canvas) {
    _text.paintCentered(
      canvas,
      _captionText,
      _caption.center,
      size: 13,
      color: AppColors.textMuted,
      weight: FontWeight.w600,
      maxWidth: _caption.width,
    );
    for (var i = 0; i < _offerRects.length; i++) {
      final rect = _offerRects[i];
      final gear = shop.offers[i];
      final afford = shop.canAfford(i);
      final r = RRect.fromRectAndRadius(rect, const Radius.circular(20));
      _glassPanel(canvas, r);
      if (selectedOffer == i) {
        canvas.drawRRect(r, _stroke(AppColors.accentMint, 2.5));
      }
      final spin = selectedOffer == i ? _time * 2 : 0.0;
      _drawGear(
        canvas,
        Offset(rect.center.dx, rect.top + _offerGearRadius + 4),
        gear,
        _gearOffer,
        spin,
        afford ? 1 : 0.35,
        14,
      );
      final lock = _lockRects[i];
      _text.paintCentered(
        canvas,
        gear.price == 1 ? '1 coin' : '${gear.price} coins',
        Offset((rect.left + lock.left) / 2 + 4, lock.center.dy),
        size: 13,
        color: afford ? AppColors.text : AppColors.textMuted,
        weight: FontWeight.w600,
      );
      _drawLock(canvas, lock.center, shop.lockedOffer == i);
    }
    // Reroll: glass pill.
    final reroll = RRect.fromRectAndRadius(
      _rerollRect,
      const Radius.circular(999),
    );
    canvas.drawRRect(reroll, _fill(AppColors.glassStrong));
    canvas.drawRRect(reroll, _stroke(AppColors.glassBorder));
    _text.paintCentered(
      canvas,
      'Reroll · ${shop.rerollPrice}',
      _rerollRect.center,
      size: 16,
      color: shop.canReroll ? AppColors.text : AppColors.textMuted,
    );
    // Coins and the wave state.
    final pill = RRect.fromRectAndRadius(_wavePill, const Radius.circular(999));
    canvas.drawRRect(pill, _fill(AppColors.glassStrong));
    canvas.drawRRect(pill, _stroke(AppColors.glassBorder));
    final hint = _interestHint;
    final lift = hint == null ? 0.0 : 8.0;
    _text.paintCentered(
      canvas,
      'Coins ${shop.coins} · $_waveLabel',
      _wavePill.center - Offset(0, lift),
      size: 15,
      color: AppColors.text,
    );
    if (hint != null) {
      _text.paintCentered(
        canvas,
        hint,
        _wavePill.center + const Offset(0, 11),
        size: 11,
        color: shop.interest > 0 ? AppColors.accentMint : AppColors.textMuted,
        weight: FontWeight.w600,
      );
    }
  }

  /// What the coins kept now would earn when the wave falls, or null on
  /// the last wave of a level (no wave end to pay at).
  String? get _interestHint {
    final last = config.waveCount;
    if (last != null && battle.waveIndex >= last - 1) return null;
    final paid = shop.interest;
    if (paid == 0) {
      return 'Keep ${CogShop.coinsPerInterest} coins: +1 at wave end';
    }
    final cap = paid >= CogShop.maxInterest ? ' (max)' : '';
    return '+$paid at wave end$cap';
  }

  /// Padlock: closed and bright when the offer is locked.
  void _drawLock(Canvas canvas, Offset c, bool locked) {
    final color = locked ? AppColors.accentMint : AppColors.textMuted;
    final body = Rect.fromCenter(
      center: c + const Offset(0, 3),
      width: 14,
      height: 11,
    );
    if (locked) {
      canvas.drawCircle(c, 15, _fill(AppColors.glassStrong));
      canvas.drawCircle(c, 15, _stroke(AppColors.accentMint, 1.5));
    }
    // Shackle: closed over the body, or lifted open.
    final shackle = Rect.fromLTWH(
      body.left + 3,
      body.top - 7,
      body.width - 6,
      12,
    ).shift(locked ? Offset.zero : const Offset(0, -3));
    canvas.drawArc(shackle, pi, pi, false, _stroke(color, 2));
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(2)),
      _fill(color),
    );
  }

  String get _waveLabel {
    final b = battle;
    final n = b.waveIndex + 1;
    final name = isEndless ? 'Wave $n' : 'Wave $n/${config.waveCount}';
    if (b.isWaiting) return '$name in ${b.waitLeft.ceil()}';
    return name;
  }

  /// Red outline that jiggles on the target of a rejected tap.
  void _renderReject(Canvas canvas) {
    final rect = _rejectRect;
    if (rect == null || _rejectAge >= _rejectLife) return;
    final k = _rejectAge / _rejectLife;
    final dx = sin(_rejectAge * 60) * 4 * (1 - k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(Offset(dx, 0)).inflate(2),
        const Radius.circular(20),
      ),
      _stroke(AppColors.danger.withValues(alpha: 1 - k), 2.5),
    );
  }
}
