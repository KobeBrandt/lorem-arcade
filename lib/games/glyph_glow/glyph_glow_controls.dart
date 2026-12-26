import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'glyph_glow_game.dart';
import 'glyph_glow_model.dart';

/// The tool row under the board: one button per ink and a cross, the
/// cross first for left-handed players. The tool in hand has a mint ring.
class GlyphGlowControls extends StatelessWidget {
  const GlyphGlowControls({super.key, required this.game});

  final GlyphGlowGame game;

  /// Side of one tool button; above the 48 dp touch minimum.
  static const double _size = 52;

  /// Space between two tool buttons.
  static const double _gap = 18;

  @override
  Widget build(BuildContext context) {
    final inks = game.puzzle.inks;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: ValueListenableBuilder<int>(
        valueListenable: game.tool,
        builder: (context, tool, _) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: handed([
              for (var ink = 1; ink <= inks; ink++) ...[
                _ToolButton(
                  label: inks == 1
                      ? context.l10n.lightButton
                      : 'Ink ${game.inkShape(ink)}',
                  caption: inks == 1
                      ? context.l10n.lightButton
                      : game.inkShape(ink),
                  selected: tool == ink,
                  size: _size,
                  onTap: () => game.pickTool(ink),
                  child: _InkSwatch(game: game, ink: ink),
                ),
                const SizedBox(width: _gap),
              ],
              _ToolButton(
                label: context.l10n.crossButton,
                caption: context.l10n.crossButton,
                selected: tool == glyphBlank,
                size: _size,
                onTap: () => game.pickTool(glyphBlank),
                child: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textMuted,
                  size: 26,
                ),
              ),
            ], leftHanded: game.setup.leftHanded),
          ),
        ),
      ),
    );
  }
}

/// One round glass tool button with a caption under it.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.label,
    required this.caption,
    required this.selected,
    required this.size,
    required this.onTap,
    required this.child,
  });

  final String label;
  final String caption;
  final bool selected;
  final double size;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ring = selected ? AppColors.accentMint : AppColors.glassBorder;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: selected ? AppColors.glassStrong : AppColors.glassFill,
            shape: CircleBorder(
              side: BorderSide(color: ring, width: selected ? 2.5 : 1),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: size,
                height: size,
                child: Center(child: child),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // The button already says it.
          ExcludeSemantics(
            child: Text(
              caption,
              style: AppText.caption.copyWith(
                color: selected ? AppColors.text : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small glowing square in an ink's color, with its shape when the
/// level has more than one ink.
class _InkSwatch extends StatelessWidget {
  const _InkSwatch({required this.game, required this.ink});

  final GlyphGlowGame game;
  final int ink;

  static const double _side = 24;

  @override
  Widget build(BuildContext context) {
    final palette = game.setup.style.palette;
    final index = glyphPaletteIndex(ink);
    final showShape = game.puzzle.inks > 1 && game.setup.style.showShapes;
    return CustomPaint(
      size: const Size.square(_side),
      painter: _SwatchPainter(
        color: palette[index % palette.length],
        shape: showShape ? index : null,
      ),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter({required this.color, this.shape});

  final Color color;

  /// Color id whose shape goes on top, or null for none.
  final int? shape;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rounded = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.width * 0.25),
    );
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = color.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(rounded, Paint()..color = color);
    final id = shape;
    if (id == null) return;
    drawColorSymbol(
      canvas,
      id,
      rect.center,
      size.width * 0.5,
      Paint()..color = symbolColorOn(color),
    );
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.color != color || old.shape != shape;
}
