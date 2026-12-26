import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/app_theme.dart';

/// Space around a row of buttons under the board, the same in every game.
const EdgeInsets toolRowPadding = EdgeInsets.fromLTRB(16, 4, 16, 8);

/// A round button with its name below, for the small actions under a
/// board such as Undo. Dimmed and dead when not [enabled].
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.icon,
    required String this.label,
    required this.onPressed,
    this.enabled = true,
    this.selected,
  });

  const ToolButton.undo({
    super.key,
    required this.onPressed,
    this.enabled = true,
  }) : icon = Icons.undo_rounded,
       label = null,
       selected = null;

  final IconData icon;

  /// The name, or null for that of Undo.
  final String? label;
  final VoidCallback onPressed;
  final bool enabled;

  /// Whether a button that stays on is on, or null for other buttons.
  final bool? selected;

  static const double _disabledOpacity = 0.35;

  @override
  Widget build(BuildContext context) => Semantics(
    enabled: enabled,
    toggled: selected,
    child: Opacity(
      opacity: enabled ? 1 : _disabledOpacity,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                shape: CircleBorder(
                  side: selected ?? false
                      ? const BorderSide(color: AppColors.accentMint, width: 3)
                      : BorderSide.none,
                ),
              ),
              child: RoundIconButton(
                icon: icon,
                tooltip: label ?? context.l10n.undo,
                onPressed: onPressed,
              ),
            ),
            const SizedBox(height: 4),
            // The button already says it.
            ExcludeSemantics(
              child: Text(
                label ?? context.l10n.undo,
                style: AppText.caption,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// [children] centered in a row under the board. It shrinks when large
/// text makes it wider than the screen.
class ToolRow extends StatelessWidget {
  const ToolRow({super.key, required this.children});

  final List<Widget> children;

  static const double gap = 40;

  @override
  Widget build(BuildContext context) => Padding(
    padding: toolRowPadding,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: children,
      ),
    ),
  );
}
