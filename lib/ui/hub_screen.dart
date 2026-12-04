import 'package:flutter/material.dart';

import '../arcade/arcade_level_screen.dart';
import '../game/game_feedback.dart';
import '../game/game_mode.dart';
import '../hub/daily_three.dart';
import '../hub/hub_arrange.dart';
import '../hub/hub_game.dart';
import '../mastery.dart';
import '../progress.dart';
import '../settings.dart';
import 'achievements_screen.dart';
import 'app_theme.dart';
import 'game_screen.dart';
import 'glass_page.dart';
import 'home_screen.dart';
import 'mastery_badge.dart';
import 'arcade_mode_screen.dart';
import 'settings_screen.dart';
import 'star_road_screen.dart';
import 'stats_screen.dart';
import 'themes_screen.dart';

/// First screen: one card per game. Color Flow and Moo Munch open their
/// mode lists; the other games open their next level. Stars from every
/// game add up and unlock themes for all of them.
///
/// The player picks a view (list, grid, compact list) and a sort (custom
/// order, recently played), filters by kind, stars favorites (shown
/// first), moves games and hides them. Hiding every game unlocks Moo
/// Munch.
///
/// Above the games: a Continue card for the last played game and the
/// Daily 3, three games a day with a level to win in each.
class HubScreen extends StatefulWidget {
  const HubScreen({
    super.key,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
  });

  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen> {
  Progress get _progress => widget.progress;
  Settings get _settings => widget.settings;

  /// Today's Daily 3 picks and the day they belong to (yyyymmdd).
  List<DailyPick> _daily = const [];
  int? _dailyDay;
  bool _dailySyncing = false;

  @override
  void initState() {
    super.initState();
    _syncDaily();
  }

  DateTime get _today {
    final now = _progress.clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// Loads today's Daily 3, making the picks on the first visit of the day.
  Future<void> _syncDaily() async {
    if (_dailySyncing) return;
    _dailySyncing = true;
    final today = _today;
    final picks = await DailyThree.ensure(
      _progress,
      today,
      hidden: {
        ..._settings.hiddenGames,
        for (final game in HubGame.values)
          if (!_settings.inJustSome(game)) game,
      },
    );
    _dailySyncing = false;
    if (!mounted) return;
    setState(() {
      _daily = picks;
      _dailyDay = dayKey(today);
    });
  }

  Future<T?> _push<T>(WidgetBuilder builder) async {
    final result = await Navigator.of(context)
        .push(MaterialPageRoute<T>(builder: builder));
    // Progress or settings may have changed on the other screen.
    if (mounted) setState(() {});
    // The day may have turned while the other screen was open.
    if (mounted) await _syncDaily();
    return result;
  }

  /// Opens the next level of [game] directly: Color Flow's Levels mode,
  /// or the level screen of a hub game (skipping its mode list).
  Future<void> _playNext(HubGame game) async {
    await _progress.markPlayed(game.id, DateTime.now());
    if (!mounted) return;
    final arcade = game.arcade;
    await _push(
      (_) => arcade == null
          ? GameScreen(
              mode: GameMode.levels,
              progress: _progress,
              settings: _settings,
              sounds: widget.sounds,
            )
          : ArcadeLevelScreen(
              game: arcade,
              progress: _progress,
              settings: _settings,
              sounds: widget.sounds,
            ),
    );
  }

  Future<void> _open(HubGame game) async {
    await _progress.markPlayed(game.id, DateTime.now());
    if (!mounted) return;
    final arcade = game.arcade;
    if (arcade == null) {
      await _push(
        (_) => HomeScreen(
          progress: _progress,
          settings: _settings,
          sounds: widget.sounds,
        ),
      );
    } else if (arcade.hasEndless) {
      await _push(
        (_) => ArcadeModeScreen(
          game: arcade,
          progress: _progress,
          settings: _settings,
          sounds: widget.sounds,
        ),
      );
    } else {
      await _push(
        (_) => ArcadeLevelScreen(
          game: arcade,
          progress: _progress,
          settings: _settings,
          sounds: widget.sounds,
        ),
      );
    }
  }

  Future<void> _openStats() async {
    final mode = await _push<GameMode>((_) => StatsScreen(progress: _progress));
    // The empty stats page asks to play a Color Flow mode.
    if (mode != null && mounted) {
      await _push(
        (_) => GameScreen(
          mode: mode,
          progress: _progress,
          settings: _settings,
          sounds: widget.sounds,
        ),
      );
    }
  }

  Future<void> _openSettings() => _push(
    (_) => SettingsScreen(
      settings: _settings,
      showMooMunch: _progress.mooMunchUnlocked,
    ),
  );

  /// Games in the player's own order: not hidden, and Moo Munch only
  /// once it is unlocked.
  List<HubGame> get _unhidden => [
    for (final game in _settings.gameOrder)
      if (!_settings.isHidden(game) &&
          (game != HubGame.mooMunch || _progress.mooMunchUnlocked))
        game,
  ];

  /// The games the hub shows in the player's own order: [_unhidden],
  /// narrowed to the picked games while "Just some games" is on.
  List<HubGame> get _customShown => [
    for (final game in _unhidden)
      if (_settings.inJustSome(game)) game,
  ];

  /// Games as the hub shows them: the selected sort and filter, with
  /// favorites first.
  List<HubGame> get _shown =>
      arrangeHub(_sorted, favorites: _settings.favorites, filter: _filter);

  /// The kind filter, which "Just some games" sets aside.
  HubCategory? get _filter =>
      _settings.justSomeActive ? null : _settings.hubFilter;

  /// Every shown game in the selected sort.
  List<HubGame> get _sorted {
    final custom = _customShown;
    if (_settings.hubSort == HubSort.custom) return custom;
    final games = [...custom];
    games.sort((a, b) {
      final pa = _progress.lastPlayed(a.id);
      final pb = _progress.lastPlayed(b.id);
      if (pa == null && pb == null) {
        return custom.indexOf(a) - custom.indexOf(b);
      }
      if (pa == null) return 1;
      if (pb == null) return -1;
      return pb.compareTo(pa);
    });
    return games;
  }

  /// Takes [game] off the "Just some games" list, with an undo.
  Future<void> _unpick(HubGame game) async {
    await _settings.setPicked(game, false);
    if (!mounted) return;
    final allBack = !_settings.justSome;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          allBack
              ? 'No games left on your list, so every game is back.'
              : '${game.title} is off your list.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await _settings.setPicked(game, true);
            if (allBack) await _settings.setJustSome(true);
          },
        ),
      ),
    );
  }

  Future<void> _hide(HubGame game) async {
    await _settings.setHidden(game, true);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_unhidden.isEmpty && !_progress.mooMunchUnlocked) {
      // Every game is hidden: the cow wanders in, and stays.
      await _progress.unlockMooMunch();
      if (!mounted) return;
      setState(() {});
      messenger.showSnackBar(
        const SnackBar(
          content: Text('A hungry cow wandered in. Say hi to Moo Munch!'),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text('${game.title} is hidden. Show it again in Settings.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _settings.setHidden(game, false),
        ),
      ),
    );
  }

  String _status(HubGame game) {
    final p = _progress;
    final arcade = game.arcade;
    if (arcade == null) return 'Level ${p.level(GameMode.levels)}';
    final stars = p.gameStars(arcade.id);
    final level = 'Level ${p.gameLevel(arcade.id)}';
    return stars == 0 ? level : '$level · $stars ★';
  }

  String _description(HubGame game) =>
      game.arcade?.description ??
      'Sort colored blocks through a looping belt. '
          '${GameMode.values.length} modes.';

  Future<void> _showGameMenu(HubGame game) async {
    final custom = _settings.hubSort == HubSort.custom;
    final favorite = _settings.isFavorite(game);
    // Moves swap the game with its neighbour on screen, within its group
    // (favorites or the rest), so the move is what the player sees.
    final shown = _shown;
    final index = shown.indexOf(game);
    HubGame? neighbour(int i) =>
        i >= 0 && i < shown.length && _settings.isFavorite(shown[i]) == favorite
        ? shown[i]
        : null;
    final above = neighbour(index - 1);
    final below = neighbour(index + 1);
    const onlyCustom = 'Only in Custom order';
    final action = await showModalBottomSheet<_GameAction>(
      context: context,
      backgroundColor: AppColors.bgMid,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Semantics(
                header: true,
                child: Text(game.title, style: AppText.title),
              ),
            ),
            _SheetTile(
              icon: favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              title: favorite ? 'Remove from favorites' : 'Add to favorites',
              subtitle: favorite ? null : 'Favorites show first.',
              onTap: () => Navigator.of(context).pop(_GameAction.favorite),
            ),
            _SheetTile(
              icon: Icons.arrow_upward_rounded,
              title: 'Move up',
              subtitle: custom ? null : onlyCustom,
              enabled: custom && above != null,
              onTap: () => Navigator.of(context).pop(_GameAction.up),
            ),
            _SheetTile(
              icon: Icons.arrow_downward_rounded,
              title: 'Move down',
              subtitle: custom ? null : onlyCustom,
              enabled: custom && below != null,
              onTap: () => Navigator.of(context).pop(_GameAction.down),
            ),
            if (_settings.justSomeActive)
              _SheetTile(
                icon: Icons.remove_circle_outline,
                title: 'Remove from my games',
                subtitle: 'Add it back under Just some games in Settings.',
                onTap: () => Navigator.of(context).pop(_GameAction.unpick),
              )
            else
              _SheetTile(
                icon: Icons.visibility_off_outlined,
                title: 'Hide game',
                subtitle: 'Show it again in Settings.',
                onTap: () => Navigator.of(context).pop(_GameAction.hide),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (action) {
      case _GameAction.favorite:
        await _settings.setFavorite(game, !favorite);
      case _GameAction.up:
        if (above != null) {
          await _settings.moveShown([above, game], game, up: true);
        }
      case _GameAction.down:
        if (below != null) {
          await _settings.moveShown([game, below], game, up: false);
        }
      case _GameAction.hide:
        await _hide(game);
      case _GameAction.unpick:
        await _unpick(game);
      case null:
        break;
    }
  }

  Future<void> _showViewMenu() async {
    final reorder = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.bgMid,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: _settings,
        builder: (context, _) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SheetHeader('View'),
                for (final view in HubView.values)
                  _SheetTile(
                    icon: view.icon,
                    title: view.title,
                    selected: _settings.hubView == view,
                    onTap: () => _settings.setHubView(view),
                  ),
                const _SheetHeader('Sort'),
                for (final sort in HubSort.values)
                  _SheetTile(
                    icon: sort == HubSort.custom
                        ? Icons.drag_indicator_rounded
                        : Icons.history_rounded,
                    title: sort.title,
                    selected: _settings.hubSort == sort,
                    onTap: () => _settings.setHubSort(sort),
                  ),
                const Divider(color: AppColors.glassBorder, height: 24),
                _SheetTile(
                  icon: Icons.swap_vert_rounded,
                  title: 'Reorder games',
                  subtitle: 'Drag games into your own order.',
                  onTap: () => Navigator.of(context).pop(true),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
    if (reorder == true && mounted) await _showReorderSheet();
  }

  Future<void> _showReorderSheet() async {
    // The drag order is the custom order, so the hub switches to it.
    await _settings.setHubSort(HubSort.custom);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgMid,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: _settings,
        builder: (context, _) {
          // Favorites first, as on the hub; dragging orders each group.
          final games = arrangeHub(
            _customShown,
            favorites: _settings.favorites,
          );
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.75,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                    child: Semantics(
                      header: true,
                      child: const Text('Reorder games', style: AppText.title),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      'Drag the handle to move a game.',
                      style: AppText.caption,
                    ),
                  ),
                  Flexible(
                    child: ReorderableListView(
                      shrinkWrap: true,
                      buildDefaultDragHandles: false,
                      onReorderItem: (from, to) {
                        final next = [...games];
                        next.insert(to, next.removeAt(from));
                        _settings.reorderShown(next);
                      },
                      children: [
                        for (final (i, game) in games.indexed)
                          ListTile(
                            key: ValueKey(game),
                            leading: Icon(game.icon, color: AppColors.text),
                            title: Text(
                              game.title,
                              style: AppText.body.copyWith(
                                color: AppColors.text,
                              ),
                            ),
                            trailing: ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: AppColors.textMuted,
                                  semanticLabel: 'Drag to move',
                                ),
                              ),
                            ),
                            contentPadding: const EdgeInsets.only(
                              left: 24,
                              right: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: AccentButton(
                      label: 'Done',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _gameWidget(HubGame game, HubView view) {
    final status = _status(game);
    final mastery = _progress.mastery(game.id);
    final favorite = _settings.isFavorite(game);
    void onTap() => _open(game);
    void onLongPress() => _showGameMenu(game);
    return switch (view) {
      HubView.list => HubCard(
        icon: game.icon,
        title: game.title,
        description: _description(game),
        status: status,
        mastery: mastery,
        favorite: favorite,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
      HubView.compact => HubCompactRow(
        icon: game.icon,
        title: game.title,
        status: status,
        mastery: mastery,
        favorite: favorite,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
      HubView.grid => HubTile(
        icon: game.icon,
        title: game.title,
        status: status,
        mastery: mastery,
        favorite: favorite,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    };
  }

  /// Continue card and Daily 3 above the games. Both stay out of the way
  /// while every game is hidden.
  List<Widget> _topCards() {
    if (_customShown.isEmpty) return const [];
    final last = continueGame(_customShown, (g) => _progress.lastPlayed(g.id));
    final today = _today;
    return [
      if (last != null) ...[
        HubContinueCard(
          icon: last.icon,
          title: last.title,
          status: 'Level ${DailyThree.frontier(_progress, last)}',
          mastery: _progress.mastery(last.id),
          onTap: () => _playNext(last),
        ),
        const SizedBox(height: 12),
      ],
      if (_daily.isNotEmpty && _dailyDay == dayKey(today)) ...[
        DailyThreeCard(
          picks: _daily,
          done: {
            for (final pick in _daily)
              if (_progress.dailyThreeDone(today).contains(pick.game.id))
                pick.game,
          },
          streak: _progress.dailyThreeStreak(today),
          complete: _progress.dailyThreeComplete(today),
          onOpen: _playNext,
        ),
        const SizedBox(height: 16),
      ],
    ];
  }

  /// Shown instead of the filters while "Just some games" is on: how many
  /// games are picked, a way to change them and a way back to all games.
  Widget _justSomeBar() {
    final count = _customShown.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Just your ${count == 1 ? 'game' : '$count games'}',
                style: AppText.body,
              ),
            ),
            TextButton(
              onPressed: _openSettings,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentMint,
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Edit', semanticsLabel: 'Edit your games'),
            ),
            TextButton(
              onPressed: () => _settings.setJustSome(false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentMint,
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Show all', semanticsLabel: 'Show all games'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChips() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final filter in [null, ...HubCategory.values])
          HubFilterChip(
            label: filter?.title ?? 'All',
            selected: _settings.hubFilter == filter,
            onTap: () => _settings.setHubFilter(filter),
          ),
      ],
    ),
  );

  List<Widget> _games(double width) {
    final games = _shown;
    final filter = _filter;
    if (games.isEmpty && filter != null && _customShown.isNotEmpty) {
      return [
        GlassCard(
          child: Column(
            children: [
              Text(
                'No ${filter.title.toLowerCase()} games to show.',
                style: AppText.title,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Pick another filter, or show hidden games in Settings.',
                style: AppText.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AccentButton(
                label: 'Show all games',
                onPressed: () => _settings.setHubFilter(null),
              ),
            ],
          ),
        ),
      ];
    }
    if (games.isEmpty) {
      return [
        GlassCard(
          child: Column(
            children: [
              const Text(
                'All games are hidden.',
                style: AppText.title,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Show them again in Settings.',
                style: AppText.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AccentButton(label: 'Open Settings', onPressed: _openSettings),
            ],
          ),
        ),
      ];
    }
    final view = _settings.hubView;
    final gap = view == HubView.compact ? 8.0 : 12.0;
    if (view != HubView.grid) {
      return [
        for (final (i, game) in games.indexed) ...[
          if (i > 0) SizedBox(height: gap),
          _gameWidget(game, view),
        ],
      ];
    }
    final columns = width >= 480 ? 3 : 2;
    return [
      for (var start = 0; start < games.length; start += columns) ...[
        if (start > 0) SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(
                  child: start + c < games.length
                      ? _gameWidget(games[start + c], view)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_dailyDay != null && _dailyDay != dayKey(_today)) {
      // A new day began while the hub was open.
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncDaily());
    }
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: Stack(
          children: [
            const GlowBackground(),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final padding = pagePadding(constraints.maxWidth);
                  return ListView(
                    padding: padding,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          RoundIconButton(
                            icon: Icons.tune_rounded,
                            tooltip: 'View and order',
                            onPressed: _showViewMenu,
                          ),
                          const SizedBox(width: 8),
                          RoundIconButton(
                            icon: Icons.bar_chart_rounded,
                            tooltip: 'Stats',
                            onPressed: _openStats,
                          ),
                          const SizedBox(width: 8),
                          RoundIconButton(
                            icon: Icons.palette_outlined,
                            tooltip: 'Themes',
                            onPressed: () => _push(
                              (_) => ThemesScreen(
                                progress: _progress,
                                settings: _settings,
                                sounds: widget.sounds,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AchievementsButton(
                            progress: _progress,
                            onPressed: () => _push(
                              (_) => AchievementsScreen(progress: _progress),
                            ),
                          ),
                          const SizedBox(width: 8),
                          RoundIconButton(
                            icon: Icons.settings_outlined,
                            tooltip: 'Settings',
                            onPressed: _openSettings,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'Lorem Arcade',
                                style: AppText.display,
                              ),
                            ),
                            const SizedBox(width: 12),
                            StarCountPill(
                              stars: _progress.totalStars,
                              onTap: () => _push(
                                (_) => StarRoadScreen(progress: _progress),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(8, 4, 8, 24),
                        child: Text(
                          'Stars from every game unlock themes. '
                          'Long-press a game to star, move or hide it.',
                          style: AppText.body,
                        ),
                      ),
                      ..._topCards(),
                      if (_settings.justSomeActive)
                        _justSomeBar()
                      else if (_customShown.isNotEmpty)
                        _filterChips(),
                      ..._games(constraints.maxWidth - padding.horizontal),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _GameAction { favorite, up, down, hide, unpick }

class _SheetHeader extends StatelessWidget {
  const _SheetHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
    child: Semantics(header: true, child: Text(text, style: AppText.caption)),
  );
}

/// One choice in a hub bottom sheet. [selected] shows a check mark.
class _SheetTile extends StatelessWidget {
  const _SheetTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.enabled = true,
    this.selected,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool enabled;
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppColors.text : AppColors.textMuted;
    return Semantics(
      selected: selected,
      child: ListTile(
        enabled: enabled,
        leading: Icon(icon, color: color),
        title: Text(title, style: AppText.body.copyWith(color: color)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, style: AppText.caption),
        trailing: selected == true
            ? const Icon(Icons.check_rounded, color: AppColors.accentMint)
            : null,
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      ),
    );
  }
}

/// Makes [child] one button for taps and long presses, with one
/// screen-reader label.
class _HubButton extends StatelessWidget {
  const _HubButton({
    required this.label,
    required this.onTap,
    required this.onLongPress,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      onLongPress: onLongPress,
      onLongPressHint: onLongPress == null ? null : 'Options',
      excludeSemantics: true,
      child: Stack(
        children: [
          child,
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.card),
                onTap: onTap,
                onLongPress: onLongPress,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One game on the hub: icon, title, description and status; the whole
/// card is one button. A long press calls [onLongPress] when given.
class HubCard extends StatelessWidget {
  const HubCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.status,
    required this.onTap,
    this.onLongPress,
    this.mastery = MasteryTier.none,
    this.favorite = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final String status;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Mastery of the game, shown as a ring on the icon and in the status.
  final MasteryTier mastery;

  /// Starred by the player: a star shows by the title.
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    return _HubButton(
      label: _hubLabel(title, status, mastery, favorite: favorite),
      onTap: onTap,
      onLongPress: onLongPress,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _IconBadge(icon: icon, size: 56, mastery: mastery),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StarredTitle(
                    title,
                    style: AppText.title.copyWith(fontSize: 20),
                    favorite: favorite,
                  ),
                  const SizedBox(height: 2),
                  Text(description, style: AppText.caption),
                  const SizedBox(height: 8),
                  GlassPill(text: _withTier(status, mastery)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// One game as a slim row: small icon, title and status.
class HubCompactRow extends StatelessWidget {
  const HubCompactRow({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.onTap,
    this.onLongPress,
    this.mastery = MasteryTier.none,
    this.favorite = false,
  });

  final IconData icon;
  final String title;
  final String status;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Mastery of the game, shown as a ring on the icon and in the status.
  final MasteryTier mastery;

  /// Starred by the player: a star shows by the title.
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    return _HubButton(
      label: _hubLabel(title, status, mastery, favorite: favorite),
      onTap: onTap,
      onLongPress: onLongPress,
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _IconBadge(icon: icon, size: 40, mastery: mastery),
            const SizedBox(width: 14),
            Expanded(
              child: _StarredTitle(
                title,
                style: AppText.title.copyWith(fontSize: 18),
                favorite: favorite,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _withTier(status, mastery),
                style: AppText.caption,
                textAlign: TextAlign.end,
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// One game as a grid tile: icon, title and status.
class HubTile extends StatelessWidget {
  const HubTile({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.onTap,
    this.onLongPress,
    this.mastery = MasteryTier.none,
    this.favorite = false,
  });

  final IconData icon;
  final String title;
  final String status;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Mastery of the game, shown as a ring on the icon and in the status.
  final MasteryTier mastery;

  /// Starred by the player: a star shows by the title.
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    return _HubButton(
      label: _hubLabel(title, status, mastery, favorite: favorite),
      onTap: onTap,
      onLongPress: onLongPress,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        // Fill the column, so every tile is as wide as the others.
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _IconBadge(icon: icon, size: 56, mastery: mastery),
              const SizedBox(height: 12),
              // One line each, shrunk to fit, so every tile is as tall
              // as the others.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: _StarredTitle(
                  title,
                  style: AppText.title.copyWith(fontSize: 18),
                  favorite: favorite,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: GlassPill(text: _withTier(status, mastery)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A game title, after a star when the game is a favorite.
class _StarredTitle extends StatelessWidget {
  const _StarredTitle(
    this.title, {
    required this.style,
    required this.favorite,
    this.maxLines,
    this.textAlign,
  });

  final String title;
  final TextStyle style;
  final bool favorite;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (!favorite) {
      return Text(
        title,
        style: style,
        maxLines: maxLines,
        textAlign: textAlign,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(
                Icons.star_rounded,
                color: AppColors.accentMint,
                size: (style.fontSize ?? 18) * 0.9,
              ),
            ),
          ),
          TextSpan(text: title),
        ],
      ),
      style: style,
      maxLines: maxLines,
      textAlign: textAlign,
    );
  }
}

/// Screen-reader label of a hub game: 'Gate Drop, Level 3 · 3 ★', plus
/// ', Silver mastery' once the game has a mastery tier, and ', favorite'
/// when the player starred it.
String _hubLabel(
  String title,
  String status,
  MasteryTier mastery, {
  bool favorite = false,
}) {
  final tier = mastery == MasteryTier.none ? '' : ', ${mastery.title} mastery';
  return '$title, $status$tier${favorite ? ', favorite' : ''}';
}

/// Shortcut to the last played game's next level, at the top of the hub.
class HubContinueCard extends StatelessWidget {
  const HubContinueCard({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.onTap,
    this.mastery = MasteryTier.none,
  });

  final IconData icon;
  final String title;
  final String status;
  final VoidCallback onTap;
  final MasteryTier mastery;

  @override
  Widget build(BuildContext context) {
    return _HubButton(
      label: 'Continue $title, $status',
      onTap: onTap,
      onLongPress: null,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _IconBadge(icon: icon, size: 48, mastery: mastery),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Continue', style: AppText.caption),
                  Text(title, style: AppText.title.copyWith(fontSize: 20)),
                  Text(status, style: AppText.caption),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.play_circle_fill_rounded,
              color: AppColors.accentMint,
              size: 40,
            ),
          ],
        ),
      ),
    );
  }
}

/// The Daily 3 on the hub: today's three games with their levels, a
/// check for each one won today, and the streak of completed days.
class DailyThreeCard extends StatelessWidget {
  const DailyThreeCard({
    super.key,
    required this.picks,
    required this.done,
    required this.streak,
    required this.complete,
    required this.onOpen,
  });

  final List<DailyPick> picks;

  /// Picks won today.
  final Set<HubGame> done;

  /// Days in a row with all three won (0 after a missed day).
  final int streak;

  /// Whether all three are won today.
  final bool complete;
  final void Function(HubGame game) onOpen;

  @override
  Widget build(BuildContext context) {
    final streakText = streak == 0 ? 'No streak yet' : '$streak-day streak';
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: const Text('Daily 3', style: AppText.title),
              ),
              Semantics(
                label: 'Daily 3 streak: $streak',
                excludeSemantics: true,
                child: GlassPill(text: streakText),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            complete
                ? 'All three done. Come back tomorrow.'
                : 'Win these three levels today to keep your streak.',
            style: AppText.caption,
          ),
          const SizedBox(height: 4),
          for (final pick in picks)
            _DailyRow(
              pick: pick,
              done: done.contains(pick.game),
              onTap: () => onOpen(pick.game),
            ),
        ],
      ),
    );
  }
}

class _DailyRow extends StatelessWidget {
  const _DailyRow({
    required this.pick,
    required this.done,
    required this.onTap,
  });

  final DailyPick pick;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = pick.game.title;
    final level = 'Level ${pick.level}';
    return Semantics(
      button: true,
      label: '$title, $level, ${done ? 'done' : 'not done yet'}',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.tube),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  _IconBadge(icon: pick.game.icon, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppText.body.copyWith(
                            color: AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(level, style: AppText.caption),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: done ? AppColors.accentMint : AppColors.textMuted,
                    size: 28,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One hub filter choice: a glass pill, mint when selected.
class HubFilterChip extends StatelessWidget {
  const HubFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Filter: $label',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.accentMint : AppColors.glassStrong,
        shape: const StadiumBorder(
          side: BorderSide(color: AppColors.glassBorder),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: AppText.caption.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppColors.textOnAccent : AppColors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Status with the short tier name added, e.g. 'Level 9 · 20 ★ · Bronze'.
String _withTier(String status, MasteryTier mastery) =>
    mastery == MasteryTier.none ? status : '$status · ${mastery.title}';

class _IconBadge extends StatelessWidget {
  const _IconBadge({
    required this.icon,
    required this.size,
    this.mastery = MasteryTier.none,
  });

  final IconData icon;
  final double size;
  final MasteryTier mastery;

  @override
  Widget build(BuildContext context) =>
      MasteryBadge(icon: icon, size: size, tier: mastery);
}
