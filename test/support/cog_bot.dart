import 'dart:math';

import 'package:lorem_arcade/games/cog_clash/cog_battle.dart';
import 'package:lorem_arcade/games/cog_clash/cog_model.dart';

/// Plays Cog Clash levels like a person who knows the multipliers: every
/// half second it buys the gear that adds the most damage per coin and
/// puts it where it helps most.
class CogBot {
  /// [seed] null plays plainly; another seed gives another taste, so many
  /// seeds search for a good line.
  CogBot(CogLevel level, {int? seed})
    : _board = level.newBoard(),
      _shop = CogShop(level),
      _random = seed == null ? null : Random(seed) {
    _battle = CogBattle(level, _board.powers)
      ..onKill = (_, coins) => _shop.coins += coins;
  }

  static const double _thinkTime = 0.5;
  static const double _longestFight = 400;
  static const int _rerollsPerWave = 3;

  final CogBoard _board;
  final CogShop _shop;
  final Random? _random;
  late final CogBattle _battle;
  int _rerolls = 0;

  /// Stars of the fight, 0 when it was lost.
  int play() {
    var waves = 0;
    while (!_battle.isOver && _battle.time < _longestFight) {
      if (_battle.wavesCleared > waves) {
        waves = _battle.wavesCleared;
        _shop.waveCleared();
        _rerolls = 0;
      }
      _buy();
      _battle
        ..setPowers(_board.powers)
        ..advance(_thinkTime);
    }
    return _battle.won ?? false ? _battle.stars : 0;
  }

  void _buy() {
    while (true) {
      final pick = _bestBuy();
      if (pick != null) {
        _board.place(pick.socket, _shop.buy(pick.offer)!);
      } else if (_rerolls < _rerollsPerWave && _shop.canReroll) {
        _shop.reroll();
        _rerolls++;
      } else {
        return;
      }
    }
  }

  ({int offer, int socket})? _bestBuy() {
    final now = _damage(_board);
    ({int offer, int socket})? best;
    var bestGain = 0.0;
    for (var offer = 0; offer < CogShop.offerCount; offer++) {
      if (!_shop.canAfford(offer)) continue;
      final gear = _shop.offers[offer];
      for (var socket = 0; socket < _board.socketCount; socket++) {
        if (!_board.isEmpty(socket)) continue;
        final after = _damage(_board.copy()..place(socket, gear));
        final gain = (after - now) / gear.price * _taste();
        if (gain <= bestGain) continue;
        bestGain = gain;
        best = (offer: offer, socket: socket);
      }
    }
    return best;
  }

  double _taste() => _random == null ? 1 : 0.4 + _random.nextDouble();

  /// Damage per second against the wave that walks, or comes next.
  double _damage(CogBoard board) {
    var sum = 0.0;
    final powers = board.powers;
    for (var w = 0; w < powers.length; w++) {
      if (powers[w] == 0) continue;
      final hit = _battle.damageOf(powers[w], burst: CogBattle.isBurst(w));
      // The bit of raw power keeps it building when one hit kills already.
      sum += (hit + powers[w] * 0.1) / CogBattle.intervalOf(w);
    }
    return sum;
  }
}
