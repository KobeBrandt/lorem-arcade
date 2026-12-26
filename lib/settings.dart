import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio/music_track.dart';
import 'audio/sound_pack.dart';
import 'celebration.dart';
import 'game/game_feedback.dart';
import 'hub/hub_game.dart';
import 'safe_prefs.dart';
import 'ui/app_theme.dart';

/// Block color themes, unlocked with stars.
enum BlockTheme {
  standard(0, AppColors.blocks),
  neon(30, [
    Color(0xFFFF2E9A), // hot pink
    Color(0xFFF5FF3B), // electric yellow
    Color(0xFF2EC5FF), // cyan
    Color(0xFF39FF88), // neon green
    Color(0xFFFF8A1F), // neon orange
    Color(0xFFA35CFF), // violet
  ]),
  pastel(75, [
    Color(0xFFFFB3D1), // rose
    Color(0xFFFFEBA3), // butter
    Color(0xFFA8D1FF), // sky
    Color(0xFFB5F0D3), // mint
    Color(0xFFFFB98A), // peach
    Color(0xFFD6C4FF), // lilac
  ]),
  mono(150, [
    Color(0xFFFAFAFA),
    Color(0xFFD4D4D4),
    Color(0xFFADADAD),
    Color(0xFF878787),
    Color(0xFF666666),
    Color(0xFF4A4A4A),
  ]),
  sunset(225, [
    Color(0xFFFF5E5B), // coral red
    Color(0xFFFFA62B), // amber
    Color(0xFFFFE66D), // sun yellow
    Color(0xFFF06FC4), // dusk pink
    Color(0xFFA77BFF), // violet
    Color(0xFF5CC8FF), // evening sky
  ]),
  ocean(300, [
    Color(0xFF00C2FF), // lagoon
    Color(0xFF4D6BFF), // deep blue
    Color(0xFF2EE6C5), // aqua
    Color(0xFFC2F3FF), // foam
    Color(0xFFFF7A8A), // coral
    Color(0xFFFFD07A), // sand
  ]),
  forest(400, [
    Color(0xFFA8E05F), // leaf
    Color(0xFF2FBF71), // emerald
    Color(0xFFF2C14E), // ochre
    Color(0xFFE07A4F), // clay
    Color(0xFF4FC3C9), // stream
    Color(0xFFE05A8A), // berry
  ]),
  candy(525, [
    Color(0xFFFF7EC7), // bubblegum
    Color(0xFF7FF0FF), // ice
    Color(0xFFFFF07A), // lemon
    Color(0xFFB8FF7A), // apple
    Color(0xFFC79BFF), // grape
    Color(0xFFFFAE5C), // orange cream
  ]),
  gold(700, [
    Color(0xFFFFD54A), // gold
    Color(0xFFC8CCD8), // silver
    Color(0xFFD9894A), // bronze
    Color(0xFFF0567A), // ruby
    Color(0xFF3FD19A), // emerald
    Color(0xFF5A8CFF), // sapphire
  ]),
  midnight(900, [
    Color(0xFFFFF2B3), // moon
    Color(0xFF9FE4FF), // ice
    Color(0xFF7880FF), // indigo
    Color(0xFFE08CFF), // orchid
    Color(0xFF3FD3C0), // teal
    Color(0xFFFF8FB0), // rose
  ]);

  const BlockTheme(this.cost, this.palette);

  /// Total stars needed to unlock.
  final int cost;
  final List<Color> palette;

  BlockStyle get style => BlockStyle(palette: palette);

  bool unlockedWith(int stars) => stars >= cost;
}

/// App backgrounds (behind the hub, menus and games), unlocked with stars.
/// Costs sit between the [BlockTheme] costs.
enum BackgroundTheme {
  standard(0),
  aurora(50),
  starfield(110),
  deepSea(260),
  ember(450),
  grid(600);

  const BackgroundTheme(this.cost);

  /// Total stars needed to unlock.
  final int cost;

  bool unlockedWith(int stars) => stars >= cost;
}

/// Lowest cost above [stars] on the Themes screen (block themes,
/// backgrounds, celebrations and sound packs), or null when everything is unlocked.
int? nextUnlockCost(int stars) {
  final costs = [
    for (final t in BlockTheme.values) t.cost,
    for (final b in BackgroundTheme.values) b.cost,
    for (final c in Celebration.values) c.cost,
    for (final p in SoundPack.values) p.cost,
  ].where((c) => c > stars);
  return costs.isEmpty ? null : costs.reduce((a, b) => a < b ? a : b);
}

