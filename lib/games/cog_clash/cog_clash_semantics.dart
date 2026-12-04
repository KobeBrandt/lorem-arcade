part of 'cog_clash_game.dart';

/// What a screen reader says and taps: the arena, the sockets, the shop.
/// Placing works by tap: pick an offer, then tap an empty socket.
extension _CogClashSemantics on CogClashGame {
  String _semanticsSummaryText() {
    final b = battle;
    final n = b.waveIndex + 1;
    final kind = b.wave.trait == CogTrait.plain
        ? ''
        : ', ${_spokenTrait(b.wave)}';
    final wave = isEndless
        ? 'Wave $n$kind'
        : 'Wave $n of ${config.waveCount}$kind';
    final next = b.nextWave;
    final interest = _interestHint;
    return [
      if (b.isWaiting) '$wave, starts in ${b.waitLeft.ceil()}' else wave,
      if (!b.isWaiting && b.aliveCount > 0)
        '${plural(b.aliveCount, 'enemy', 'enemies')} left, '
            'wave HP ${max(0, b.waveHp)} of ${b.wave.hp}',
      if (b.inContact) 'an enemy hits your fighter',
      'fighter HP ${b.fighterHp.ceil()} of ${CogBattle.fighterMaxHp.round()}',
      for (var i = 0; i < board.weapons.length; i++) _weaponText(i),
      'coins ${shop.coins}',
      if (interest != null) interest.replaceAll(':', ','),
      if (_hasTraits && next != null)
        'next wave ${_spokenTrait(next)}'
            '${next.trait.hint.isEmpty ? '' : ', ${next.trait.hint}'}',
      if (selectedOffer != null)
        '${_gearName(shop.offers[selectedOffer!])} picked, '
            'tap an empty socket to place it',
    ].join(', ');
  }

  String _spokenTrait(CogWave wave) => _traitText(wave).replaceAll(' · ', ', ');

  String _weaponText(int i) {
    final w = board.weapons[i];
    final role = _roleOf(i).toLowerCase();
    return board.isJammed(w)
        ? '$role weapon jammed'
        : '$role power ${board.powerOf(w)}';
  }

  /// 'plus 3 gear' or 'times 2 gear'.
  String _gearName(Gear gear) =>
      gear.isNumber ? 'plus ${gear.value} gear' : 'times ${gear.value} gear';

  List<ArcadeSemanticsNode> _semanticsNodeList() {
    if (!_layoutReady) return const [];
    return [
      ArcadeSemanticsNode(rect: _arena, label: _semanticsSummaryText()),
      for (var s = 0; s < board.socketCount; s++)
        ArcadeSemanticsNode(
          rect: socketRect(s),
          label: _socketLabel(s),
          onTap: board.isWeapon(s)
              ? null
              : () {
                  if (!tapSocket(s)) _shakeAt(socketRect(s));
                },
        ),
      for (var i = 0; i < _offerRects.length; i++) ...[
        ArcadeSemanticsNode(
          rect: Rect.fromLTRB(
            _offerRects[i].left,
            _offerRects[i].top,
            _offerRects[i].right,
            _lockRects[i].top,
          ),
          label: _offerLabel(i),
          onTap: () {
            if (!selectOffer(i)) _shakeAt(_offerRects[i]);
          },
        ),
        ArcadeSemanticsNode(
          rect: _lockRects[i],
          label: shop.lockedOffer == i
              ? 'Offer ${i + 1} locked, tap to unlock'
              : 'Lock offer ${i + 1} so a reroll keeps it',
          onTap: () => toggleLock(i),
        ),
      ],
      ArcadeSemanticsNode(
        rect: _rerollRect,
        label:
            'Reroll offers for ${plural(shop.rerollPrice, 'coin')}'
            '${shop.canReroll ? '' : ', not enough coins'}',
        onTap: () {
          if (!reroll()) _shakeAt(_rerollRect);
        },
      ),
      ArcadeSemanticsNode(
        rect: _wavePill,
        label: 'Coins ${shop.coins}, ${spokenStatus(_waveLabel)}',
      ),
    ];
  }

  String _offerLabel(int i) {
    final gear = shop.offers[i];
    return [
      'Offer ${i + 1}, ${_gearName(gear)}',
      plural(gear.price, 'coin'),
      if (shop.lockedOffer == i) 'locked',
      if (selectedOffer == i)
        'picked, tap again to drop'
      else if (!shop.canAfford(i))
        'not enough coins'
      else
        'tap to pick',
    ].join(', ');
  }

  /// Whether [socket] is part of the chain of weapon [i] (a gear) or
  /// would join it (empty).
  bool _linksTo(int socket, int i) {
    final w = board.weapons[i];
    final chain = board.chainOf(w);
    if (board.gearAt(socket) != null) return chain.contains(socket);
    return board.neighbors(socket).any((n) => n == w || chain.contains(n));
  }

  String _socketLabel(int s) {
    final name = cellName(board.rowOf(s), board.colOf(s));
    final weapon = board.weapons.indexOf(s);
    if (weapon >= 0) {
      return '$name, ${_roleOf(weapon).toLowerCase()} weapon, '
          '${_weaponText(weapon)}';
    }
    final links = [
      for (var i = 0; i < board.weapons.length; i++)
        if (_linksTo(s, i)) i,
    ];
    final linkText = links.isEmpty
        ? 'not linked'
        : 'links to ${links.map((i) => _roleOf(i).toLowerCase()).join(' and ')}';
    final gear = board.gearAt(s);
    if (gear != null) {
      final boost = board.boostAt(s);
      return [
        '$name, ${_gearName(gear)}',
        linkText,
        if (links.any((i) => board.isJammed(board.weapons[i]))) 'chain jammed',
        if (gear.isNumber && boost > 1) 'boosted times $boost',
        if (selectedOffer == null)
          'tap to sell for ${plural(gear.sellPrice, 'coin')}',
      ].join(', ');
    }
    final gain = _preview[s];
    return [
      '$name, empty',
      linkText,
      if (selectedOffer != null && gain != null)
        if (showsGains)
          gain > 0 ? 'adds $gain power' : 'jams a chain, $gain power'
        else if (gain < 0)
          'would jam a chain',
      if (config.hintSocket == s && !_placed) 'suggested',
      if (selectedOffer != null) 'tap to place',
    ].join(', ');
  }
}
