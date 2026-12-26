/// Effects played around the win card, unlocked with stars.
enum Celebration {
  standard(0),
  confetti(40),
  fireworks(120),
  starShower(250),
  bubbles(400),
  goldenRain(650);

  const Celebration(this.cost);

  /// Total stars needed to unlock.
  final int cost;

  bool unlockedWith(int stars) => stars >= cost;
}
