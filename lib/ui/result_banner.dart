import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'app_theme.dart';

/// Bottom card for a level that cannot go on: stuck, out of moves or
/// out of time. One main action, an optional second one, and Home.
class ResultBanner extends StatelessWidget {
  const ResultBanner({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.onHome,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback onHome;

  /// A second action between the main one and Home, such as Skip level.
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppText.title),
                const SizedBox(height: 4),
                Text(message, style: AppText.body, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                AccentButton(label: actionLabel, onPressed: onAction),
                if (secondaryLabel != null && onSecondary != null) ...[
                  const SizedBox(height: 10),
                  GlassButton(label: secondaryLabel!, onPressed: onSecondary!),
                ],
                const SizedBox(height: 10),
                GlassButton(label: context.l10n.home, onPressed: onHome),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
