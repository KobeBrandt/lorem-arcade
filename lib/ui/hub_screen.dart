import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../arcade/arcade_catalog.dart';
import '../arcade/arcade_level_screen.dart';
import '../arcade/share_code.dart';
import '../arcade/duel_catalog.dart';
import '../game/game_feedback.dart';
import '../game/game_mode.dart';
import '../hub/hub_arrange.dart';
import '../hub/hub_game.dart';
import '../hub/hub_secrets.dart';
import '../hub/hub_surprise.dart';
import '../mastery.dart';
import '../progress.dart';
import '../settings.dart';
import 'achievements_screen.dart';
import 'app_theme.dart';
import 'game_screen.dart';
import 'glass_page.dart';
import 'home_screen.dart';
import 'mastery_badge.dart';
import 'play_code_dialog.dart';
import 'arcade_mode_screen.dart';
import 'settings_screen.dart';
import 'star_road_screen.dart';
import 'stats_screen.dart';
import 'themes_screen.dart';

/// First screen: one card per game. Color Flow, the games with an
/// endless run and the real-time games (which have Zen) open their mode
/// lists; the other games open their next level. Stars from every
/// game add up and unlock themes for all of them.
///
/// The player picks a view (list, grid, compact list) and a sort (custom
/// order, recently played), filters by kind, stars favorites (shown
/// first), moves games and hides them. Hiding every game unlocks Moo
/// Munch; tapping the star pill quickly 7 times unlocks Star Stitch.
///
/// "Surprise me" next to the search field opens a random shown game,
/// see [pickSurprise].
///
/// Above the games: a Continue card for the last played game.
class HubScreen extends StatefulWidget {
  const HubScreen({
    super.key,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
    this.startGame,
  });

  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  /// Game to open right after the first frame, or null for just the hub.
  final HubGame? startGame;

  @override
  State<HubScreen> createState() => _HubScreenState();
}

/// How long an "Undo" snackbar stays before it closes on its own.
const _undoDuration = Duration(seconds: 4);

/// How long the "Surprise me" button spins before the game opens.
const _surpriseSpin = Duration(milliseconds: 350);

class _HubScreenState extends State<HubScreen> {
  Progress get _progress => widget.progress;
  Settings get _settings => widget.settings;

  /// Text in the search field; only games whose title contains it show.
  final TextEditingController _search = TextEditingController();

  /// What to search for; nothing while "Just some games" hides the field.
  String get _query => _settings.justSomeActive ? '' : _search.text;

  /// Quick taps in a row on the star pill, which find Star Stitch.
  int _starTaps = 0;

  /// Runs while the star pill waits for a next quick tap; when it ends,
  /// the star road opens.
  Timer? _starTapWait;

  /// True while "Surprise me" spins, so a second press opens nothing.
  bool _surprising = false;

  /// The game "Surprise me" opened last, so it does not pick it again.
  HubGame? _lastSurprise;

  /// Turns of the "Surprise me" button; each press adds one.
  double _surpriseTurns = 0;

  final Random _random = Random();

  /// Grid widths (logical pixels) from which the grid shows 3 and 4
  /// columns.
  static const double mediumGrid = 480;
  static const double wideGrid = 720;

