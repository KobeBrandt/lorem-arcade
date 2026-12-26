import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'app_theme.dart';
import 'escape_to_go_back.dart';

/// Widest a page column gets, so wide (landscape tablet) screens keep a
/// readable centered column.
const double maxPageWidth = 560;

/// List padding that keeps the content at most [maxPageWidth] wide and
/// centered in [width].
EdgeInsets pagePadding(double width) {
  final side = width > maxPageWidth + 32 ? (width - maxPageWidth) / 2 : 16.0;
  return EdgeInsets.fromLTRB(side, 16, side, 24);
}

/// Full screen page in the dark glass style: back button, title and a
/// scrolling list of [children].
class GlassPage extends StatelessWidget {
  const GlassPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgDeep,
      body: Stack(
        children: [
          const GlowBackground(),
          EscapeToGoBack(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => ListView(
                  padding: pagePadding(constraints.maxWidth),
                  children: [
                    GlassHeader(title: title),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Back button and title above a page.
class GlassHeader extends StatelessWidget {
  const GlassHeader({super.key, required this.title});

  final String title;

  /// Shrinks with large text on a small phone, so it is always complete.
  Widget _title() => Semantics(
    container: true,
    header: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(title, style: AppText.display, maxLines: 1),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Row(
      children: [
        const PageBackButton(),
        const SizedBox(width: 16),
        Expanded(child: _title()),
      ],
    ),
  );
}

/// The Back button at the top left of a page.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key});

  @override
  Widget build(BuildContext context) => RoundIconButton(
    icon: Icons.arrow_back_rounded,
    tooltip: context.l10n.back,
    onPressed: () => Navigator.of(context).pop(),
  );
}

/// Row of [max] star icons, the first [filled] of them filled.
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.filled, this.max = 3, this.size});

  final int filled;
  final int max;
  final double? size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.starsOfMax(filled, max),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < max; i++)
              Icon(
                i < filled ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size ?? 40,
                color: i < filled ? starColor : AppColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

const Color starColor = Color(0xFFFFD86B);

/// Small pill with a star icon and a count. With [onTap] it is a button
/// (the hub opens the star road with it).
class StarCountPill extends StatelessWidget {
  const StarCountPill({super.key, required this.stars, this.onTap});

  final int stars;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = _pill();
    if (onTap == null) {
      return Semantics(
        label: context.l10n.starCount(stars),
        child: ExcludeSemantics(child: pill),
      );
    }
    return Semantics(
      container: true,
      button: true,
      label: context.l10n.starCount(stars),
      hint: context.l10n.openStarRoad,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: kMinInteractiveDimension,
              minHeight: kMinInteractiveDimension,
            ),
            child: Align(widthFactor: 1, heightFactor: 1, child: pill),
          ),
        ),
      ),
    );
  }

  Widget _pill() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.glassStrong,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      border: Border.all(color: AppColors.glassBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, color: starColor, size: 18),
        const SizedBox(width: 4),
        Text(
          '$stars',
          style: AppText.caption.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
        if (onTap != null)
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
            size: 18,
          ),
      ],
    ),
  );
}
