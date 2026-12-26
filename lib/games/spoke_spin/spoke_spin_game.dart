import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../l10n/l10n.dart';
import '../../arcade/arcade_level_game.dart';
import '../../arcade/game_keys.dart';
import '../../arcade/pass_and_play.dart';
import 'spoke_controls.dart';
import 'spoke_duel.dart';
import 'spoke_levels.dart';
import 'spoke_model.dart';
import 'spoke_painter.dart';

/// A spoke that bounced off and tumbles away, only for show.
class SpokeDebris {
  SpokeDebris(this.position, this.velocity, this.spin);

  /// World position of its middle.
  Offset position;
  Offset velocity;

  /// Radians per second it turns.
  final double spin;
  double angle = 0;
  double life = 1;
}

/// Spoke Spin: a core spins in the middle, and a tap fires a spoke
/// straight up into its rim. A spoke that lands too close to another one,
/// on armor or that meets a moon bounces off and costs a life. Place every
/// spoke of the quiver to clear the core.
///
/// Later levels bring pinned spokes, sparks on the rim, a core that sways
/// back or surges, armor and moons, one at a time (see `spoke_levels`).
///
/// Stars: 3, minus one per bounced spoke and one when a spark is left,
/// see [spokeStars].
///
/// The endless run ([SpokeSpinGame.endless]) brings core after core with
/// the same three lives; the score is the number of cores cleared.
///
/// In Zen ([ArcadeSetup.zen]) a bounced spoke goes back to the quiver and
/// costs no life, see [SpokePlay.zen].
///
/// A duel core ([SpokeSpinGame.duel]) is for two players on one phone:
/// they take turns, one shot each, and the first bounce ends the core.
class SpokeSpinGame extends ArcadeLevelGame
    with TapCallbacks
    implements RoundGame {
  /// One level of the level list.
  SpokeSpinGame(super.setup)
    : endless = false,
      duelStarter = null,
      play = SpokePlay.level(buildSpokeLevel(setup.level), zen: setup.zen) {
    _updateStatus();
  }

  /// An endless run; [runSeed] picks the cores.
  SpokeSpinGame.endless(super.setup, {int? runSeed})
    : endless = true,
      duelStarter = null,
      play = SpokePlay.endless(
        runSeed ?? setup.runSeed ?? Random().nextInt(1 << 20),
        buildSpokeRound,
      ) {
    _updateStatus();
  }

  /// One core of a two-player duel that [starter] opens: shots go back
  /// and forth, and the first bounce ends the core with a loss for the
  /// player who fired it (see [shooter]).
  SpokeSpinGame.duel(super.setup, {required Seat starter, required int seed})
    : endless = false,
      duelStarter = starter,
      play = SpokePlay.duel(buildDuelCore(setup.level, seed)) {
    _updateStatus();
  }

  /// World units across the view: both moon orbits plus a margin.
  static const double viewWidth = 2 * (moonOrbit + moonRadius) + 0.6;

  /// World y of the top and the bottom of the view.
  static const double viewTop = -(moonOrbit + moonRadius + 0.3);
  static const double viewBottom = launchY + 0.7;

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  /// Padding around the arena, in logical pixels.
  static const double pad = 12;

  /// Longest frame the game plays at once, in seconds.
  static const double maxFrame = 0.05;

  /// Seconds the flash of a bounce or a clear lasts.
  static const double flashTime = 0.5;

  /// Levels that show a "tap to fire" line until the first shot.
  static const int hintLevels = 2;

  /// World units per second squared that pull debris down.
  static const double debrisGravity = 9;

  final bool endless;

  /// The player who opens a duel core, or null outside a duel.
  final Seat? duelStarter;
  final SpokePlay play;

  /// Whose shot it is in a duel (after a bounce: who bounced), or null
  /// outside a duel.
  Seat? get shooter {
    final starter = duelStarter;
    return starter == null ? null : duelShooter(starter, play.placed);
  }

  /// In a duel, once the core is over: the player whose spoke bounced.
  @override
  Seat? get roundLoser => result.value == null ? null : shooter;

  /// Real time, for animations.
  double clock = 0;

  /// Screen shake, from 0 to 1.
  double shake = 0;

  /// Danger flash after a bounce, from 1 down to 0.
  double missFlash = 0;

  /// Bright ring after a core is cleared, from 1 down to 0.
  double clearFlash = 0;

  /// Glow of the spoke that just stuck, from 1 down to 0.
  double stickFlash = 0;

  final List<SpokeDebris> debris = [];

  /// The arena on screen, its center and pixels per world unit.
  Rect viewRect = Rect.zero;
  Offset center = Offset.zero;
  double scale = 0;

  final SpokePainter _painter = SpokePainter();
  final Random _fxRandom = Random(5);
  String _status = '';

  @override
  bool get isRealTime => true;

  @override
  int? get runSeed => endless ? play.seed : null;

  @override
  bool get hasProgress => play.fired > 0;

  @override
  int get endlessScore => play.score;

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// A line for the first levels, until the first shot. In a duel: whose
  /// shot it is.
  String get hint {
    final turn = shooter;
    if (turn != null) {
      return result.value == null
          ? '${turn.labelIn(englishTexts)}, your shot'
          : '';
    }
    if (play.fired > 0) return '';
    if (endless) return 'Clear as many cores as you can';
    return setup.level <= hintLevels ? 'Tap anywhere to fire a spoke' : '';
  }

  @override
  Widget? buildControls(BuildContext context) => SpokeControls(onFire: fire);

  /// Room for the lives and the quiver count around the launcher.
  static const double _launcherRoom = 70;

  @override
  Size get fullSize => const Size(
    maxWidth,
    (maxWidth - pad * 2) / viewWidth * (viewBottom - viewTop) +
        pad * 2 +
        _launcherRoom,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final width = min(size.x, maxWidth);
    viewRect = Rect.fromLTWH(
      (size.x - width) / 2 + pad,
      pad,
      width - pad * 2,
      max(1, size.y - pad * 2),
    );
    const height = viewBottom - viewTop;
    scale = min(
      viewRect.width / viewWidth,
      max(1, viewRect.height - _launcherRoom) / height,
    );
    center = Offset(
      viewRect.center.dx,
      viewRect.center.dy - (viewBottom + viewTop) / 2 * scale,
    );
  }

  /// Screen point of world point ([x], [y]).
  Offset toScreen(double x, double y) => center + Offset(x, y) * scale;

  /// Screen point on a circle of world [radius] at world [angle].
  Offset polar(double angle, double radius) =>
      toScreen(cos(angle) * radius, sin(angle) * radius);

  /// Fires a spoke when one can go.
  void fire() {
    if (result.value != null) return;
    play.fire();
  }

  @override
  List<KeyHelp> get keyHelp => [KeyHelp('Space', (l) => l.keyFire)];

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    if (key != LogicalKeyboardKey.space) return false;
    if (down) fire();
    return true;
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    fire();
  }

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds: the rules, the effects and the outcome.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, maxFrame);
    clock += frame;
    shake = max(0, shake - frame * 3);
    missFlash = max(0, missFlash - frame / flashTime);
    clearFlash = max(0, clearFlash - frame / flashTime);
    stickFlash = max(0, stickFlash - frame * 4);
    play.tick(frame);
    _handleEvents();
    _updateDebris(frame);
    _updateStatus();
    final outcome = play.outcome;
    if (outcome != null && result.value == null) {
      finish(switch (outcome) {
        SpokeOutcome(won: true) => ArcadeResult.won(outcome.stars),
        _ when endless => ArcadeResult.ended(outcome.score, outcome.reason),
        _ => ArcadeResult.lost(outcome.reason),
      });
    }
  }

  void _handleEvents() {
    for (final event in play.events) {
      switch (event.kind) {
        case SpokeEventKind.fire:
          setup.sounds.whoosh();
        case SpokeEventKind.stick:
          setup.sounds.tap();
          stickFlash = 1;
          _buzz(false);
        case SpokeEventKind.spark:
          setup.sounds.complete(2);
        case SpokeEventKind.bounce:
          _onBounce(event);
        case SpokeEventKind.cleared:
          setup.sounds.complete(3);
          clearFlash = 1;
        case SpokeEventKind.nextCore:
          debris.clear();
        case SpokeEventKind.lost:
          // The shell plays the fail sound of a level, but not of a core
          // in a duel.
          if (duelStarter != null) setup.sounds.fail();
      }
    }
    play.events.clear();
  }

  void _onBounce(SpokeEvent event) {
    setup.sounds.blocked();
    shake = max(shake, 0.5);
    missFlash = 1;
    _buzz(true);
    final y = event.shot == ShotKind.moon ? moonOrbit : coreRadius;
    final side = _fxRandom.nextBool() ? 1.0 : -1.0;
    debris.add(
      SpokeDebris(
        Offset(0, y + spokeLength / 2),
        Offset(side * (1.5 + _fxRandom.nextDouble()), 2.5),
        side * (6 + _fxRandom.nextDouble() * 4),
      ),
    );
  }

  void _updateDebris(double frame) {
    for (final d in debris) {
      d.velocity += Offset(0, debrisGravity * frame);
      d.position += d.velocity * frame;
      d.angle += d.spin * frame;
      d.life -= frame;
    }
    debris.removeWhere((d) => d.life <= 0);
  }

  void _buzz(bool strong) {
    if (!setup.haptics) return;
    if (strong) {
      unawaited(HapticFeedback.mediumImpact());
    } else {
      unawaited(HapticFeedback.lightImpact());
    }
  }

  void _updateStatus() {
    final turn = shooter;
    if (turn != null) {
      _setStatus(
        '${turn.labelIn(englishTexts)} to shoot · Spokes ${play.placed}',
      );
      return;
    }
    final sparks = play.core.sparks.length;
    final text = [
      if (endless) 'Cores ${play.score}',
      'Spokes ${play.placed}/${play.core.quiver}',
      if (sparks > 0) 'Sparks ${play.sparksTaken}/$sparks',
      if (!play.zen) 'Lives ${play.lives}',
    ].join(' · ');
    _setStatus(text);
  }

  void _setStatus(String text) {
    if (text == _status) return;
    _status = text;
    status.value = text;
  }

  // ------------------------------------------------------- screen reader

  /// What a shot fired now would meet, in words.
  String get shotWords {
    if (play.flight != null) return 'a spoke is flying';
    if (play.pause > 0) return 'the next core is coming';
    final shot = play.previewShot();
    return switch (shot.kind) {
      ShotKind.stuck when shot.spark != null => 'a shot now takes a spark',
      ShotKind.stuck => 'a shot now sticks',
      ShotKind.clash => 'a shot now hits a spoke',
      ShotKind.armor => 'a shot now hits armor',
      ShotKind.moon => 'a shot now hits a moon',
    };
  }

  @override
  String get semanticsSummary {
    final turn = shooter;
    if (turn != null) {
      return '${turn.labelIn(englishTexts)} to shoot, '
          '${plural(play.placed, 'spoke')} placed, $shotWords';
    }
    return _soloSummary;
  }

  String get _soloSummary => [
    if (endless) '${plural(play.score, 'core')} cleared',
    '${play.quiver} of ${play.core.quiver} spokes left',
    if (play.core.sparks.isNotEmpty)
      '${play.sparksTaken} of ${play.core.sparks.length} sparks',
    if (!play.zen) plural(play.lives, 'life', 'lives'),
    shotWords,
  ].join(', ');

  /// The core (tap fires) and the launcher (tap fires). The Fire button
  /// under the game works the same.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (scale <= 0) return const [];
    final core = Rect.fromCircle(
      center: center,
      radius: (coreRadius + spokeLength) * scale,
    );
    final launcher = Rect.fromCenter(
      center: toScreen(0, launchY + spokeLength / 2),
      width: 56,
      height: 56,
    );
    return [
      ArcadeSemanticsNode(
        rect: core,
        label:
            'Core with ${plural(play.spokes.length, 'spoke')}, $shotWords, '
            'tap to fire',
        onTap: fire,
      ),
      ArcadeSemanticsNode(
        rect: launcher,
        label: duelStarter == null
            ? 'Fire a spoke, ${play.quiver} left'
            : 'Fire a spoke',
        onTap: fire,
      ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (scale > 0) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 6;
        canvas.translate(sin(clock * 91) * amount, cos(clock * 77) * amount);
        _painter.render(canvas, this);
        canvas.restore();
      } else {
        _painter.render(canvas, this);
      }
    }
    super.render(canvas);
  }
}
