import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lets the Esc key go back one page, like the Back button of [child].
class EscapeToGoBack extends StatelessWidget {
  const EscapeToGoBack({super.key, required this.child});

  final Widget child;

  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) Navigator.of(context).maybePop();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    // Has the focus from the start, else no key arrives here.
    autofocus: true,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: (_, event) => _onKey(context, event),
    child: child,
  );
}
