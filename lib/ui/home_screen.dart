import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../game/game_feedback.dart';
import '../game/game_mode.dart';
import '../progress.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'day_list_screen.dart';
import 'game_screen.dart';
import 'escape_to_go_back.dart';
import 'glass_page.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'themes_screen.dart';

/// Start screen: one glass card per game mode.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
  });

  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The day may have changed in the background, and with it the daily.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  static const Map<GameMode, IconData> _icons = {
    GameMode.levels: Icons.grid_view_rounded,
    GameMode.moves: Icons.touch_app_rounded,
    GameMode.timed: Icons.timer_outlined,
    GameMode.daily: Icons.calendar_today_rounded,
    GameMode.endless: Icons.all_inclusive_rounded,
    GameMode.beltFull: Icons.sync_rounded,
    GameMode.rush: Icons.bolt_rounded,
  };

  Future<void> _open(GameMode mode) => _push(
    (_) => GameScreen(
      mode: mode,
      progress: widget.progress,
      settings: widget.settings,
      sounds: widget.sounds,
    ),
  );

  /// Every daily puzzle, also of earlier days.
  Future<void> _openDays() {
    final today = DateTime.now();
    return _push(
      (_) => DayListScreen(
        title: context.l10n.dailyPuzzles,
        today: today,
        starsOf: widget.progress.dailyStars,
        onOpen: (day) => _push<void>(
          (_) => GameScreen(
            mode: GameMode.daily,
            earlierDay: dayKey(day) == dayKey(today) ? null : day,
            progress: widget.progress,
            settings: widget.settings,
            sounds: widget.sounds,
          ),
        ),
      ),
    );
  }

  Future<T?> _push<T>(WidgetBuilder builder) async {
    final result = await Navigator.of(context)
        .push(MaterialPageRoute<T>(builder: builder));
    // Progress or settings may have changed on the other screen.
    if (mounted) setState(() {});
    return result;
  }

  Future<void> _openStats() async {
    final mode = await _push<GameMode>(
      (_) => StatsScreen(progress: widget.progress),
    );
    // The empty stats page asks to play a mode.
    if (mode != null && mounted) await _open(mode);
  }

  String _status(GameMode mode, DateTime today) {
    final p = widget.progress;
    final inProgress =
        Progress.keepsState(mode) && p.hasSavedState(mode, today);
    switch (mode) {
      case GameMode.daily:
        final weekday = context.l10n.weekday(today);
        if (p.dailySolved(today)) return context.l10n.daySolved(weekday);
        return inProgress ? context.l10n.withInProgress(weekday) : weekday;
      case GameMode.endless:
        return context.l10n.bestScore(p.endlessBest);
      case GameMode.rush:
        return context.l10n.bestScore(p.rushBest);
      default:
        final level = context.l10n.levelNumber(p.level(mode));
        return inProgress ? context.l10n.withInProgress(level) : level;
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return Scaffold(
      backgroundColor: AppColors.bgDeep,
      body: Stack(
        children: [
          const GlowBackground(),
          EscapeToGoBack(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => ListView(
                  padding: pagePadding(constraints.maxWidth),
                  children: [
                    Row(
                      children: [
                        const PageBackButton(),
                        const Spacer(),
                        RoundIconButton(
                          icon: Icons.bar_chart_rounded,
                          tooltip: context.l10n.stats,
                          onPressed: _openStats,
                        ),
                        const SizedBox(width: 8),
                        RoundIconButton(
                          icon: Icons.palette_outlined,
                          tooltip: context.l10n.themes,
                          onPressed: () => _push(
                            (_) => ThemesScreen(
                              progress: widget.progress,
                              settings: widget.settings,
                              sounds: widget.sounds,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        RoundIconButton(
                          icon: Icons.settings_outlined,
                          tooltip: context.l10n.settings,
                          onPressed: () => _push(
                            (_) => SettingsScreen(settings: widget.settings),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          Flexible(
                            child: Semantics(
                              container: true,
                              header: true,
                              child: const Text(
                                'Color Flow',
                                style: AppText.display,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          StarCountPill(stars: widget.progress.totalStars),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(8, 4, 8, 24),
                      child: Text(context.l10n.pickMode, style: AppText.body),
                    ),
                    for (final mode in GameMode.values) ...[
                      _ModeCard(
                        icon: _icons[mode]!,
                        title: context.l10n.modeTitle(mode),
                        description: context.l10n.modeAbout(mode),
                        status: _status(mode, today),
                        onTap: () => _open(mode),
                      ),
                      if (mode == GameMode.daily) ...[
                        const SizedBox(height: 8),
                        GlassButton(
                          label: context.l10n.earlierDays,
                          onPressed: _openDays,
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.status,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // One node for screen readers: title and status, tap to open.
    return Semantics(
      button: true,
      label: '$title, $status',
      hint: description,
      onTap: onTap,
      excludeSemantics: true,
      child: Stack(
        children: [
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.accentGradient,
                  ),
                  child: Icon(icon, color: AppColors.textOnAccent),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.title.copyWith(fontSize: 18)),
                      const SizedBox(height: 2),
                      Text(description, style: AppText.caption),
                      const SizedBox(height: 8),
                      GlassPill(text: status),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.card),
                onTap: onTap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
