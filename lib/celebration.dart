/// Effects played around the win card, unlocked with stars.
enum Celebration {
  standard('Default', 0, 'Just the win card.'),
  confetti('Confetti', 40, 'Paper bits in block colors.'),
  fireworks('Fireworks', 120, 'Bursts all over the screen.'),
  starShower('Star shower', 250, 'Twinkling stars drift down.'),
  bubbles('Bubbles', 400, 'Bubbles float up and pop.'),
  goldenRain('Golden rain', 650, 'Streaks of gold and glitter.');

  const Celebration(this.title, this.cost, this.description);

  final String title;

  /// Total stars needed to unlock.
  final int cost;

  final String description;

  bool unlockedWith(int stars) => stars >= cost;
}
