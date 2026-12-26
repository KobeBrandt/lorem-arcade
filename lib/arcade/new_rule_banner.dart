import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/app_theme.dart';
import 'arcade_hints.dart';
import 'arcade_level_game.dart';

/// One line over an endless run the first time a new rule comes into play.
/// The run goes on under it.
class NewRuleBanner extends StatefulWidget {
  const NewRuleBanner({super.key, required this.game, required this.hints});

  final ArcadeLevelGame game;
  final ArcadeHintBook hints;

  /// How long the line stays.
  static const Duration showTime = Duration(seconds: 7);

  @override
  State<NewRuleBanner> createState() => _NewRuleBannerState();
}

class _NewRuleBannerState extends State<NewRuleBanner> {
  static const Duration _fade = Duration(milliseconds: 250);

  RuleHint? _rule;
  Timer? _timer;
  int _wave = 0;

  @override
  void initState() {
    super.initState();
    widget.game.status.addListener(_check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    // A disposed notifier takes this, too.
    widget.game.status.removeListener(_check);
    super.dispose();
  }

  /// The games name the wave in their status, so it changes with it.
  void _check() {
    final wave = widget.game.endlessScore + 1;
    if (wave == _wave) return;
    _wave = wave;
    final rule = widget.hints.newInWave(wave);
    if (rule == null) return;
    unawaited(widget.hints.markWaveSeen(wave));
    // The status may change while a frame is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(rule));
  }

  void _show(RuleHint rule) {
    if (!mounted) return;
    setState(() => _rule = rule);
    _timer?.cancel();
    _timer = Timer(NewRuleBanner.showTime, () => setState(() => _rule = null));
    if (!SemanticsBinding.instance.semanticsEnabled) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        _words(rule),
        Directionality.of(context),
      ),
    );
  }

  String _words(RuleHint rule) =>
      '${rule.title(context.l10n)}: ${rule.text(context.l10n)}';

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: _fade,
        child: switch (_rule) {
          null => const SizedBox.shrink(),
          final rule => _line(rule),
        },
      ),
    ),
  );

  Widget _line(RuleHint rule) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.bgMid,
      borderRadius: BorderRadius.circular(AppRadii.tube),
      border: Border.all(color: AppColors.accentMint),
    ),
    child: Text(
      _words(rule),
      style: AppText.caption.copyWith(color: AppColors.text),
      textAlign: TextAlign.center,
    ),
  );
}
