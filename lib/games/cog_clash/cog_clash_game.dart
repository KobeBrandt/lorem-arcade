import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import 'cog_battle.dart';
import 'cog_model.dart';
import 'cog_painter.dart';

part 'cog_clash_actions.dart';
part 'cog_clash_render_arena.dart';
part 'cog_clash_render_board.dart';
part 'cog_clash_semantics.dart';
part 'cog_clash_types.dart';

/// Cog Clash: buy gears and link them to your weapon gears while waves
/// of enemies walk in. Each linked number gear adds its value times the
/// multipliers right next to it, so where a gear goes matters. A chain
/// that touches both weapons jams and powers neither. The first weapon
/// fires fast at the front enemy, the second is a slow burst that hits
/// the whole wave (see [CogBattle]). Power changes the moment the board
/// changes. Defeated enemies pay coins.
///
/// From level 4 waves come in kinds ([CogTrait]): armored waves shrug
/// off small hits, a swarm feeds the burst, runners arrive early. The
/// arena names the kind of the current wave, and the countdown and a
/// corner note name the next one with a tip, so the player can rebuild
/// before it walks in.
///
/// Coin timing ([CogShop]): when a wave falls, unspent coins earn
/// interest (+1 per 5, at most +3), shown next to the coin count before
/// the player commits. Rerolls cost 1, 2, 3... within a wave and reset
/// to 1 when a wave falls. One offer can be locked with the lock button
/// on its card so a reroll keeps it; buying it frees the lock.
///
/// A picked offer lights the sockets that would link to a weapon. Up to
/// level [showGainsUntilLevel] each socket also shows the exact power it
/// would add; later levels and the endless run hide those numbers and
/// only mark sockets where placing would jam a chain (lower the power).
///
/// A level has 2 to 4 waves; stars by fighter HP left after the last
/// one: 3 above 2/3, 2 above 1/3, else 1. The endless run
/// ([CogClashGame.endless]) never stops; its score is the waves cleared.
///
/// In Zen ([ArcadeSetup.zen]) the fighter never falls: it gets back up at
/// full health and the wave walks in again (see [CogBattle.zen]).
class CogClashGame extends ArcadeLevelGame with TapCallbacks {
  CogClashGame(ArcadeSetup setup)
    : this._(setup, CogLevel.forLevel(setup.level));

  /// An endless run. The seed picks the gears in the shop; a new run gets
  /// a random one.
  CogClashGame.endless(ArcadeSetup setup, {int? runSeed})
    : this._(
        setup,
        CogLevel.endless(),
        runSeed: runSeed ?? setup.runSeed ?? Random().nextInt(_seeds),
      );

  static const int _seeds = 1 << 20;

  @override
  final int? runSeed;

  CogClashGame._(super.setup, this.config, {this.runSeed}) {
    board = config.newBoard();
    shop = CogShop(config, seed: runSeed);
    battle = CogBattle(config, board.powers, zen: setup.zen)
      ..onHit = _onHit
      ..onKill = _onKill;
    _updateStatus();
  }

  final CogLevel config;
  late final CogBoard board;
  late final CogShop shop;
  late final CogBattle battle;

  /// Offer picked in the shop, waiting for a socket.
  int? selectedOffer;

  bool _placed = false;
  double _time = 0;
  int _coinsSeen = 0;
  final List<_Burst> _bursts = [];
  final List<_Popup> _popups = [];
  final TextCache _text = TextCache();

  /// Total power change of placing the picked offer in each empty
  /// socket; negative when it would jam a chain. Sockets without a change
  /// are not in the map.
  Map<int, int> _preview = const {};

  /// What a rejected tap hit, for the red shake; null when none.
  Rect? _rejectRect;
  double _rejectAge = _rejectLife;

  /// Seconds the front enemy still flashes after a hit.
  double _hitFlash = 0;

  /// Seconds the arena still shakes after a kill.
  double _shake = 0;

  /// Bursts shown for defeated enemies so far.
  int _killBursts = 0;

  /// Interest coins paid so far.
  int _interestPaid = 0;

  /// Longest frame the game steps at once (for example after a pause).
  static const double maxFrame = 0.1;

