part of 'cog_clash_game.dart';

/// Shop and board helpers behind the taps, and battle callbacks.
extension _CogClashActions on CogClashGame {
  void _shakeAt(Rect rect) {
    _rejectRect = rect;
    _rejectAge = 0;
  }

  /// Picks [offer] (or none) and works out the power preview.
  void _select(int? offer) {
    selectedOffer = offer;
    _refreshPreview();
  }

  void _refreshPreview() {
    final offer = selectedOffer;
    if (offer == null) {
      _preview = const {};
      return;
    }
    final gear = shop.offers[offer];
    final before = board.totalPower;
    _preview = {
      for (var s = 0; s < board.socketCount; s++)
        if (board.isEmpty(s))
          s: (board.copy()..place(s, gear)).totalPower - before,
    }..removeWhere((_, gain) => gain == 0);
  }

  bool _sell(int socket) {
    final gear = board.remove(socket)!;
    shop.sell(gear);
    _placed = true;
    battle.setPowers(board.powers);
    setup.sounds.whoosh();
    _haptic();
    _addPopup('+${gear.sellPrice}', socketRect(socket).center, AppColors.text);
    _updateStatus();
    return true;
  }

  void _reject() {
    setup.sounds.blocked();
  }

  void _haptic() {
    if (setup.haptics) unawaited(HapticFeedback.lightImpact());
  }

  void _addPopup(String text, Offset at, Color color) {
    if (_popups.length >= _maxPopups) _popups.removeAt(0);
    _popups.add(_Popup(text, at, color));
  }

  void _onHit(int damage, int weapon) {
    _hitFlash = 0.12;
    if (!_layoutReady || battle.aliveCount == 0) return;
    final at = _arenaPoint(battle.enemyX[battle.front], _arenaUnit * 1.9);
    final jitter = Offset(((_popups.length * 37) % 21 - 10).toDouble(), 0);
    _addPopup('-$damage', at + jitter, _weaponColor(weapon));
  }

  void _onKill(double x, int coins) {
    _killBursts++;
    _shake = _shakeLife;
    if (!_layoutReady) return;
    final at = _arenaPoint(x, 0);
    _bursts.add(_Burst(at - Offset(0, _arenaUnit * 0.75)));
    _addPopup(
      '+$coins',
      at - Offset(0, _arenaUnit * 2.2),
      AppColors.accentMint,
    );
  }

  void _updateStatus() {
    final b = battle;
    final wave = isEndless
        ? 'Wave ${b.waveIndex + 1}'
        : 'Wave ${b.waveIndex + 1}/${config.waveCount}';
    final trait = b.wave.trait == CogTrait.plain
        ? ''
        : ' ${b.wave.trait.label}';
    status.value =
        'Coins ${shop.coins} · $wave$trait · Fighter ${b.fighterHp.ceil()}';
  }

  /// Zen: without power nothing falls and no coins come in, so a player
  /// who spent everything gets enough for the cheapest gear.
  void _helpWhenBroke() {
    if (battle.powers.any((power) => power > 0)) return;
    final cheapest = shop.offers.map((gear) => gear.price).reduce(min);
    if (shop.coins >= cheapest) return;
    shop.coins = cheapest;
    _refreshPreview();
  }

  /// A wave fell: interest on the coins kept (the last kills included)
  /// and the reroll price back to the start.
  void _payInterest() {
    final paid = shop.waveCleared();
    _interestPaid += paid;
    if (paid > 0 && _layoutReady) {
      _addPopup('+$paid interest', _arena.center, AppColors.accentMint);
    }
  }
}
