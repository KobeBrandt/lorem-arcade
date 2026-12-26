import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../audio/music_track.dart';
import '../audio/sound_pack.dart';
import '../celebration.dart';
import '../hub/hub_game.dart';
import '../hub/hub_secrets.dart';
import '../mastery.dart';
import '../progress.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'glass_page.dart';
import 'mastery_badge.dart';

/// One stop on the star road: something unlocked at [stars] total stars.
class StarMilestone {
  const StarMilestone(this.title, this.stars);

  final String title;
  final int stars;
}

/// Every unlock bought with total stars, cheapest first. Read from the
/// themes, backgrounds, celebrations, sound packs and music tracks, so a new one shows up here by
/// itself.
List<StarMilestone> starMilestones(AppLocalizations l10n) {
  final list = [
    for (final theme in BlockTheme.values)
      if (theme.cost > 0)
        StarMilestone(l10n.themeUnlock(l10n.themeTitle(theme)), theme.cost),
    for (final bg in BackgroundTheme.values)
      if (bg.cost > 0)
        StarMilestone(l10n.backgroundUnlock(l10n.backgroundTitle(bg)), bg.cost),
    for (final c in Celebration.values)
      if (c.cost > 0)
        StarMilestone(l10n.celebrationUnlock(l10n.celebrationTitle(c)), c.cost),
    for (final pack in SoundPack.values)
      if (pack.cost > 0)
        StarMilestone(l10n.packUnlock(l10n.packTitle(pack)), pack.cost),
    for (final track in MusicTrack.values)
      if (track.cost > 0)
        StarMilestone(l10n.trackMusic(l10n.trackTitle(track)), track.cost),
  ];
  list.sort((a, b) => a.stars.compareTo(b.stars));
  return list;
}

/// The first milestone not reached with [stars], or null when all are.
StarMilestone? nextMilestone(List<StarMilestone> milestones, int stars) {
  for (final m in milestones) {
    if (m.stars > stars) return m;
  }
  return null;
}

/// Star road: progress to the next unlock, every unlock on a vertical
/// path, and the mastery tier of each game.
class StarRoadScreen extends StatelessWidget {
  const StarRoadScreen({super.key, required this.progress});

  final Progress progress;

  List<HubGame> get _games => [
    for (final game in HubGame.values)
      if (hubGameUnlocked(game, progress)) game,
  ];

  @override
  Widget build(BuildContext context) {
    final stars = progress.totalStars;
    final milestones = starMilestones(context.l10n);
    return GlassPage(
      title: context.l10n.starRoad,
      children: [
        _NextCard(stars: stars, milestones: milestones),
        const SizedBox(height: 24),
        _Header(context.l10n.unlocks),
        const SizedBox(height: 8),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            children: [
              for (final (i, m) in milestones.indexed)
                _RoadStop(
                  milestone: m,
                  reached: stars >= m.stars,
                  first: i == 0,
                  last: i == milestones.length - 1,
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _Header(context.l10n.mastery),
        const SizedBox(height: 4),
        Text(
          context.l10n.masteryAbout(
            MasteryTier.bronze.stars,
            MasteryTier.silver.stars,
            MasteryTier.gold.stars,
            MasteryTier.crownLevels,
          ),
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 480 ? 4 : 3;
            const gap = 10.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final game in _games)
                  SizedBox(
                    width: width,
                    child: _MasteryTile(
                      game: game,
                      tier: progress.mastery(game.id),
                      stars: progress.masteryStars(game.id),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Semantics(header: true, child: Text(text, style: AppText.title)),
  );
}

/// Total stars and a bar from the last reached milestone to the next.
class _NextCard extends StatelessWidget {
  const _NextCard({required this.stars, required this.milestones});

  final int stars;
  final List<StarMilestone> milestones;

  @override
  Widget build(BuildContext context) {
    final next = nextMilestone(milestones, stars);
    var from = 0;
    for (final m in milestones) {
      if (m.stars <= stars) from = m.stars;
    }
    final value = next == null
        ? 1.0
        : ((stars - from) / (next.stars - from)).clamp(0.0, 1.0);
    final text = next == null
        ? context.l10n.everyUnlock
        : context.l10n.starsToNext(next.stars - stars, next.title);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star_rounded, color: starColor, size: 32),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    context.l10n.starCount(stars),
                    style: AppText.display,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(text, style: AppText.body),
          const SizedBox(height: 10),
          Semantics(
            label: next == null
                ? context.l10n.allUnlocks
                : context.l10n.starsOfNext(stars, next.stars, next.title),
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 10,
                  backgroundColor: AppColors.glassStrong,
                  valueColor: const AlwaysStoppedAnimation(starColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One stop on the road: a dot on the line, the unlock and its cost.
class _RoadStop extends StatelessWidget {
  const _RoadStop({
    required this.milestone,
    required this.reached,
    required this.first,
    required this.last,
  });

  final StarMilestone milestone;
  final bool reached;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = reached ? starColor : AppColors.glassBorder;
    Widget line(bool visible) => Expanded(
      child: Container(width: 3, color: visible ? color : Colors.transparent),
    );
    return Semantics(
      label: context.l10n.milestoneSaid(
        milestone.title,
        milestone.stars,
        reached ? context.l10n.unlockedWord : context.l10n.lockedWord,
      ),
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Column(
                children: [
                  line(!first),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: reached ? starColor : AppColors.glassStrong,
                      border: Border.all(color: color, width: 2),
                    ),
                    child: Icon(
                      reached
                          ? Icons.check_rounded
                          : Icons.lock_outline_rounded,
                      size: 16,
                      color: reached
                          ? AppColors.textOnAccent
                          : AppColors.textMuted,
                    ),
                  ),
                  line(!last),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  milestone.title,
                  style: AppText.body.copyWith(
                    color: reached ? AppColors.text : AppColors.textMuted,
                  ),
                ),
              ),
            ),
            StarCountPill(stars: milestone.stars),
          ],
        ),
      ),
    );
  }
}

/// A game's icon with its mastery ring, tier name and stars.
class _MasteryTile extends StatelessWidget {
  const _MasteryTile({
    required this.game,
    required this.tier,
    required this.stars,
  });

  final HubGame game;
  final MasteryTier tier;
  final int stars;

  @override
  Widget build(BuildContext context) {
    final next = tier.next;
    final nextText = next == null
        ? context.l10n.mastered
        : next == MasteryTier.crown
        ? context.l10n.crownAbout
        : '$stars / ${next.stars} ★';
    final tierText = tier == MasteryTier.none
        ? context.l10n.noTier
        : context.l10n.tierTitle(tier);
    return Semantics(
      label: context.l10n.gameMastery(game.title, tierText, stars),
      excludeSemantics: true,
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
        child: Column(
          children: [
            MasteryBadge(icon: game.icon, size: 48, tier: tier),
            const SizedBox(height: 8),
            Text(
              game.title,
              style: AppText.body.copyWith(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              tierText,
              style: AppText.caption.copyWith(
                color: tier == MasteryTier.none
                    ? AppColors.textMuted
                    : tier.colors.first,
              ),
            ),
            Text(
              nextText,
              style: AppText.caption.copyWith(fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
