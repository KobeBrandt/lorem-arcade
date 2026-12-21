import 'package:flutter/widgets.dart';

/// A card that covers the game: screen readers find only the card, and
/// say [label] when it opens.
class ModalCard extends StatelessWidget {
  const ModalCard({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlockSemantics(
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: child,
    ),
  );
}