/// Okabe-Ito colors (without black), told apart with every common kind
/// of color blindness. Shapes are always on.
const BlockStyle colorBlindStyle = BlockStyle(
  palette: [
    Color(0xFFD55E00), // vermillion
    Color(0xFFF0E442), // yellow
    Color(0xFF56B4E9), // sky blue
    Color(0xFF009E73), // bluish green
    Color(0xFFE69F00), // orange
    Color(0xFFCC79A7), // reddish purple
  ],
  showShapes: true,
);

/// Whether the app tones down motion: screen shake, win celebrations,
/// moving backgrounds and big squashes.
enum MotionSetting {
  /// Follows the phone's "remove animations" setting.
  system,

  /// Always reduces motion.
  reduce,

  /// Never reduces motion, whatever the phone says.
  full,
}

/// The language of the app.
enum AppLanguage {
  /// The language of the phone, or English when the app does not have it.
  system(null),
  english('English'),
  dutch('Nederlands');

  const AppLanguage(this.ownName);

  /// The name in the language itself, so everyone finds their own back.
  final String? ownName;
}

/// How fast the real-time games run. Everything is earned the same at
/// every speed.
enum GameSpeed {
  full(1),
  relaxed(0.75),
  slow(0.5);

  const GameSpeed(this.pace);

  /// Share of the full speed.
  final double pace;
}

/// Saved player settings. Listeners hear every change.
class Settings extends ChangeNotifier {
  Settings(SharedPreferences prefs) : _prefs = SafePrefs.of(prefs);

  final SafePrefs _prefs;

  /// The saved values, for the backup section.
  SharedPreferences get prefs => _prefs;

  /// Tells listeners that saved values changed all at once (a restored
  /// backup).
  void reload() => notifyListeners();

  static const String _hapticsKey = 'setting_haptics';
  static const String _soundKey = 'setting_sound';
  static const String _colorBlindKey = 'setting_color_blind';
  static const String _themeKey = 'setting_theme';

  bool get haptics => _prefs.getBool(_hapticsKey) ?? true;
  bool get sound => _prefs.getBool(_soundKey) ?? true;
  bool get colorBlind => _prefs.getBool(_colorBlindKey) ?? false;

  Future<void> setHaptics(bool value) => _setBool(_hapticsKey, value);
  Future<void> setSound(bool value) => _setBool(_soundKey, value);
  Future<void> setColorBlind(bool value) => _setBool(_colorBlindKey, value);

  static const String _motionKey = 'setting_motion';
  static const String _leftHandedKey = 'setting_left_handed';

  /// The player's motion choice (System when nothing or something unknown
  /// is saved).
  MotionSetting get motion => MotionSetting.values.firstWhere(
    (m) => m.name == _prefs.getString(_motionKey),
    orElse: () => MotionSetting.system,
  );

  Future<void> setMotion(MotionSetting value) async {
    await _prefs.setString(_motionKey, value.name);
    notifyListeners();
  }

  static const String _languageKey = 'setting_language';

  /// The language (that of the phone when nothing or something unknown is
  /// saved).
  AppLanguage get language => AppLanguage.values.firstWhere(
    (l) => l.name == _prefs.getString(_languageKey),
    orElse: () => AppLanguage.system,
  );

  Future<void> setLanguage(AppLanguage value) async {
    await _prefs.setString(_languageKey, value.name);
    notifyListeners();
  }

  static const String _gameSpeedKey = 'setting_game_speed';

  /// The speed of the real-time games (Full when nothing or something
  /// unknown is saved).
  GameSpeed get gameSpeed => GameSpeed.values.firstWhere(
    (s) => s.name == _prefs.getString(_gameSpeedKey),
    orElse: () => GameSpeed.full,
  );

  Future<void> setGameSpeed(GameSpeed value) async {
    await _prefs.setString(_gameSpeedKey, value.name);
    notifyListeners();
  }

  static const String _soundVolumeKey = 'setting_sound_volume';

  /// Volume of the sound effects until the player changes it.
  static const double defaultSoundVolume = 1;