  @override
  void initState() {
    super.initState();
    final game = widget.startGame;
    if (game == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_onTop) unawaited(_open(game));
    });
  }

  @override
  void dispose() {
    _starTapWait?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// False while another screen lies over the hub. A delayed open checks
  /// it, so two screens never open at once.
  bool get _onTop => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<T?> _push<T>(WidgetBuilder builder) async {
    _starTapWait?.cancel();
    final result = await Navigator.of(context)
        .push(MaterialPageRoute<T>(builder: builder));
    // Progress or settings may have changed on the other screen.
    if (mounted) setState(() {});
    return result;
  }

  Future<void> _open(HubGame game) async {
    if (!_onTop) return;
    unawaited(_progress.markPlayed(game.id, DateTime.now()));
    final arcade = game.arcade;
    if (arcade == null) {
      await _push(
        (_) => HomeScreen(
          progress: _progress,
          settings: _settings,
          sounds: widget.sounds,
        ),
      );
    } else if (arcade.hasModes || arcade.hasDuel) {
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

  Future<void> _openSettings() =>
      _push((_) => SettingsScreen(settings: _settings));

  /// Games in the player's own order: not hidden, and the secret games
  /// only once they are unlocked.
  List<HubGame> get _unhidden => [
    for (final game in _settings.gameOrder)
      if (!_settings.isHidden(game) && hubGameUnlocked(game, _progress)) game,
  ];

  /// The games the hub shows in the player's own order: [_unhidden],
  /// narrowed to the picked games while "Just some games" is on.
  List<HubGame> get _customShown => [
    for (final game in _unhidden)
      if (_settings.inJustSome(game)) game,
  ];

  /// Games as the hub shows them: the selected sort and filter, with
  /// favorites first.
  List<HubGame> get _shown => arrangeHub(
    _sorted,
    favorites: _settings.favorites,
    filter: _filter,
    query: _query,
  );

  /// Games of [filter] (every kind for null), for the count on its chip.
  int _countOf(HubCategory? filter) =>
      arrangeHub(_customShown, filter: filter).length;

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
              ? context.l10n.listEmpty
              : context.l10n.offYourList(game.title),
        ),
        persist: false,
        duration: _undoDuration,
        action: SnackBarAction(
          label: context.l10n.undo,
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
    if (_unhidden.every((g) => g.isSecret) && !_progress.mooMunchUnlocked) {
      // Every game is hidden: the cow wanders in, and stays.
      await _progress.unlockMooMunch();
      if (!mounted) return;
      setState(() {});
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.cowWanderedIn)),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(context.l10n.gameHidden(game.title)),
        persist: false,
        duration: _undoDuration,
        action: SnackBarAction(
          label: context.l10n.undo,
          onPressed: () => _settings.setHidden(game, false),
        ),
      ),
    );
  }

  /// Opens a random game the hub shows, see [pickSurprise], after a
  /// short spin of the button (none when animations are off).
  Future<void> _surprise() async {
    if (_surprising) return;
    final game = pickSurprise(
      _shown,
      lastPlayed: (g) => _progress.lastPlayed(g.id),
      now: DateTime.now(),
      random: _random,
      previous: _lastSurprise,
    );
    if (game == null) return;
    _lastSurprise = game;
    _surprising = true;
    setState(() => _surpriseTurns += 1);
    if (!MediaQuery.disableAnimationsOf(context)) {
      await Future<void>.delayed(_surpriseSpin);
    }
    _surprising = false;
    if (_onTop) await _open(game);
  }

  /// The "Surprise me" button: it spins once on every press.
  Widget _surpriseButton() => AnimatedRotation(
    turns: _surpriseTurns,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _surpriseSpin,
    curve: Curves.easeOutCubic,
    child: RoundIconButton(
      icon: Icons.shuffle_rounded,
      tooltip: context.l10n.surpriseMe,
      onPressed: _surprise,
    ),
  );

  void _openStarRoad() => _push((_) => StarRoadScreen(progress: _progress));

  /// A tap on the star pill opens the star road. Until Star Stitch is
  /// found, it waits [secretTapGap] for a next tap first: the
  /// [secretTaps]th quick tap in a row finds the secret game instead.
  void _tapStars() {
    if (_progress.starStitchUnlocked) return _openStarRoad();
    final quick = _starTapWait?.isActive ?? false;
    _starTapWait?.cancel();
    _starTaps = quick ? _starTaps + 1 : 1;
    if (_starTaps >= secretTaps) {
      _starTaps = 0;
      unawaited(_findStarStitch());
      return;
    }
    _starTapWait = Timer(secretTapGap, () {
      if (_onTop) _openStarRoad();
    });
  }

  /// Unlocks Star Stitch for good, with a small reveal.
  Future<void> _findStarStitch() async {
    await _progress.unlockStarStitch();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.starsLinedUp)));
  }

  String _status(HubGame game) {
    final p = _progress;
    final arcade = game.arcade;
    if (arcade == null) {
      return context.l10n.levelNumber(p.level(GameMode.levels));
    }
    final stars = p.gameStars(arcade.id);
    final level = context.l10n.levelNumber(p.gameLevel(arcade.id));
    return stars == 0 ? level : '$level · $stars ★';
  }

  String _description(HubGame game) => switch (game.arcade) {
    final arcade? => context.l10n.arcadeAbout(arcade),
    null => context.l10n.colorFlowAbout(GameMode.values.length),
  };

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
    final onlyCustom = context.l10n.onlyCustomOrder;
    final action = await showModalBottomSheet<_GameAction>(
      context: context,
      backgroundColor: AppColors.bgMid,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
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
                icon: favorite
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                title: favorite
                    ? context.l10n.favoriteRemove
                    : context.l10n.favoriteAdd,
                subtitle: favorite ? null : context.l10n.favoritesFirst,
                onTap: () => Navigator.of(context).pop(_GameAction.favorite),
              ),
              _SheetTile(
                icon: Icons.arrow_upward_rounded,
                title: context.l10n.moveUp,
                subtitle: custom ? null : onlyCustom,
                enabled: custom && above != null,
                onTap: () => Navigator.of(context).pop(_GameAction.up),
              ),
              _SheetTile(
                icon: Icons.arrow_downward_rounded,
                title: context.l10n.moveDown,
                subtitle: custom ? null : onlyCustom,
                enabled: custom && below != null,
                onTap: () => Navigator.of(context).pop(_GameAction.down),
              ),
              if (_settings.justSomeActive)
                _SheetTile(
                  icon: Icons.remove_circle_outline,
                  title: context.l10n.removeFromMine,
                  subtitle: context.l10n.removeFromMineAbout,
                  onTap: () => Navigator.of(context).pop(_GameAction.unpick),
                )
              else
                _SheetTile(
                  icon: Icons.visibility_off_outlined,
                  title: context.l10n.hideGame,
                  subtitle: context.l10n.showInSettings,
                  onTap: () => Navigator.of(context).pop(_GameAction.hide),
                ),
              const SizedBox(height: 8),
            ],
          ),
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
    final action = await showModalBottomSheet<_ViewAction>(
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
                _SheetHeader(context.l10n.viewLabel),
                for (final view in HubView.values)
                  _SheetTile(
                    icon: view.icon,
                    title: context.l10n.hubViewTitle(view),
                    selected: _settings.hubView == view,
                    onTap: () => _settings.setHubView(view),
                  ),
                _SheetHeader(context.l10n.sortLabel),
                for (final sort in HubSort.values)
                  _SheetTile(
                    icon: sort == HubSort.custom
                        ? Icons.drag_indicator_rounded
                        : Icons.history_rounded,
                    title: context.l10n.hubSortTitle(sort),
                    selected: _settings.hubSort == sort,
                    onTap: () => _settings.setHubSort(sort),
                  ),
                const Divider(color: AppColors.glassBorder, height: 24),
                _SheetTile(
                  icon: Icons.swap_vert_rounded,
                  title: context.l10n.reorderGames,
                  subtitle: context.l10n.reorderGamesAbout,
                  onTap: () => Navigator.of(context).pop(_ViewAction.reorder),
                ),
                _SheetTile(
                  icon: Icons.tag_rounded,
                  title: context.l10n.playCode,
                  subtitle: context.l10n.playCodeAbout,
                  onTap: () => Navigator.of(context).pop(_ViewAction.playCode),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _ViewAction.reorder:
        await _showReorderSheet();
      case _ViewAction.playCode:
        await _playCode();
      case null:
        break;
    }
  }

  /// Asks for a level code and plays exactly that level or run. A shared
  /// level is a one-off; codes for hidden games work too.
  Future<void> _playCode() async {
    final code = await showDialog<ShareCode>(
      context: context,
      barrierColor: AppColors.bgDeep.withValues(alpha: 0.6),
      builder: (context) => PlayCodeDialog(
        lockedSecrets: {
          if (!_progress.mooMunchUnlocked) ArcadeGame.mooMunch,
          if (!_progress.starStitchUnlocked) ArcadeGame.starStitch,
        },
      ),
    );
    if (code == null || !mounted) return;
    await _push(
      (_) => ArcadeLevelScreen(
        game: code.game,
        progress: _progress,
        settings: _settings,
        sounds: widget.sounds,
        endless: code.isRun,
        sharedLevel: code.level,
        runSeed: code.runSeed,
      ),
    );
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
                      child: Text(
                        context.l10n.reorderGames,
                        style: AppText.title,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      context.l10n.dragHandle,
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
                        unawaited(_settings.reorderShown(next));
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
                              child: Padding(
                                padding: EdgeInsets.all(12),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: AppColors.textMuted,
                                  semanticLabel: context.l10n.dragToMove,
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
                      label: context.l10n.done,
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

  /// Shown instead of the filters while "Just some games" is on: how many
  /// games are picked, a way to change them and a way back to all games.
  Widget _justSomeBar() {
    final count = _customShown.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        // The buttons wrap under the text on narrow phones with large text.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.l10n.justYourGames(count), style: AppText.body),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (count > 0) _surpriseButton(),
                TextButton(
                  onPressed: _openSettings,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accentMint,
                    minimumSize: const Size(64, 48),
                  ),
                  child: Text(
                    context.l10n.edit,
                    semanticsLabel: context.l10n.editGames,
                  ),
                ),
                TextButton(
                  onPressed: () => _settings.setJustSome(false),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accentMint,
                    minimumSize: const Size(64, 48),
                  ),
                  child: Text(
                    context.l10n.showAll,
                    semanticsLabel: context.l10n.showAllGames,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// One row of filter chips that scrolls sideways when it does not fit,
  /// so the games start right under it.
  Widget _filterChips() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, filter) in [null, ...HubCategory.values].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            HubFilterChip(
              label: filter == null
                  ? context.l10n.all
                  : context.l10n.categoryTitle(filter),
              count: _countOf(filter),
              selected: _settings.hubFilter == filter,
              onTap: () => _settings.setHubFilter(filter),
            ),
          ],
        ],
      ),
    ),
  );

  /// Finds a game by its title, with "Surprise me" next to it.
  Widget _searchRow() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(child: _searchField()),
        if (_shown.isNotEmpty) ...[const SizedBox(width: 8), _surpriseButton()],
      ],
    ),
  );

  /// Finds a game by its title.
  Widget _searchField() => TextField(
    controller: _search,
    onChanged: (_) => setState(() {}),
    style: AppText.body.copyWith(color: AppColors.text),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: context.l10n.findGame,
      hintStyle: AppText.body,
      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
      suffixIcon: _query.isEmpty
          ? null
          : IconButton(
              icon: const Icon(Icons.close_rounded),
              color: AppColors.textMuted,
              tooltip: context.l10n.clearSearch,
              onPressed: () => setState(_search.clear),
            ),
      filled: true,
      fillColor: AppColors.glassFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        borderSide: const BorderSide(color: AppColors.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        borderSide: const BorderSide(color: AppColors.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        borderSide: const BorderSide(color: AppColors.accentMint),
      ),
    ),
  );

  /// Shown when the search matches no game.
  Widget _noMatch() => GlassCard(
    child: Column(
      children: [
        Text(
          context.l10n.noGameCalled(_query.trim()),
          style: AppText.title,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        AccentButton(
          label: context.l10n.clearSearch,
          onPressed: () => setState(_search.clear),
        ),
      ],
    ),
  );

  List<Widget> _games(double width) {
    final games = _shown;
    final filter = _filter;
    if (games.isEmpty && _query.trim().isNotEmpty) return [_noMatch()];
    if (games.isEmpty && filter != null && _customShown.isNotEmpty) {
      return [
        GlassCard(
          child: Column(
            children: [
              Text(
                context.l10n.noFilterGames(
                  context.l10n.categoryTitle(filter).toLowerCase(),
                ),
                style: AppText.title,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.pickOtherFilter,
                style: AppText.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AccentButton(
                label: context.l10n.showAllGames,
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
              Text(
                context.l10n.allHidden,
                style: AppText.title,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.showThemInSettings,
                style: AppText.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AccentButton(
                label: context.l10n.openSettings,
                onPressed: _openSettings,
              ),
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
    final columns = width >= wideGrid
        ? 4
        : width >= mediumGrid
        ? 3
        : 2;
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
                  // The game cards never overlap, so they share one blur.
                  return BackdropGroup(
                    child: ListView(
                      padding: padding,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            RoundIconButton(
                              icon: Icons.tune_rounded,
                              tooltip: context.l10n.viewAndOrder,
                              onPressed: _showViewMenu,
                            ),
                            const SizedBox(width: 8),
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
                              tooltip: context.l10n.settings,
                              onPressed: _openSettings,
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
                                    'Lorem Arcade',
                                    style: AppText.display,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              StarCountPill(
                                stars: _progress.totalStars,
                                onTap: _tapStars,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(8, 4, 8, 24),
                          child: Text(
                            context.l10n.hubAbout,
                            style: AppText.body,
                          ),
                        ),
                        if (_settings.justSomeActive)
                          _justSomeBar()
                        else if (_customShown.isNotEmpty) ...[
                          _searchRow(),
                          _filterChips(),
                        ],
                        ..._games(constraints.maxWidth - padding.horizontal),
                      ],
                    ),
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

enum _ViewAction { reorder, playCode }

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
    this.hint,
  });

  final String label;

  /// What the button leads to, said after the label.
  final String? hint;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      onTap: onTap,
      onLongPress: onLongPress,
      onLongPressHint: onLongPress == null ? null : context.l10n.options,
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
      label: _hubLabel(
        context.l10n,
        title,
        status,
        mastery,
        favorite: favorite,
      ),
      hint: description,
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
                  GlassPill(text: _withTier(context.l10n, status, mastery)),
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
      label: _hubLabel(
        context.l10n,
        title,
        status,
        mastery,
        favorite: favorite,
      ),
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
                _withTier(context.l10n, status, mastery),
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
      label: _hubLabel(
        context.l10n,
        title,
        status,
        mastery,
        favorite: favorite,
      ),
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
                child: GlassPill(
                  text: _withTier(context.l10n, status, mastery),
                ),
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
/// ', Silver mastery' once the game has a mastery tier, and ', ${l10n.favoriteWord}'
/// when the player starred it.
String _hubLabel(
  AppLocalizations l10n,
  String title,
  String status,
  MasteryTier mastery, {
  bool favorite = false,
}) {
  final tier = mastery == MasteryTier.none
      ? ''
      : l10n.masterySuffix(l10n.tierTitle(mastery));
  return '$title, $status$tier${favorite ? ', ${l10n.favoriteWord}' : ''}';
}

/// One hub filter choice: a glass pill, mint when selected.
class HubFilterChip extends StatelessWidget {
  const HubFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;

  /// Games under this filter, shown after the label.
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: count == null
          ? context.l10n.filterIs(label)
          : context.l10n.filterWithCount(label, count!),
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
                  count == null ? label : '$label  $count',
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
String _withTier(AppLocalizations l10n, String status, MasteryTier mastery) =>
    mastery == MasteryTier.none
    ? status
    : '$status · ${l10n.tierTitle(mastery)}';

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
