import 'package:material_ui/material_ui.dart';

import '../audio/sound_pack.dart';
import '../celebration.dart';
import '../game/game_feedback.dart';
import '../progress.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'backgrounds.dart';
import 'celebration_overlay.dart';
import 'glass_page.dart';

/// Block color themes and app backgrounds. Locked ones show their star
/// cost.
class ThemesScreen extends StatefulWidget {
  const ThemesScreen({
    super.key,
    required this.progress,
    required this.settings,
    this.sounds,
  });

  final Progress progress;
  final Settings settings;

  /// Plays a sample when a sound pack is picked. Null plays nothing.
  final GameSounds? sounds;

  @override
  State<ThemesScreen> createState() => _ThemesScreenState();
}

class _ThemesScreenState extends State<ThemesScreen> {
  Future<void> _select(BlockTheme theme, int stars) async {
    if (await widget.settings.selectTheme(theme, stars) && mounted) {
      setState(() {});
    }
  }

  Future<void> _selectBackground(BackgroundTheme background, int stars) async {
    if (await widget.settings.selectBackground(background, stars) && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final stars = widget.progress.totalStars;
    final next = nextUnlockCost(stars);
    final selected = widget.settings.theme;
    return GlassPage(
      title: 'Themes',
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Earn stars to unlock.', style: AppText.body),
            ),
            StarCountPill(stars: stars),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          next == null
              ? 'Everything is unlocked.'
              : 'Next unlock at $next stars.',
          style: AppText.caption,
        ),
        if (widget.settings.colorBlind) ...[
          const SizedBox(height: 8),
          const Text(
            'The color-blind palette is on in Settings and is used instead.',
            style: AppText.caption,
          ),
        ],
        const SizedBox(height: 16),
        const _SectionTitle('Blocks'),
        for (final theme in BlockTheme.values) ...[
          _ThemeCard(
            theme: theme,
            unlocked: theme.unlockedWith(stars),
            selected: theme == selected,
            onTap: () => _select(theme, stars),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        const _SectionTitle('Backgrounds'),
        for (final background in BackgroundTheme.values) ...[
          UnlockCard(
            title: background.title,
            cost: background.cost,
            unlocked: background.unlockedWith(stars),
            selected: background == widget.settings.backgroundTheme,
            onTap: () => _selectBackground(background, stars),
            preview: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.block),
              child: SizedBox(
                height: 56,
                child: AppBackground(theme: background, animate: false),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _CelebrationSection(settings: widget.settings, stars: stars),
        _SoundPackSection(
          settings: widget.settings,
          stars: stars,
          sounds: widget.sounds,
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Semantics(
        header: true,
        child: Text(text, style: AppText.title.copyWith(fontSize: 20)),
      ),
    );
  }
}

/// A tappable card for one unlockable item: title, [preview], and a check
/// when selected or a lock and the star cost when locked.
class UnlockCard extends StatelessWidget {
  const UnlockCard({
    super.key,
    required this.title,
    required this.cost,
    required this.unlocked,
    required this.selected,
    required this.onTap,
    required this.preview,
  });

  final String title;
  final int cost;
  final bool unlocked;
  final bool selected;
  final VoidCallback onTap;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final Widget trailing;
    if (selected) {
      trailing = const Icon(
        Icons.check_circle_rounded,
        color: AppColors.accentMint,
      );
    } else if (unlocked) {
      trailing = const SizedBox(width: 24);
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, color: AppColors.textMuted, size: 18),
          const SizedBox(width: 6),
          StarCountPill(stars: cost),
        ],
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      enabled: unlocked,
      label: unlocked ? null : '$title, locked, $cost stars',
      excludeSemantics: !unlocked,
      child: Opacity(
        opacity: unlocked ? 1 : 0.6,
        child: Stack(
          children: [
            GlassCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppText.title.copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 10),
                        preview,
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  trailing,
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  onTap: unlocked ? onTap : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.unlocked,
    required this.selected,
    required this.onTap,
  });

  final BlockTheme theme;
  final bool unlocked;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Widget trailing;
    if (selected) {
      trailing = const Icon(
        Icons.check_circle_rounded,
        color: AppColors.accentMint,
      );
    } else if (unlocked) {
      trailing = const SizedBox(width: 24);
    } else {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, color: AppColors.textMuted, size: 18),
          const SizedBox(width: 6),
          StarCountPill(stars: theme.cost),
        ],
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      enabled: unlocked,
      label: unlocked ? null : '${theme.title}, locked, ${theme.cost} stars',
      excludeSemantics: !unlocked,
      child: Opacity(
        opacity: unlocked ? 1 : 0.6,
        child: Stack(
          children: [
            GlassCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          theme.title,
                          style: AppText.title.copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final color in theme.palette)
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.block / 2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  trailing,
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  onTap: unlocked ? onTap : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Win celebrations. Tapping an unlocked one selects it and replays its
/// preview.
class _CelebrationSection extends StatefulWidget {
  const _CelebrationSection({required this.settings, required this.stars});

  final Settings settings;
  final int stars;

  @override
  State<_CelebrationSection> createState() => _CelebrationSectionState();
}

class _CelebrationSectionState extends State<_CelebrationSection> {
  /// Bumped on every tap so the tapped preview plays again.
  int _replays = 0;

  Future<void> _select(Celebration celebration) async {
    await widget.settings.selectCelebration(celebration, widget.stars);
    if (mounted) setState(() => _replays++);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.settings.celebration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: const Text('Celebrations', style: AppText.title),
        ),
        const SizedBox(height: 4),
        const Text('Plays when you win a level.', style: AppText.caption),
        const SizedBox(height: 12),
        for (final celebration in Celebration.values) ...[
          _UnlockCard(
            title: celebration.title,
            description: celebration.description,
            cost: celebration.cost,
            unlocked: celebration.unlockedWith(widget.stars),
            selected: celebration == selected,
            onTap: () => _select(celebration),
            leading: _CelebrationPreview(
              key: ValueKey('${celebration.name}-$_replays'),
              celebration: celebration,
              unlocked: celebration.unlockedWith(widget.stars),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Small box that plays a celebration once.
class _CelebrationPreview extends StatelessWidget {
  const _CelebrationPreview({
    super.key,
    required this.celebration,
    required this.unlocked,
  });

  final Celebration celebration;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.block * 1.5),
      child: SizedBox(
        width: 72,
        height: 56,
        child: ColoredBox(
          color: AppColors.well,
          child: celebration == Celebration.standard || !unlocked
              ? Icon(
                  unlocked ? Icons.check_box_outline_blank_rounded : Icons.lock,
                  color: AppColors.textMuted,
                  size: 20,
                )
              : CelebrationOverlay(
                  celebration: celebration,
                  stillWhenReduced: true,
                ),
        ),
      ),
    );
  }
}

/// Sound packs. Tapping an unlocked one selects it and plays a sample.
class _SoundPackSection extends StatefulWidget {
  const _SoundPackSection({
    required this.settings,
    required this.stars,
    required this.sounds,
  });

  final Settings settings;
  final int stars;
  final GameSounds? sounds;

  @override
  State<_SoundPackSection> createState() => _SoundPackSectionState();
}

class _SoundPackSectionState extends State<_SoundPackSection> {
  Future<void> _select(SoundPack pack) async {
    if (!await widget.settings.selectSoundPack(pack, widget.stars)) return;
    // Settings listeners switch the player to the pack first.
    widget.sounds?.win();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.settings.soundPack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: const Text('Sounds', style: AppText.title),
        ),
        const SizedBox(height: 4),
        Text(
          widget.settings.sound
              ? 'Tap a pack to hear it.'
              : 'Sound is off in Settings.',
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        for (final pack in SoundPack.values) ...[
          _UnlockCard(
            title: pack.title,
            description: pack.description,
            cost: pack.cost,
            unlocked: pack.unlockedWith(widget.stars),
            selected: pack == selected,
            onTap: () => _select(pack),
            leading: Icon(
              pack.unlockedWith(widget.stars)
                  ? Icons.music_note_rounded
                  : Icons.lock,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// A card for one unlockable: [leading], title and description, and a
/// check when selected or the star cost when locked.
class _UnlockCard extends StatelessWidget {
  const _UnlockCard({
    required this.title,
    required this.description,
    required this.cost,
    required this.unlocked,
    required this.selected,
    required this.onTap,
    required this.leading,
  });

  final String title;
  final String description;
  final int cost;
  final bool unlocked;
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;

  @override
  Widget build(BuildContext context) {
    final Widget trailing;
    if (selected) {
      trailing = const Icon(
        Icons.check_circle_rounded,
        color: AppColors.accentMint,
      );
    } else if (unlocked) {
      trailing = const SizedBox(width: 24);
    } else {
      trailing = StarCountPill(stars: cost);
    }
    return Semantics(
      button: true,
      selected: selected,
      enabled: unlocked,
      label: unlocked ? null : '$title, locked, $cost stars',
      excludeSemantics: !unlocked,
      child: Opacity(
        opacity: unlocked ? 1 : 0.6,
        child: Stack(
          children: [
            GlassCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppText.title.copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 2),
                        Text(description, style: AppText.caption),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  trailing,
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  onTap: unlocked ? onTap : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