  /// Volume of the sound effects, 0..1.
  double get soundVolume =>
      (_prefs.getDouble(_soundVolumeKey) ?? defaultSoundVolume).clamp(0, 1);

  Future<void> setSoundVolume(double value) async {
    await _prefs.setDouble(_soundVolumeKey, value.clamp(0, 1));
    notifyListeners();
  }

  /// Whether to reduce motion, given whether the phone asks for it
  /// ([system], from MediaQuery.disableAnimationsOf).
  bool reduceMotion({required bool system}) => switch (motion) {
    MotionSetting.system => system,
    MotionSetting.reduce => true,
    MotionSetting.full => false,
  };

  /// Whether game control rows put the main action on the left.
  bool get leftHanded => _prefs.getBool(_leftHandedKey) ?? false;

  Future<void> setLeftHanded(bool value) => _setBool(_leftHandedKey, value);

  Future<void> _setBool(String key, bool value) async {
    await _prefs.setBool(key, value);
    notifyListeners();
  }

  /// The selected theme (Default when nothing or something unknown is saved).
  BlockTheme get theme {
    final name = _prefs.getString(_themeKey);
    return BlockTheme.values.firstWhere(
      (t) => t.name == name,
      orElse: () => BlockTheme.standard,
    );
  }

  /// Selects [theme] when [stars] unlock it. Returns whether it did.
  Future<bool> selectTheme(BlockTheme theme, int stars) async {
    if (!theme.unlockedWith(stars)) return false;
    await _prefs.setString(_themeKey, theme.name);
    notifyListeners();
    return true;
  }

  /// What the game draws blocks with: the color-blind palette while it
  /// is on, else the selected theme (Default if it is no longer unlocked).
  BlockStyle blockStyle(int stars) {
    if (colorBlind) return colorBlindStyle;
    final selected = theme;
    return selected.unlockedWith(stars)
        ? selected.style
        : BlockTheme.standard.style;
  }

  static const String _backgroundKey = 'setting_background';

  /// The selected background (Glow when nothing or something unknown is
  /// saved).
  BackgroundTheme get backgroundTheme {
    final name = _prefs.getString(_backgroundKey);
    return BackgroundTheme.values.firstWhere(
      (b) => b.name == name,
      orElse: () => BackgroundTheme.standard,
    );
  }

  /// Selects [background] when [stars] unlock it. Returns whether it did.
  Future<bool> selectBackground(BackgroundTheme background, int stars) async {
    if (!background.unlockedWith(stars)) return false;
    await _prefs.setString(_backgroundKey, background.name);
    notifyListeners();
    return true;
  }

  /// The background to draw: the selected one, or Glow when it is no
  /// longer unlocked.
  BackgroundTheme background(int stars) {
    final selected = backgroundTheme;
    return selected.unlockedWith(stars) ? selected : BackgroundTheme.standard;
  }

  // Hub layout: hidden games, custom order, view and sort.

  static const String _hiddenKey = 'hub_hidden';
  static const String _orderKey = 'hub_order';
  static const String _viewKey = 'hub_view';
  static const String _sortKey = 'hub_sort';

  /// Games the player hid from the hub, in hub order.
  List<HubGame> get hiddenGames {
    final hidden = (_prefs.getStringList(_hiddenKey) ?? const []).toSet();
    return [
      for (final game in gameOrder)
        if (hidden.contains(game.id)) game,
    ];
  }

  bool isHidden(HubGame game) =>
      (_prefs.getStringList(_hiddenKey) ?? const []).contains(game.id);

  Future<void> setHidden(HubGame game, bool hidden) async {
    final ids = {...?_prefs.getStringList(_hiddenKey)};
    final changed = hidden ? ids.add(game.id) : ids.remove(game.id);
    if (!changed) return;
    await _prefs.setStringList(_hiddenKey, ids.toList());
    notifyListeners();
  }

  /// Every game in the player's own order. Unknown saved names are
  /// skipped and games missing from the saved order follow in enum order.
  List<HubGame> get gameOrder {
    final order = <HubGame>[];
    for (final id in _prefs.getStringList(_orderKey) ?? const <String>[]) {
      final game = HubGame.byId(id);
      if (game != null && !order.contains(game)) order.add(game);
    }
    for (final game in HubGame.values) {
      if (!order.contains(game)) order.add(game);
    }
    return order;
  }