  /// Last level whose sockets show the exact power gain of the picked
  /// offer (a tutorial). Later levels and the endless run hide it.
  static const int showGainsUntilLevel = 3;

  /// Label drawn on a socket where placing would jam a chain, when the
  /// exact numbers are hidden.
  static const String jamLabel = 'jam';

  bool get isEndless => config.isEndless;

  /// True once the run ended (won, lost or ended).
  bool get isOver => result.value != null;

  /// True when sockets show the exact power gain of the picked offer:
  /// levels 1 to [showGainsUntilLevel], never in the endless run.
  bool get showsGains => !isEndless && config.level <= showGainsUntilLevel;

  /// Power change of placing the picked offer in [socket], or 0. Negative
  /// when placing would jam a chain.
  @visibleForTesting
  int previewGain(int socket) => _preview[socket] ?? 0;

  /// Text drawn on empty [socket] for the picked offer, or null: the
  /// exact change while [showsGains], else only [jamLabel] on a jam.
  @visibleForTesting
  String? previewLabel(int socket) {
    final gain = _preview[socket];
    if (gain == null) return null;
    if (showsGains) return gain > 0 ? '+$gain' : '$gain';
    return gain < 0 ? jamLabel : null;
  }

  /// Bursts shown for defeated enemies so far.
  @visibleForTesting
  int get killBursts => _killBursts;

  /// Interest coins paid at wave ends so far.
  @visibleForTesting
  int get interestPaid => _interestPaid;

  @override
  bool get isRealTime => true;

  @override
  bool get hasProgress => _placed || battle.hasStarted;

  @override
  int get endlessScore => battle.wavesCleared;

  @override
  String get semanticsSummary => _semanticsSummaryText();

