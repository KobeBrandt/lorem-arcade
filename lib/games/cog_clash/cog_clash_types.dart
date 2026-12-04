part of 'cog_clash_game.dart';

const double _rejectLife = 0.35;
const double _shakeLife = 0.25;
const int _maxPopups = 12;

const double _top = 8;
const double _pad = 10;
const double _headerHeight = 28;
const double _captionHeight = 26;
const double _offerHeight = 100;

/// Side of the lock button in the bottom right of an offer card.
const double _lockSize = 48;
const double _buttonHeight = 52;
const double _gap = 10;
const double _offerGearRadius = 24;

Color _alpha(double a) => Color.fromRGBO(0, 0, 0, a.clamp(0.0, 1.0));

/// Color of the enemies and labels of [trait]; null for plain waves.
Color? _traitColor(CogTrait trait) => switch (trait) {
  CogTrait.plain => null,
  CogTrait.armored => const Color(0xFFA9B8CC),
  CogTrait.swarm => const Color(0xFFFFC870),
  CogTrait.runners => const Color(0xFFFF9478),
};

/// Short name of [wave] for labels, with the armor of an armored wave.
String _traitText(CogWave wave) => wave.trait == CogTrait.armored
    ? '${wave.trait.label} · armor ${wave.armor}'
    : wave.trait.label;

/// Short ring shown on a merge or a defeated enemy.
class _Burst {
  _Burst(this.center);

  static const double life = 0.4;

  final Offset center;
  double age = 0;
}

/// Floating text: damage on a hit, coins from a kill or a sale.
class _Popup {
  _Popup(this.text, this.at, this.color);

  static const double life = 0.7;

  final String text;
  final Offset at;
  final Color color;
  double age = 0;
}
