import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../ui/app_theme.dart';
import '../ui/wide_layout.dart';
import 'game_keys.dart';

/// Places the parts of a game screen: [header], [board] and [controls]
/// under each other, or in a wide window the board at full height with
/// the rest and the shortcuts in a panel beside it. The panel is on the
/// right, or on the left for left-handed players.
class GameFrame extends StatelessWidget {
  const GameFrame({
    super.key,
    required this.header,
    required this.board,
    required this.controls,
    required this.keys,
    required this.leftHanded,
    required this.cardOpen,
  });

  final Widget header;
  final Widget board;
  final Widget? controls;
  final List<KeyHelp> keys;
  final bool leftHanded;

  /// Whether a card covers the game: Tab then skips the buttons behind it.
  final bool cardOpen;

  /// Keeps the running game when the window crosses the wide size.
  static const Key _boardKey = ValueKey('board');

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final wide = hasSidePanel(window);
    return ExcludeFocus(
      excluding: cardOpen,
      child: Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        textDirection: leftHanded ? TextDirection.ltr : TextDirection.rtl,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.center,
        children: [
          if (wide)
            SidePanel(
              header: header,
              controls: controls,
              // A smaller window has no room for them.
              keys: isWideWindow(window) ? keys : const [],
            )
          else
            header,
          Expanded(
            key: _boardKey,
            child: Listener(
              onPointerDown: (_) => GameKeys.takeFocus(context),
              child: board,
            ),
          ),
          if (!wide) ?controls,
        ],
      ),
    );
  }
}

/// The panel beside the board: title and counters, the buttons of the
/// game, and the keyboard shortcuts at the bottom.
class SidePanel extends StatelessWidget {
  const SidePanel({
    super.key,
    required this.header,
    required this.controls,
    required this.keys,
  });

  final Widget header;
  final Widget? controls;
  final List<KeyHelp> keys;

  static const EdgeInsets _margin = EdgeInsets.all(12);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: sidePanelWidthIn(MediaQuery.sizeOf(context)),
    child: Padding(
      padding: _margin,
      // Without the blur of a GlassCard: it would cost every frame.
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: _content(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content() => Column(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Column(
        children: [
          Padding(padding: const EdgeInsets.only(top: 8), child: header),
          if (controls case final controls?)
            Padding(padding: const EdgeInsets.only(top: 24), child: controls),
        ],
      ),
      if (keys.isNotEmpty) ShortcutList(keys: keys),
    ],
  );
}

/// The keyboard shortcuts of a game, one per line.
class ShortcutList extends StatelessWidget {
  const ShortcutList({super.key, required this.keys});

  final List<KeyHelp> keys;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
    child: Column(
      spacing: 8,
      children: [for (final key in keys) _KeyLine(help: key)],
    ),
  );
}

class _KeyLine extends StatelessWidget {
  const _KeyLine({required this.help});

  final KeyHelp help;

  static const double _capMinWidth = 32;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Text(help.action(context.l10n), style: AppText.caption),
        ),
        const SizedBox(width: 12),
        Container(
          constraints: const BoxConstraints(minWidth: _capMinWidth),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.glassStrong,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Text(
            help.keys,
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: AppColors.text),
          ),
        ),
      ],
    ),
  );
}
