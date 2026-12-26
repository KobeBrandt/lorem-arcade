import '../l10n/l10n.dart';
import '../mastery.dart';
import '../progress.dart';
import 'achievement_book.dart';

/// Tells what a win or a run unlocked: make one before the result is
/// saved and ask for [lines] after it.
class UnlockWatch {
  UnlockWatch(this.progress, this.gameId)
    : _tier = progress.mastery(gameId),
      _unlocked = AchievementBook(progress).unlockedIds;

  final Progress progress;
  final String gameId;
  final MasteryTier _tier;
  final Set<String> _unlocked;

  /// 'Silver mastery!' and 'Achievement unlocked: ...', each on a line of
  /// its own after a line break; empty when nothing is new.
  String linesIn(AppLocalizations l10n) {
    final tier = progress.mastery(gameId);
    final gained = AchievementBook.gained(
      _unlocked,
      AchievementBook(progress).unlockedIds,
    );
    return [
      if (tier.index > _tier.index)
        '\n${l10n.tierReached(l10n.tierTitle(tier))}',
      if (gained.isNotEmpty)
        '\n${l10n.achievementUnlocked(gained.map((a) => a.name).join(', '))}',
    ].join();
  }
}