  Future<void> setGameOrder(List<HubGame> order) async {
    await _prefs.setStringList(_orderKey, [for (final g in order) g.id]);
    notifyListeners();
  }

  /// Puts [shown] (the games the hub shows, in their new order) in the
  /// custom order. Games not in [shown] keep their places.
  Future<void> reorderShown(List<HubGame> shown) {
    final queue = [...shown];
    final order = [
      for (final game in gameOrder)
        shown.contains(game) ? queue.removeAt(0) : game,
    ];
    return setGameOrder(order);
  }

  /// Swaps [game] with its neighbour in [shown]: one place up when [up],
  /// else one place down. Does nothing at the edge.
  Future<void> moveShown(
    List<HubGame> shown,
    HubGame game, {
    required bool up,
  }) {
    final from = shown.indexOf(game);
    final to = up ? from - 1 : from + 1;
    if (from < 0 || to < 0 || to >= shown.length) return Future.value();
    final next = [...shown];
    next[from] = next[to];
    next[to] = game;
    return reorderShown(next);
  }

  HubView get hubView => HubView.values.firstWhere(
    (v) => v.name == _prefs.getString(_viewKey),
    orElse: () => HubView.list,
  );

  Future<void> setHubView(HubView view) async {
    await _prefs.setString(_viewKey, view.name);
    notifyListeners();
  }

  HubSort get hubSort => HubSort.values.firstWhere(
    (s) => s.name == _prefs.getString(_sortKey),
    orElse: () => HubSort.custom,
  );

  Future<void> setHubSort(HubSort sort) async {
    await _prefs.setString(_sortKey, sort.name);
    notifyListeners();
  }

  // Win celebrations and sound packs, unlocked with stars.

  static const String _celebrationKey = 'setting_celebration';
  static const String _soundPackKey = 'setting_sound_pack';

  /// The selected celebration (Default when nothing or something unknown
  /// is saved).
  Celebration get celebration => Celebration.values.firstWhere(
    (c) => c.name == _prefs.getString(_celebrationKey),
    orElse: () => Celebration.standard,
  );

  /// Selects [celebration] when [stars] unlock it. Returns whether it did.
  Future<bool> selectCelebration(Celebration celebration, int stars) async {
    if (!celebration.unlockedWith(stars)) return false;
    await _prefs.setString(_celebrationKey, celebration.name);
    notifyListeners();
    return true;
  }

  /// What plays on a win: the selected celebration, or Default when it is
  /// no longer unlocked.
  Celebration celebrationFor(int stars) {
    final selected = celebration;
    return selected.unlockedWith(stars) ? selected : Celebration.standard;
  }

  /// The selected sound pack (Classic when nothing or something unknown
  /// is saved).
  SoundPack get soundPack => SoundPack.values.firstWhere(
    (p) => p.name == _prefs.getString(_soundPackKey),
    orElse: () => SoundPack.classic,
  );

  /// Selects [pack] when [stars] unlock it. Returns whether it did.
  Future<bool> selectSoundPack(SoundPack pack, int stars) async {
    if (!pack.unlockedWith(stars)) return false;
    await _prefs.setString(_soundPackKey, pack.name);
    notifyListeners();
    return true;
  }

  /// What the game plays: the selected pack, or Classic when it is no
  /// longer unlocked.
  SoundPack soundPackFor(int stars) {
    final selected = soundPack;
    return selected.unlockedWith(stars) ? selected : SoundPack.classic;
  }

  // Background music: off by default, tracks unlocked with stars.

  static const String _musicKey = 'setting_music';
  static const String _musicVolumeKey = 'setting_music_volume';

  /// Music volume until the player changes it.
  static const double defaultMusicVolume = 0.5;

  /// The selected music track, or null when music is off (nothing or
  /// something unknown saved).
  MusicTrack? get music {
    final name = _prefs.getString(_musicKey);
    for (final track in MusicTrack.values) {
      if (track.name == name) return track;
    }
    return null;
  }

  /// Selects [track], or turns music off when it is null. A track is only
  /// selected when [stars] unlock it. Returns whether it did.
  Future<bool> selectMusic(MusicTrack? track, int stars) async {
    if (track == null) {
      await _prefs.remove(_musicKey);
    } else {
      if (!track.unlockedWith(stars)) return false;
      await _prefs.setString(_musicKey, track.name);
    }
    notifyListeners();
    return true;
  }

