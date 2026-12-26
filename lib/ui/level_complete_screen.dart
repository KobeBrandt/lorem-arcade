import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../celebration.dart';
import 'app_theme.dart';
import 'celebration_overlay.dart';
import 'glass_page.dart';

/// Win view in the same dark glass style as the game: blurred board
/// behind, centered glass card with a pill, title and message, and the
/// buttons at the bottom of the screen.
class LevelCompleteScreen extends StatefulWidget {
  const LevelCompleteScreen({
    super.key,
    required this.pill,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
    this.stars,
    this.extraLabel,
    this.onExtra,
    this.onShowBoard,
    this.secondaryLabel,
    this.onSecondary,
    this.tertiaryLabel,
    this.onTertiary,
    this.shareLabel,
    this.onShare,
    this.celebration,
  });

  final String pill;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  /// Stars earned in this level (1-3), shown above the title.
  final int? stars;

  /// Optional button right under the main one (for example Take back).
  final String? extraLabel;
  final VoidCallback? onExtra;

  /// Shows the board without the card. Null offers no button for it.
  final VoidCallback? onShowBoard;

  /// Optional second button under the main one (for example Share).
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Optional third button under the second one (for example Home when
  /// the second one replays the level).
  final String? tertiaryLabel;
  final VoidCallback? onTertiary;

  /// Optional small share action inside the card, under the message
  /// (for example 'Share level').
  final String? shareLabel;
  final VoidCallback? onShare;

  /// Effect played over the card. Pass it only for wins; null (or
  /// Default) plays nothing.
  final Celebration? celebration;

  @override
  State<LevelCompleteScreen> createState() => _LevelCompleteScreenState();
}

class _LevelCompleteScreenState extends State<LevelCompleteScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _intro, curve: Curves.easeOutCubic);
    final celebration = widget.celebration;
    final card = FadeTransition(
      opacity: curve,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: ColoredBox(
          color: AppColors.bgDeep.withValues(alpha: 0.6),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxPageWidth),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // The card stays centered; it scrolls with very
                      // large text.
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            child: SlideTransition(
                              position: Tween(
                                begin: const Offset(0, 0.08),
                                end: Offset.zero,
                              ).animate(curve),
                              child: _card(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Buttons at the bottom, in the thumb zone.
                      AccentButton(
                        label: widget.buttonLabel,
                        onPressed: widget.onPressed,
                      ),
                      if (widget.extraLabel != null &&
                          widget.onExtra != null) ...[
                        const SizedBox(height: 10),
                        GlassButton(
                          label: widget.extraLabel!,
                          onPressed: widget.onExtra!,
                        ),
                      ],
                      if (widget.secondaryLabel != null &&
                          widget.onSecondary != null) ...[
                        const SizedBox(height: 10),
                        GlassButton(
                          label: widget.secondaryLabel!,
                          onPressed: widget.onSecondary!,
                        ),
                      ],
                      if (widget.tertiaryLabel != null &&
                          widget.onTertiary != null) ...[
                        const SizedBox(height: 10),
                        GlassButton(
                          label: widget.tertiaryLabel!,
                          onPressed: widget.onTertiary!,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (celebration == null || celebration == Celebration.standard) {
      return card;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        card,
        Positioned.fill(child: CelebrationOverlay(celebration: celebration)),
      ],
    );
  }

  Widget _card() => GlassCard(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassPill(text: widget.pill),
          if (widget.stars != null) ...[
            const SizedBox(height: 16),
            StarRow(filled: widget.stars!),
          ],
          const SizedBox(height: 20),
          Text(
            widget.title,
            style: AppText.display,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            widget.message,
            style: AppText.body,
            textAlign: TextAlign.center,
          ),
          if (widget.onShowBoard case final onShowBoard?) ...[
            const SizedBox(height: 12),
            _smallButton(
              context.l10n.seeBoard,
              Icons.visibility_rounded,
              onShowBoard,
            ),
          ],
          if (widget.shareLabel != null && widget.onShare != null) ...[
            const SizedBox(height: 12),
            _smallButton(
              widget.shareLabel!,
              Icons.share_rounded,
              widget.onShare!,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _smallButton(String label, IconData icon, VoidCallback onPressed) =>
      TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accentMint,
          minimumSize: const Size(48, 48),
        ),
      );
}
