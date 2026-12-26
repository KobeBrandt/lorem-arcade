import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../achievements/achievement.dart';
import '../achievements/achievement_book.dart';
import '../achievements/achievement_catalog.dart';
import '../mastery.dart';
import '../progress.dart';
import 'app_theme.dart';
import 'glass_page.dart';
import 'mastery_badge.dart';

/// Hub header button that opens the achievements. A dot shows while
/// there are unlocked achievements the player has not seen yet.
class AchievementsButton extends StatelessWidget {
  const AchievementsButton({
    super.key,
    required this.progress,
    required this.onPressed,
  });

  final Progress progress;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final hasNew = AchievementBook(progress).hasNew;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        RoundIconButton(
          icon: Icons.emoji_events_outlined,
          tooltip: hasNew
              ? context.l10n.achievementsNew
              : context.l10n.achievements,
          onPressed: onPressed,
        ),
        if (hasNew)
          Positioned(
            top: 2,
            right: 2,
            child: IgnorePointer(
              child: Container(
                key: const Key('achievements_new_dot'),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.accentMint,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.bgDeep, width: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Every achievement: the overall count, earned titles, then one section
/// per set that opens to its achievements. Sets with new unlocks open by
/// themselves; opening a set marks its unlocks as seen. New ones stay
/// highlighted until the screen is closed.
class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key, required this.progress});

  final Progress progress;

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  late final AchievementBook _book = AchievementBook(widget.progress);

  /// Achievements that were new when the screen opened.
  late final Set<String> _fresh;

  /// Ids of the open sets.
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _fresh = {
      for (final a in allAchievements)
        if (_book.isNew(a)) a.id,
    };
    for (final set in achievementSets) {
      if (set.achievements.any((a) => _fresh.contains(a.id))) {
        _open.add(set.id);
        unawaited(_book.markSeen(set.achievements));
      }
    }
  }

  void _toggle(AchievementSet set) {
    setState(() {
      if (!_open.remove(set.id)) {
        _open.add(set.id);
        unawaited(_book.markSeen(set.achievements));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final titles = _book.titles;
    return GlassPage(
      title: context.l10n.achievements,
      children: [
        _Header(unlocked: _book.unlockedCount, total: allAchievements.length),
        if (titles.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(
            label: context.l10n.titlesList(titles.join(', ')),
            child: ExcludeSemantics(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final title in titles) GlassPill(text: title)],
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        for (final set in achievementSets) ...[
          _SetSection(
            book: _book,
            set: set,
            open: _open.contains(set.id),
            fresh: _fresh,
            onToggle: () => _toggle(set),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Bar of [value] out of [target].
class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.target, this.height = 8});

  final int value;
  final int target;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.pill),
    child: LinearProgressIndicator(
      value: target == 0 ? 1 : value / target,
      minHeight: height,
      backgroundColor: AppColors.glassStrong,
      valueColor: const AlwaysStoppedAnimation(starColor),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.unlocked, required this.total});

  final int unlocked;
  final int total;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.l10n.achievementsUnlockedOf(unlocked, total),
    child: ExcludeSemantics(
      child: GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  color: starColor,
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('$unlocked / $total', style: AppText.display),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(context.l10n.achievementsUnlocked, style: AppText.body),
            const SizedBox(height: 12),
            _Bar(value: unlocked, target: total, height: 10),
          ],
        ),
      ),
    ),
  );
}

class _NewPill extends StatelessWidget {
  const _NewPill();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.accentMint,
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    child: Text(
      context.l10n.newLabel,
      style: AppText.caption.copyWith(
        color: AppColors.textOnAccent,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );
}

/// One set: a header button with its count, and when [open] its reward
/// line and achievements.
class _SetSection extends StatelessWidget {
  const _SetSection({
    required this.book,
    required this.set,
    required this.open,
    required this.fresh,
    required this.onToggle,
  });

  final AchievementBook book;
  final AchievementSet set;
  final bool open;
  final Set<String> fresh;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final done = book.unlockedIn(set);
    final count = set.achievements.length;
    final complete = done == count;
    final freshCount = set.achievements
        .where((a) => fresh.contains(a.id))
        .length;
    final game = set.game;
    final tier = game == null
        ? MasteryTier.none
        : book.progress.mastery(game.id);
    return Container(
      key: Key('section_${set.id}'),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: complete ? starColor : AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: [
              context.l10n.setSaid(set.title, done, count),
              if (complete) context.l10n.setCompleteSaid(set.masterTitle),
              if (freshCount > 0) context.l10n.freshCount(freshCount),
            ].join(', '),
            onTap: onToggle,
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.card),
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      MasteryBadge(icon: set.icon, size: 44, tier: tier),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              set.title,
                              style: AppText.body.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              complete
                                  ? '$done / $count · ${set.masterTitle}'
                                  : '$done / $count',
                              style: AppText.caption,
                            ),
                          ],
                        ),
                      ),
                      if (freshCount > 0) ...[
                        const SizedBox(width: 8),
                        const _NewPill(),
                      ],
                      Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Icon(
                    complete
                        ? Icons.workspace_premium_rounded
                        : Icons.lock_outline_rounded,
                    color: complete ? starColor : AppColors.textMuted,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      complete
                          ? context.l10n.setDone(set.masterTitle)
                          : context.l10n.setGoal(count, set.masterTitle),
                      style: AppText.caption,
                    ),
                  ),
                ],
              ),
            ),
            for (final achievement in set.achievements)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: _AchievementTile(
                  book: book,
                  achievement: achievement,
                  fresh: fresh.contains(achievement.id),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({
    required this.book,
    required this.achievement,
    required this.fresh,
  });

  final AchievementBook book;
  final Achievement achievement;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final unlocked = book.isUnlocked(achievement);
    final value = book.value(achievement);
    final target = achievement.target;
    return Semantics(
      container: true,
      label: [
        context.l10n.achievementSaid(
          achievement.name,
          achievement.description,
          value,
          target,
        ),
        if (unlocked) context.l10n.unlockedWord,
        if (fresh) context.l10n.newWord,
      ].join(', '),
      child: ExcludeSemantics(
        child: Container(
          key: Key('achievement_${achievement.id}'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: fresh ? AppColors.glassStrong : AppColors.glassFillLow,
            borderRadius: BorderRadius.circular(AppRadii.card - 10),
            border: Border.all(
              color: fresh ? AppColors.accentMint : AppColors.glassBorder,
              width: fresh ? 2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unlocked
                      ? starColor.withValues(alpha: 0.18)
                      : AppColors.glassStrong,
                ),
                child: Icon(
                  achievement.icon,
                  color: unlocked ? starColor : AppColors.textMuted,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          achievement.name,
                          style: AppText.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: unlocked
                                ? AppColors.text
                                : AppColors.textMuted,
                          ),
                        ),
                        if (fresh) const _NewPill(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(achievement.description, style: AppText.caption),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _Bar(value: value, target: target),
                        ),
                        const SizedBox(width: 10),
                        if (unlocked)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.accentMint,
                            size: 18,
                          )
                        else
                          // Shares the row with the bar and wraps with
                          // large text.
                          Flexible(
                            child: Text(
                              '$value / $target',
                              style: AppText.caption,
                              textAlign: TextAlign.end,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
