import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'backgrounds.dart';

/// Shared colors for the whole app (dark glass style).
/// The Flame game and the Flutter widgets both read from here.
abstract final class AppColors {
  // Background.
  static const Color bgDeep = Color(0xFF07070B);
  static const Color bgMid = Color(0xFF12101C);
  static const Color bgGlow = Color(0xFF2B2350);

  // Glass surfaces.
  static const Color glassFill = Color(0x14FFFFFF);
  static const Color glassFillLow = Color(0x08FFFFFF);
  static const Color glassBorder = Color(0x1FFFFFFF);
  static const Color glassStrong = Color(0x1AFFFFFF);
  static const Color well = Color(0xFF0D0C14);

  // Text.
  static const Color text = Color(0xFFFFFFFF);
  // 60% white: captions stay readable (above 4.5:1) on glass.
  static const Color textMuted = Color(0x99FFFFFF);
  static const Color textOnAccent = Color(0xFF14121F);

  // Accents.
  static const Color accentMint = Color(0xFFB8F5D6);
  static const Color accentLavender = Color(0xFFC9B8FF);
  static const Color danger = Color(0xFFFF5A6E);

  static const LinearGradient accentGradient = LinearGradient(
    colors: [accentMint, accentLavender],
  );

  /// Block colors: soft neon tones that glow on the dark background
  /// but stay clearly different from each other.
  static const List<Color> blocks = [
    Color(0xFFFF6FB5), // pink
    Color(0xFFFFD86B), // yellow
    Color(0xFF6FA8FF), // blue
    Color(0xFF6FE3B4), // green
    Color(0xFFFF9F6B), // orange
    Color(0xFFB49BFF), // purple
  ];
}

/// Colors of the materials that several games draw, so rock, water and
/// lava look the same everywhere.
abstract final class AppMaterials {
  static const Color rock = Color(0xFF5B5870);
  static const Color rockTop = Color(0xFF7A7690);
  static const Color earth = Color(0xFF3A3350);
  static const Color earthTop = Color(0xFF4A4163);
  static const Color water = Color(0xFF3FA9F5);
  static const Color waterDeep = Color(0xFF2479C9);
  static const Color waterTop = Color(0xFF9EE6FF);
  static const Color lava = Color(0xFFFF7A2A);
  static const Color lavaCore = Color(0xFFFFD06B);
}

abstract final class AppRadii {
  static const double card = 28;
  static const double tube = 16;
  static const double block = 8;
  static const double pill = 999;
}

abstract final class AppText {
  static const TextStyle title = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
  );
  static const TextStyle display = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    color: AppColors.text,
  );
  static const TextStyle body = TextStyle(
    fontSize: 16,
    color: AppColors.textMuted,
  );
  static const TextStyle caption = TextStyle(
    fontSize: 12,
    color: AppColors.textMuted,
  );
  static const TextStyle button = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textOnAccent,
  );
}

/// The app background: by default a dark background with a soft glow
/// from the bottom, or the unlocked background picked in Themes (see
/// [BackgroundScope]).
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: AppBackground(theme: BackgroundScope.of(context)),
    );
  }
}

/// Frosted glass card, same look as the board card in the game.
///
/// Inside a [BackdropGroup] the cards share one backdrop capture, so a
/// long list of cards that sit side by side blurs once instead of once
/// per card. Only group cards that do not overlap each other.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: BackdropFilter.grouped(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding ?? const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: AppColors.glassBorder),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.glassFill, AppColors.glassFillLow],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Circular glass icon button.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // The tooltip is the spoken label; the Tooltip itself stays out of
    // the semantics tree so it is not read twice.
    return Semantics(
      container: true,
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Material(
          color: AppColors.glassStrong,
          shape: const CircleBorder(
            side: BorderSide(color: AppColors.glassBorder),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, color: AppColors.text, size: 24),
            ),
          ),
        ),
      ),
    );
  }
}

EdgeInsets _buttonPadding(bool singleLine) =>
    EdgeInsets.symmetric(horizontal: singleLine ? 8 : 16, vertical: 12);

/// Centered text of a button, on one line when [singleLine].
class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel(
    this.label, {
    required this.style,
    required this.singleLine,
  });

  final String label;
  final TextStyle style;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: style,
      textAlign: TextAlign.center,
      maxLines: singleLine ? 1 : null,
    );
    return singleLine ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
  }
}

/// Full-width pill button with the accent gradient.
class AccentButton extends StatelessWidget {
  const AccentButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.singleLine = false,
  });

  final String label;
  final VoidCallback onPressed;

  /// Shrinks the label to one line instead of wrapping it, for a button
  /// that shares a row with others.
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.accentGradient,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            onTap: onPressed,
            // Grows with large text instead of clipping it.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: 56,
                minWidth: double.infinity,
              ),
              child: Padding(
                padding: _buttonPadding(singleLine),
                child: Center(
                  child: _ButtonLabel(
                    label,
                    style: AppText.button,
                    singleLine: singleLine,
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

/// Small glass pill label.
class GlassPill extends StatelessWidget {
  const GlassPill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.glassStrong,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.text,
        ),
      ),
    );
  }
}

/// Full-width pill button in glass, for the second choice next to an
/// [AccentButton].
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.singleLine = false,
  });

  final String label;
  final VoidCallback onPressed;

  /// See [AccentButton.singleLine].
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.glassStrong,
        shape: const StadiumBorder(
          side: BorderSide(color: AppColors.glassBorder),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: 56,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: _buttonPadding(singleLine),
              child: Center(
                child: _ButtonLabel(
                  label,
                  style: AppText.button.copyWith(color: AppColors.text),
                  singleLine: singleLine,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
