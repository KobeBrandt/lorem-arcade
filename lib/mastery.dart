import 'dart:ui';

/// Mastery of one game, from the stars earned in that game alone.
/// Bronze, Silver and Gold need a star count; Crown needs every level of
/// the first [crownLevels] won with 3 stars.
enum MasteryTier {
  none('No', 0, [Color(0x33FFFFFF), Color(0x33FFFFFF)]),
  bronze('Bronze', 15, [Color(0xFFE3A26F), Color(0xFF9C5B2E)]),
  silver('Silver', 40, [Color(0xFFF2F4F8), Color(0xFF9EA6B4)]),
  gold('Gold', 75, [Color(0xFFFFE58A), Color(0xFFE0A526)]),
  crown('Crown', crownLevels * 3, [
    Color(0xFFFFE58A),
    Color(0xFFFF8FC8),
    Color(0xFFB49BFF),
  ]);

  const MasteryTier(this.title, this.stars, this.colors);

  /// Levels 1 to [crownLevels] at 3 stars give the Crown.
  static const int crownLevels = 30;

  final String title;

  /// Stars in the game needed for this tier.
  final int stars;

  /// Ring gradient on the game's icon badge.
  final List<Color> colors;

  /// The tier for [stars] earned in one game. [perfect] means every level
  /// from 1 to [crownLevels] has 3 stars.
  static MasteryTier forStars(int stars, {bool perfect = false}) {
    if (perfect) return crown;
    if (stars >= gold.stars) return gold;
    if (stars >= silver.stars) return silver;
    if (stars >= bronze.stars) return bronze;
    return none;
  }

  /// The tier after this one, or null for the Crown.
  MasteryTier? get next => this == crown ? null : MasteryTier.values[index + 1];

  /// Short line for a tier reached, e.g. 'Silver mastery!'.
  String get reachedLabel => '$title mastery!';
}
