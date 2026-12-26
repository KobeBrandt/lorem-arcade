import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';

/// A shortcut every game shares.
enum GameCommand {
  back('Esc'),
  restart('R'),
  undo('Z'),
  hint('H'),
  rules('?');

  const GameCommand(this.keyName);

  final String keyName;

  KeyHelp get help => KeyHelp(keyName, _action);

  String _action(AppLocalizations l10n) => switch (this) {
    back => l10n.keyBack,
    restart => l10n.restart,
    undo => l10n.undo,
    hint => l10n.hintWord,
    rules => l10n.howToPlay,
  };

  /// The shortcut of [event], or null. "?" goes by its character: the key
  /// it sits on differs per keyboard layout.
  static GameCommand? of(KeyEvent event) {
    if (event.character == rules.keyName) return rules;
    return switch (event.logicalKey) {
      LogicalKeyboardKey.escape => back,
      LogicalKeyboardKey.keyR => restart,
      LogicalKeyboardKey.keyZ => undo,
      LogicalKeyboardKey.keyH => hint,
      _ => null,
    };
  }
}

/// One line of the shortcut list: [keys] and what they do.
class KeyHelp {
  const KeyHelp(this.keys, this.action);

  final String keys;
  final L10nText action;
}

/// Handles a key of the game itself, pressed ([down]) or let go. Returns
/// whether the game uses it.
typedef GameKeyHandler = bool Function(
  LogicalKeyboardKey key, {
  required bool down,
});

/// Listens to the keyboard for the game in [child].
class GameKeys extends StatefulWidget {
  const GameKeys({
    super.key,
    required this.session,
    required this.commands,
    required this.onGameKey,
    this.board,
    this.cardOpen = false,
    required this.child,
  });

  /// The game being played: a new one gets the keyboard back.
  final Object? session;
  final Map<GameCommand, VoidCallback> commands;
  final GameKeyHandler onGameKey;

  /// Focus of the board, where Tab can stop. Its keys go to the game too.
  final FocusNode? board;

  /// Whether a card covers the game. The keyboard comes back to the game
  /// when it opens and when it closes, not to a button behind it.
  final bool cardOpen;
  final Widget child;

  /// Gives the keyboard to the game around [context], away from a button.
  static void takeFocus(BuildContext context) =>
      context.findAncestorStateOfType<_GameKeysState>()?._focus.requestFocus();

  @override
  State<GameKeys> createState() => _GameKeysState();
}

class _GameKeysState extends State<GameKeys> {
  final FocusNode _focus = FocusNode(
    debugLabel: 'GameKeys',
    skipTraversal: true,
  );

  /// Game keys that are down, so their repeats do not scroll the page or
  /// move the focus.
  final Set<LogicalKeyboardKey> _held = {};

  @override
  void didUpdateWidget(GameKeys oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.session, oldWidget.session) ||
        widget.cardOpen != oldWidget.cardOpen) {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Ctrl+R and the like belong to the browser.
  bool get _hasModifier {
    final keyboard = HardwareKeyboard.instance;
    return keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return _onRelease(event.logicalKey);
    if (_hasModifier) return KeyEventResult.ignored;
    final command = widget.commands[GameCommand.of(event)];
    if (command != null) {
      if (event is KeyDownEvent) command();
      return KeyEventResult.handled;
    }
    // Space and the arrows belong to a button that has the focus.
    final onBoard =
        node.hasPrimaryFocus || (widget.board?.hasPrimaryFocus ?? false);
    if (!onBoard) return KeyEventResult.ignored;
    return _onGameKey(event);
  }

  KeyEventResult _onRelease(LogicalKeyboardKey key) {
    if (!_held.remove(key)) return KeyEventResult.ignored;
    widget.onGameKey(key, down: false);
    return KeyEventResult.handled;
  }

  KeyEventResult _onGameKey(KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyDownEvent && widget.onGameKey(key, down: true)) {
      _held.add(key);
    }
    return _held.contains(key)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: true,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: widget.child,
  );
}