  /// What plays: null when music is off, else the selected track, or the
  /// free track when the selected one is no longer unlocked.
  MusicTrack? musicFor(int stars) {
    final selected = music;
    if (selected == null) return null;
    return selected.unlockedWith(stars) ? selected : MusicTrack.values.first;
  }

  /// Music volume, 0..1.
  double get musicVolume =>
      (_prefs.getDouble(_musicVolumeKey) ?? defaultMusicVolume).clamp(0, 1);

  Future<void> setMusicVolume(double value) async {
    await _prefs.setDouble(_musicVolumeKey, value.clamp(0, 1).toDouble());
    notifyListeners();
  }

  // Hub favorites and the kind filter.

  static const String _favoritesKey = 'hub_favorites';
  static const String _filterKey = 'hub_filter';

  /// Games the player starred; the hub shows them first.
  Set<HubGame> get favorites => {
    for (final id in _prefs.getStringList(_favoritesKey) ?? const <String>[])
      ?HubGame.byId(id),
  };

  bool isFavorite(HubGame game) =>
      (_prefs.getStringList(_favoritesKey) ?? const []).contains(game.id);

  Future<void> setFavorite(HubGame game, bool favorite) async {
    final ids = {...?_prefs.getStringList(_favoritesKey)};
    final changed = favorite ? ids.add(game.id) : ids.remove(game.id);
    if (!changed) return;
    await _prefs.setStringList(_favoritesKey, ids.toList());
    notifyListeners();
  }

  /// The kind of game the hub shows, or null for every kind.
  HubCategory? get hubFilter {
    final name = _prefs.getString(_filterKey);
    for (final category in HubCategory.values) {
      if (category.name == name) return category;
    }
    return null;
  }

  Future<void> setHubFilter(HubCategory? filter) async {
    if (filter == null) {
      await _prefs.remove(_filterKey);
    } else {
      await _prefs.setString(_filterKey, filter.name);
    }
    notifyListeners();
  }

  // Just some games: the hub shows only the games the player picked.

  static const String _justSomeKey = 'hub_just_some';
  static const String _pickedKey = 'hub_picked';

  /// Whether the player turned on "Just some games".
  bool get justSome => _prefs.getBool(_justSomeKey) ?? false;

  /// The games picked for "Just some games", in hub order.
  List<HubGame> get pickedGames {
    final ids = (_prefs.getStringList(_pickedKey) ?? const []).toSet();
    return [
      for (final game in gameOrder)
        if (ids.contains(game.id)) game,
    ];
  }

  bool isPicked(HubGame game) =>
      (_prefs.getStringList(_pickedKey) ?? const []).contains(game.id);

  /// True when the hub shows only the picked games: the setting is on
  /// and at least one game is picked.
  bool get justSomeActive => justSome && pickedGames.isNotEmpty;

  /// Whether the hub shows [game] under "Just some games". Every game
  /// counts while the setting is not active.
  bool inJustSome(HubGame game) => !justSomeActive || isPicked(game);

  /// Turns "Just some games" on or off. Turning it on shows picked games
  /// that were hidden meanwhile, so the hub never ends up empty.
  Future<void> setJustSome(bool value) async {
    if (value) await _unhide({...?_prefs.getStringList(_pickedKey)});
    await _prefs.setBool(_justSomeKey, value);
    notifyListeners();
  }

  Future<void> _unhide(Set<String> ids) async {
    final hidden = _prefs.getStringList(_hiddenKey) ?? const [];
    if (!hidden.any(ids.contains)) return;
    await _prefs.setStringList(_hiddenKey, [
      for (final id in hidden)
        if (!ids.contains(id)) id,
    ]);
  }

  /// Picks or unpicks [game]. Picking a hidden game shows it again, since
  /// the player clearly wants it on the hub. Unpicking the last game
  /// turns the setting off, so the hub never ends up empty.
  Future<void> setPicked(HubGame game, bool picked) async {
    final ids = {...?_prefs.getStringList(_pickedKey)};
    final changed = picked ? ids.add(game.id) : ids.remove(game.id);
    if (!changed) return;
    await _prefs.setStringList(_pickedKey, ids.toList());
    if (picked) await _unhide({game.id});
    if (ids.isEmpty) await _prefs.setBool(_justSomeKey, false);
    notifyListeners();
  }
}
