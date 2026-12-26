import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../game/color_flow_game.dart';
import '../game/game_mode.dart';
import 'app_theme.dart';

/// Top bar: Home left, title, Pause or How to play and the round Retry
/// (Skip in endless) button right. Below it the segmented loop bar with
/// the mode pill (moves, time or score) at its right end.
/// Its rendered height (below the top inset) goes to [onHeight] after
/// every layout change, so the game can place the board under it.
class Hud extends StatefulWidget {
  const Hud({
    super.key,
    required this.game,
    required this.onHome,
    required this.onRestart,
    required this.onRules,
    required this.day,
    this.onPause,
    this.onHeight,
    this.onPickLevel,
  });

  final ColorFlowGame game;
  final VoidCallback onHome;

  /// The round Retry / Skip / New run button.
  final VoidCallback onRestart;

  /// Opens the How to play card.
  final VoidCallback onRules;

  /// Pauses a mode that runs on without taps. Such a mode has a Pause
  /// button in the place of How to play; null in the other modes.
  final VoidCallback? onPause;

  /// The day the game screen opened; names the daily puzzle.
  final DateTime day;

  final ValueChanged<double>? onHeight;

  /// Opens the level picker from a tap on the title; null in modes
  /// without levels.
  final VoidCallback? onPickLevel;

  @override
  State<Hud> createState() => _HudState();
}

class _HudState extends State<Hud> {
  final GlobalKey _contentKey = GlobalKey();
  double? _reportedHeight;

  /// Measures the HUD after this frame (it may change with the text
  /// scale or the content) and reports a new height.
  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _contentKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final height = box.size.height;
      if (height == _reportedHeight) return;
      _reportedHeight = height;
      widget.onHeight?.call(height);
    });
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final endless = game.mode == GameMode.endless;
    // Rebuild (and measure again) when the text scale changes.
    MediaQuery.textScalerOf(context);
    return SafeArea(
      child: Padding(
        key: _contentKey,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: ValueListenableBuilder<HudState>(
          valueListenable: game.hud,
          builder: (context, state, _) {
            _scheduleMeasure();
            final pill = _pillText(context.l10n, state);
            final secondsLeft = state.secondsLeft;
            final warning = secondsLeft != null && secondsLeft <= 10;
            final pillWidget = pill == null
                ? null
                : (warning ? WarningPill(text: pill) : GlassPill(text: pill));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // At least 48 dp; grows with large text.
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      RoundIconButton(
                        icon: Icons.home_rounded,
                        tooltip: context.l10n.home,
                        onPressed: widget.onHome,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Title(
                          mode: game.mode,
                          level: state.level,
                          day: widget.day,
                          onTap: widget.onPickLevel,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _pauseOrRules(),
                      const SizedBox(width: 8),
                      RoundIconButton(
                        icon: endless
                            ? Icons.skip_next_rounded
                            : Icons.refresh_rounded,
                        tooltip: endless
                            ? context.l10n.skipBoard
                            : (game.mode == GameMode.rush
                                  ? context.l10n.newRun
                                  : context.l10n.retryLevel),
                        onPressed: widget.onRestart,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: pillWidget == null ? 14 : 6),
                Row(
                  spacing: 12,
                  children: [
                    // The loop count itself is shown inside the loop.
                    Expanded(
                      child: LoopBar(
                        filled: state.loopCount,
                        capacity: state.loopCapacity,
                        flashKey: state.blockedTaps,
                      ),
                    ),
                    if (pillWidget != null)
                      Semantics(container: true, child: pillWidget),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _pauseOrRules() {
    final pause = widget.onPause;
    return pause == null
        ? RoundIconButton(
            icon: Icons.help_outline_rounded,
            tooltip: context.l10n.howToPlay,
            onPressed: widget.onRules,
          )
        : RoundIconButton(
            icon: Icons.pause_rounded,
            tooltip: context.l10n.pause,
            onPressed: pause,
          );
  }

  static String? _pillText(AppLocalizations l10n, HudState state) {
    if (state.movesLeft != null) {
      return l10n.movesLeft(state.movesLeft!);
    }
    if (state.secondsLeft != null) {
      final s = state.secondsLeft!;
      return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }
    if (state.score != null) return l10n.scoreIs(state.score!);
    return null;
  }
}

/// Mode name as a small caption over the level title. With [onTap] the
/// title is a button (an arrow after it) that opens the level picker.
class _Title extends StatelessWidget {
  const _Title({
    required this.mode,
    required this.level,
    required this.day,
    this.onTap,
  });

  final GameMode mode;
  final int level;
  final DateTime day;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: _text(context.l10n),
    );
    final tap = onTap;
    if (tap == null) return title;
    return Semantics(
      button: true,
      hint: context.l10n.chooseLevel,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(AppRadii.block),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Row(
            children: [
              Flexible(child: title),
              const Icon(Icons.expand_more_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _text(AppLocalizations l10n) {
    final title = switch (mode) {
      GameMode.daily => l10n.weekday(day),
      GameMode.endless => l10n.boardNumber(level),
      GameMode.rush => l10n.modeTitle(mode),
      _ => l10n.levelNumber(level),
    };
    if (mode == GameMode.levels || mode == GameMode.rush) {
      return Text(title, style: AppText.title, maxLines: 1);
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.modeTitle(mode), style: AppText.caption, maxLines: 1),
        Text(
          title,
          style: AppText.title.copyWith(fontSize: 20, height: 1.1),
          maxLines: 1,
        ),
      ],
    );
  }
}

/// Segmented progress bar showing how full the loop is.
/// Flashes red when [flashKey] changes (a tap did not fit).
class LoopBar extends StatefulWidget {
  const LoopBar({
    super.key,
    required this.filled,
    required this.capacity,
    required this.flashKey,
  });

  final int filled;
  final int capacity;
  final int flashKey;

  @override
  State<LoopBar> createState() => _LoopBarState();
}

class _LoopBarState extends State<LoopBar> with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void didUpdateWidget(LoopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flashKey != oldWidget.flashKey) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) {
        // 0 -> 1 -> 0 over the animation.
        final t = _flash.isAnimating ? 1 - (2 * _flash.value - 1).abs() : 0.0;
        final flashColor = Color.lerp(Colors.transparent, AppColors.danger, t)!;
        return Semantics(
          container: true,
          label: context.l10n.loopFilled(widget.filled, widget.capacity),
          excludeSemantics: true,
          child: Row(
            children: [
              for (var i = 0; i < widget.capacity; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: i < widget.filled ? null : AppColors.glassStrong,
                      gradient: i < widget.filled
                          ? AppColors.accentGradient
                          : null,
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: flashColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Red pill that pulses, for the last seconds on the clock.
class WarningPill extends StatefulWidget {
  const WarningPill({super.key, required this.text});

  final String text;

  @override
  State<WarningPill> createState() => _WarningPillState();
}

class _WarningPillState extends State<WarningPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(
        begin: 1,
        end: 1.12,
      ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.danger,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          boxShadow: [
            BoxShadow(
              color: AppColors.danger.withValues(alpha: 0.5),
              blurRadius: 12,
            ),
          ],
        ),
        child: Text(
          widget.text,
          style: AppText.caption.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.textOnAccent,
          ),
        ),
      ),
    );
  }
}
