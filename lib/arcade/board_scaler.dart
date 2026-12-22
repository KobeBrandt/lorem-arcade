import 'package:flutter/widgets.dart';

import '../ui/wide_layout.dart';

/// Draws [child] larger in a wide window. A game stops growing at its
/// [fullSize]; the room left over after that zooms the whole board, with
/// its text and tap targets. Elsewhere, or without a [fullSize], the
/// board is as large as its area.
class BoardScaler extends StatelessWidget {
  const BoardScaler({super.key, required this.fullSize, required this.child});

  final Size? fullSize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = isWideWindow(MediaQuery.sizeOf(context));
    final full = wide ? fullSize : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final scale = full == null ? 1.0 : boardScale(area, full);
        return FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(size: area / scale, child: child),
        );
      },
    );
  }
}