  /// The arena, every socket, the offers with their locks, reroll and the
  /// coin pill. Placing by screen reader: tap an offer, then a socket.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes => [
    for (final node in _semanticsNodeList()) node.scaled(_scale),
  ];

  @override
  Color backgroundColor() => const Color(0x00000000);

  List<Color> get _palette => setup.style.palette;

  // ---------------------------------------------------------------- layout

  bool _layoutReady = false;
  double _cell = 64;
  late Rect _arena;
  late Rect _header;
  late Rect _boardPanel;
  late Rect _caption;
  late List<Rect> _offerRects;
  late List<Rect> _lockRects;
  late Rect _rerollRect;
  late Rect _wavePill;
  late Path _gearSmall;
  late Path _gearWeapon;
  late Path _gearOffer;

  /// Smallest socket and arena, and the arena's share of the height.
  static const double _minCell = 48;
  static const double _minArena = 120;
  static const double _arenaShare = 0.24;

  /// Below 1 on a screen too short for the smallest layout. Every
  /// rectangle is in the unscaled layout.
  double _scale = 1;

  /// The board with its largest sockets.
  static const double _fullWidth = 492;
  static const double _fullHeight = 792;

  @override
  Size get fullSize => const Size(_fullWidth, _fullHeight);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const fixed =
        _top +
        _gap +
        _headerHeight +
        _captionHeight +
        _offerHeight +
        _gap +
        _buttonHeight +
        12;
    // A short phone cannot hold the smallest layout: draw it smaller.
    const smallest = fixed + _minCell * CogLevel.rows + 2 * _pad;
    _scale = ArcadeLevelGame.fitScale(
      size.y,
      max(smallest + _minArena, smallest / (1 - _arenaShare)),
    );
    final w = size.x / _scale;
    final h = size.y / _scale;
    final cw = min(w - 32, 460.0);
    final left = (w - cw) / 2;
    final arenaHeight = (h * _arenaShare).clamp(_minArena, 200.0);
    final boardSpace = h - fixed - arenaHeight;
    final cell = max(
      _minCell,
      min(
        (cw - 2 * _pad) / CogLevel.cols,
        (boardSpace - 2 * _pad) / CogLevel.rows,
      ),
    );
    _cell = min(cell, 84);
    final boardW = _cell * CogLevel.cols + 2 * _pad;
    final boardH = _cell * CogLevel.rows + 2 * _pad;
    _arena = Rect.fromLTWH(left, _top, cw, arenaHeight);
    _header = Rect.fromLTWH(
      w / 2 - boardW / 2,
      _arena.bottom + _gap,
      boardW,
      _headerHeight,
    );
    _boardPanel = Rect.fromLTWH(_header.left, _header.bottom, boardW, boardH);
    _caption = Rect.fromLTWH(left, _boardPanel.bottom, cw, _captionHeight);
    final offerTop = _caption.bottom;
    final offerW = (cw - 2 * 10) / CogShop.offerCount;
    _offerRects = [
      for (var i = 0; i < CogShop.offerCount; i++)
        Rect.fromLTWH(left + i * (offerW + 10), offerTop, offerW, _offerHeight),
    ];
    _lockRects = [
      for (final r in _offerRects)
        Rect.fromLTWH(
          r.right - _lockSize,
          r.bottom - _lockSize,
          _lockSize,
          _lockSize,
        ),
    ];
    final buttonTop = offerTop + _offerHeight + _gap;
    final rerollW = (cw - 10) / 3;
    _rerollRect = Rect.fromLTWH(left, buttonTop, rerollW, _buttonHeight);
    _wavePill = Rect.fromLTWH(
      left + rerollW + 10,
      buttonTop,
      cw - rerollW - 10,
      _buttonHeight,
    );
    if (setup.leftHanded) {
      _wavePill = _wavePill.shift(Offset(left - _wavePill.left, 0));
      _rerollRect = _rerollRect.shift(Offset(left + cw - _rerollRect.right, 0));
    }
    _gearSmall = gearPath(_cell * 0.42, 10);
    _gearWeapon = gearPath(_cell * 0.47, 12, depth: 0.2);
    _gearOffer = gearPath(_offerGearRadius, 10);
    _layoutReady = true;
  }

  /// Tap area of a board socket.
  Rect socketRect(int socket) => Rect.fromLTWH(
    _boardPanel.left + _pad + board.colOf(socket) * _cell,
    _boardPanel.top + _pad + board.rowOf(socket) * _cell,
    _cell,
    _cell,
  );

  Rect offerRect(int offer) => _offerRects[offer];

  /// Tap area of the lock button on offer [offer].
  Rect lockRect(int offer) => _lockRects[offer];

  Rect get rerollRect => _rerollRect;

  /// The fight area at the top.
  Rect get arenaRect => _arena;

  // ----------------------------------------------------------------- input

  @override
  void onTapDown(TapDownEvent event) {
    if (!_layoutReady || isOver) return;
    final p = event.canvasPosition.toOffset() / _scale;
    for (var i = 0; i < _lockRects.length; i++) {
      if (_lockRects[i].contains(p)) {
        toggleLock(i);
        return;
      }
    }
    for (var i = 0; i < _offerRects.length; i++) {
      if (_offerRects[i].contains(p)) {
        if (!selectOffer(i)) _shakeAt(_offerRects[i]);
        return;
      }
    }
    if (_rerollRect.contains(p)) {
      if (!reroll()) _shakeAt(_rerollRect);
      return;
    }
    for (var s = 0; s < board.socketCount; s++) {
      if (socketRect(s).contains(p)) {
        if (!tapSocket(s)) _shakeAt(socketRect(s));
        return;
      }
    }
  }

  /// Picks offer [offer] (or drops it when it is already picked).
  /// Rejected when the coins do not cover the price.
  bool selectOffer(int offer) {
    if (isOver) return false;
    if (selectedOffer == offer) {
      _select(null);
      setup.sounds.tap();
      return true;
    }
    if (!shop.canAfford(offer)) {
      _reject();
      return false;
    }
    _select(offer);
    setup.sounds.tap();
    _haptic();
    return true;
  }

  /// With a picked offer: buys it and places it in [socket]. Without one:
  /// sells the gear in [socket] for [Gear.sellPrice]. Rejected when the
  /// socket is taken (or empty, when selling) or holds a weapon.
  bool tapSocket(int socket) {
    if (isOver) return false;
    final offer = selectedOffer;
    if (offer == null && board.gearAt(socket) != null) return _sell(socket);
    if (offer == null || !board.isEmpty(socket)) {
      _reject();
      return false;
    }
    if (!shop.canAfford(offer)) {
      _select(null);
      _reject();
      return false;
    }
    final gear = shop.buy(offer)!;
    final placement = board.place(socket, gear)!;
    _placed = true;
    _select(null);
    battle.setPowers(board.powers);
    if (placement.merged) {
      setup.sounds.complete(1);
      _bursts.add(_Burst(socketRect(placement.socket).center));
    } else {
      setup.sounds.tap();
    }
    _haptic();
    _updateStatus();
    return true;
  }

  /// Locks offer [offer] so rerolls keep it, or frees it (see
  /// [CogShop.toggleLock]).
  bool toggleLock(int offer) {
    if (isOver) return false;
    shop.toggleLock(offer);
    setup.sounds.tap();
    _haptic();
    return true;
  }

  /// New offers (all but the locked one) for [CogShop.rerollPrice]
  /// coins; the price goes up by one until the wave falls.
  bool reroll() {
    if (isOver || !shop.reroll()) {
      _reject();
      return false;
    }
    _select(null);
    setup.sounds.tap();
    _haptic();
    _updateStatus();
    return true;
  }

  // ---------------------------------------------------------------- update

  @override
  void update(double dt) {
    super.update(dt);
    // Long frames (for example after a pause) must not jump the fight.
    final frame = setup.frame(dt, maxFrame);
    _time += frame;
    _rejectAge += frame;
    _hitFlash = max(0, _hitFlash - frame);
    _shake = max(0, _shake - frame);
    for (final burst in _bursts) {
      burst.age += frame;
    }
    _bursts.removeWhere((burst) => burst.age >= _Burst.life);
    for (final popup in _popups) {
      popup.age += frame;
    }
    _popups.removeWhere((popup) => popup.age >= _Popup.life);
    if (isOver) return;

    final wasWaiting = battle.isWaiting;
    final clearedBefore = battle.wavesCleared;
    final revivesBefore = battle.revives;
    battle.advance(frame);
    if (battle.revives > revivesBefore) {
      setup.sounds.whoosh();
      _helpWhenBroke();
    }
    if (wasWaiting && !battle.isWaiting) setup.sounds.whoosh();
    // Defeated enemies pay coins.
    final earned = battle.coinsEarned - _coinsSeen;
    if (earned > 0) {
      _coinsSeen = battle.coinsEarned;
      shop.coins += earned;
      _refreshPreview();
    }
    if (battle.wavesCleared > clearedBefore) {
      setup.sounds.complete(min(battle.wavesCleared + 1, 6));
      _haptic();
      if (!battle.isOver) _payInterest();
    }
    _updateStatus();
    if (battle.isOver) {
      if (isEndless) {
        finish(ArcadeResult.ended(battle.wavesCleared, 'Your fighter fell'));
      } else if (battle.won!) {
        finish(ArcadeResult.won(battle.stars));
      } else {
        finish(const ArcadeResult.lost('Your fighter fell'));
      }
    }
  }

  // ---------------------------------------------------------------- render

  // Paints are reused, so a frame allocates almost nothing. Each helper
  // sets one up for the next draw call only.
  final Paint _fillPaint = Paint();
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _layerPaint = Paint();

  Paint _fill(Color color) => _fillPaint
    ..shader = null
    ..color = color;

  Paint _shaded(Shader shader) => _fillPaint
    ..color = const Color(0xFFFFFFFF)
    ..shader = shader;

  Paint _stroke(Color color, [double width = 1]) => _strokePaint
    ..color = color
    ..strokeWidth = width;

  double get _arenaUnit => min(_arena.height * 0.13, 30.0);

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!_layoutReady) return;
    _text.scaler = setup.textScaler;
    canvas.save();
    canvas.scale(_scale);
    _renderArena(canvas);
    _renderHeader(canvas);
    _renderBoard(canvas);
    _renderShop(canvas);
    _renderBursts(canvas);
    _renderPopups(canvas);
    _renderReject(canvas);
    canvas.restore();
  }

  /// True when the run has waves of more than one kind, so the arena
  /// names them. Levels 1 to 3 only have plain waves.
  late final bool _hasTraits =
      isEndless ||
      [for (var k = 0; k < config.waveCount!; k++) config.traitOf(k)]
          .any((t) => t != CogTrait.plain);
}
