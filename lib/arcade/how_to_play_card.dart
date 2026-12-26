import 'package:flutter/widgets.dart';

import '../ui/app_theme.dart';
import 'arcade_hints.dart';
import 'zoom_board.dart';

/// Dark glass "How to play" card over the dimmed game. It shows either
/// the general hint of a game (with the rules met so far when opened from
/// the "?" button) or one new rule.
class HowToPlayCard extends StatelessWidget {
  const HowToPlayCard({
    super.key,
    required this.title,
    required this.hint,
    required this.onDone,
    this.rule,
    this.rules = const [],
    this.zooms = false,
  });

  /// Game title, shown when the card is the general hint.
  final String title;
  final GameHint hint;

  /// A new rule to show instead of the general hint.
  final RuleHint? rule;

  /// Rules met so far, listed under the general hint.
  final List<RuleHint> rules;

  /// Whether two fingers zoom the board, see [ZoomBoard].
  final bool zooms;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final rule = this.rule;
    return ColoredBox(
      color: AppColors.bgDeep.withValues(alpha: 0.7),
      child: BlockSemantics(
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: switch (rule) {
            null => 'How to play $title',
            RuleHint(remix: true) => 'Remix level',
            _ => 'New rule',
          },
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: GlassCard(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GlassPill(
                          text: switch (rule) {
                            null => 'How to play',
                            RuleHint(remix: true) => 'Remix',
                            _ => 'New',
                          },
                        ),
                        const SizedBox(height: 16),
                        Semantics(
                          header: true,
                          child: Text(
                            rule?.title ?? title,
                            style: AppText.display,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          rule?.text ?? hint.text,
                          style: AppText.body,
                          textAlign: TextAlign.center,
                        ),
                        if (rule == null && zooms) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'Small cells? Zoom in with two fingers.',
                            style: AppText.caption,
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (rule == null && rules.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          for (final r in rules)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '${r.title}: ${r.text}',
                                style: AppText.caption,
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                        const SizedBox(height: 24),
                        AccentButton(label: 'Got it', onPressed: onDone),
                      ],
                    ),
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
