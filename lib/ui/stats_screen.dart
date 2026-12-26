import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../arcade/arcade_catalog.dart';
import '../game/game_mode.dart';
import '../progress.dart';
import 'app_theme.dart';
import 'glass_page.dart';

/// Totals, plus level reached and fastest win per mode. Before anything
/// is played it shows a hint and a Play Levels button, which pops this
/// screen with [GameMode.levels] so home opens that mode.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, required this.progress});

  final Progress progress;

  /// Seconds as m:ss, or a dash when there is no time yet.
  static String formatTime(double? seconds) {
    if (seconds == null) return '-';
    final s = seconds.round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = progress;
    if (!p.hasPlayed) {
      return GlassPage(
        title: context.l10n.stats,
        children: [
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  context.l10n.statsEmpty,
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                AccentButton(
                  label: context.l10n.playLevels,
                  onPressed: () =>
                      Navigator.of(context).pop<GameMode>(GameMode.levels),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return GlassPage(
      title: context.l10n.stats,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: _Big(
                  label: context.l10n.levelsSolved,
                  value: '${p.levelsSolved}',
                ),
              ),
              Expanded(
                child: _Big(
                  label: context.l10n.totalStars,
                  value: '${p.totalStars}',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Semantics(
            header: true,
            child: const Text('Color Flow', style: AppText.title),
          ),
        ),
        for (final mode in GameMode.values) ...[
          GlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.modeTitle(mode),
                  style: AppText.title.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 8),
                ..._rows(context.l10n, mode),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final game in ArcadeGame.values)
          if ((game != ArcadeGame.mooMunch || p.mooMunchUnlocked) &&
              (game != ArcadeGame.starStitch || p.starStitchUnlocked)) ...[
            GlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(game.title, style: AppText.title.copyWith(fontSize: 18)),
                  const SizedBox(height: 8),
                  _Row(context.l10n.levelReached, '${p.gameLevel(game.id)}'),
                  _Row(context.l10n.stars, '${p.gameStars(game.id)}'),
                  if (game.hasEndless) ...[
                    _Row(context.l10n.bestEndless, '${p.gameBest(game.id)}'),
                    _Row(
                      context.l10n.endlessPoints,
                      '${p.gamePoints(game.id)}',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  List<Widget> _rows(AppLocalizations l10n, GameMode mode) {
    final p = progress;
    switch (mode) {
      case GameMode.endless:
        return [
          _Row(l10n.bestScoreLabel, '${p.endlessBest}'),
          _Row(l10n.pointsEarned, '${p.endlessPoints}'),
        ];
      case GameMode.rush:
        return [_Row(l10n.bestScoreLabel, '${p.rushBest}')];
      case GameMode.daily:
        return [
          _Row(l10n.dailiesSolved, '${p.dailiesSolved}'),
          _Row(l10n.bestTime, formatTime(p.bestTime(mode))),
        ];
      default:
        return [
          _Row(l10n.levelReached, '${p.level(mode)}'),
          _Row(l10n.bestTime, formatTime(p.bestTime(mode))),
        ];
    }
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: AppText.display),
        Text(label, style: AppText.caption),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.body)),
          Text(
            value,
            style: AppText.body.copyWith(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
