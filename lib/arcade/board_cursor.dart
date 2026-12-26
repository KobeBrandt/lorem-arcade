import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/focus_ring.dart';
import 'arcade_level_game.dart';
import 'game_keys.dart';

/// Plays a turn-based board with keys: the arrows walk over the spots a
/// screen reader can tap, Enter or Space taps the marked one.
class BoardCursor {
  static final List<KeyHelp> help = [
    KeyHelp('← ↑ ↓ →', (l) => l.keyChoose),
    KeyHelp('Enter', (l) => l.keyTap),
  ];

  static final Map<LogicalKeyboardKey, Offset> _directions = {
    LogicalKeyboardKey.arrowUp: Offset(0, -1),
    LogicalKeyboardKey.arrowDown: Offset(0, 1),
    LogicalKeyboardKey.arrowLeft: Offset(-1, 0),
    LogicalKeyboardKey.arrowRight: Offset(1, 0),
  };

  static final Set<LogicalKeyboardKey> _tapKeys = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.select,
  };

  static final Set<LogicalKeyboardKey> _holdKeys = {
    LogicalKeyboardKey.backspace,
    LogicalKeyboardKey.delete,
  };

  /// The marked spot, or null while the cursor is hidden.
  final ValueNotifier<Rect?> spot = ValueNotifier(null);

  /// Where the cursor was before it was hidden.
  Rect? _last;

  void dispose() => spot.dispose();

  /// Marks the last spot again, or the first one.
  void show(ArcadeLevelGame game) => _mark(_current(_spots(game))?.rect);

  void hide() => spot.value = null;

  /// Forgets the spot: another board opens.
  void reset() {
    _last = null;
    hide();
  }

  /// Moves the mark along with the board.
  void follow(ArcadeLevelGame game) {
    if (spot.value != null) show(game);
  }

  /// Handles [key] on the board of [game]. Returns whether it is one of
  /// the keys of the cursor.
  bool handleKey(ArcadeLevelGame game, LogicalKeyboardKey key) {
    final direction = _directions[key];
    final isTap = _tapKeys.contains(key);
    if (direction == null && !isTap && !_holdKeys.contains(key)) return false;
    final spots = _spots(game);
    final current = _current(spots);
    if (current == null) return false;
    if (spot.value == null) {
      // The first key only shows where the cursor is.
      _mark(current.rect);
    } else if (direction != null) {
      _mark(nextSpot(spots, current, direction).rect);
    } else {
      isTap ? current.onTap!() : current.onLongPress?.call();
      follow(game);
    }
    return true;
  }

  void _mark(Rect? rect) {
    spot.value = rect;
    if (rect != null) _last = rect;
  }

  static List<ArcadeSemanticsNode> _spots(ArcadeLevelGame game) => [
    for (final node in game.semanticsNodes)
      if (node.onTap != null) node,
  ];

  /// The spot nearest to the last one: the board may have changed.
  ArcadeSemanticsNode? _current(List<ArcadeSemanticsNode> spots) {
    final last = _last;
    if (spots.isEmpty || last == null) return spots.firstOrNull;
    double distance(ArcadeSemanticsNode node) =>
        (node.rect.center - last.center).distanceSquared +
        (node.rect.size == last.size ? 0 : _otherSize);
    return spots.reduce((a, b) => distance(b) < distance(a) ? b : a);
  }

  /// Tells two spots with the same center apart.
  static const double _otherSize = 0.5;

  /// How much worse a step aside is than a step ahead.
  static const double _asideWeight = 3;

  /// Smallest distance (px) that counts as a step.
  static const double _minStep = 1;

  /// The spot of [spots] an arrow key goes to from [from]: the nearest one
  /// in [direction]. At the end of a row, left and right go on to the row
  /// before or after, so every spot can be reached.
  static ArcadeSemanticsNode nextSpot(
    List<ArcadeSemanticsNode> spots,
    ArcadeSemanticsNode from,
    Offset direction,
  ) {
    final forward = direction.dx + direction.dy > 0;
    final start = spots.indexOf(from);
    ArcadeSemanticsNode? best;
    var bestCost = double.infinity;
    for (final (i, node) in spots.indexed) {
      final step = node.rect.center - from.rect.center;
      // On the same place: later ones are forward, earlier ones back.
      final same = step.distance < _minStep;
      final cost = same
          ? (i != start && (i > start) == forward ? 0.0 : double.infinity)
          : _cost(step, direction);
      if (cost >= bestCost) continue;
      best = node;
      bestCost = cost;
    }
    if (best != null) return best;
    return direction.dx == 0 ? from : _inReadingOrder(spots, from, forward);
  }

  /// Added to a step up or down that goes more to the side than ahead, so
  /// it only counts when there is no other.
  static const double _sidewaysCost = 100000;

  /// How far [step] is in [direction], or infinity when it is no way ahead.
  static double _cost(Offset step, Offset direction) {
    final ahead = step.dx * direction.dx + step.dy * direction.dy;
    final aside = (step.dx * direction.dy + step.dy * direction.dx).abs();
    if (ahead < _minStep) return double.infinity;
    final cost = ahead + aside * _asideWeight;
    if (ahead >= aside) return cost;
    return direction.dx == 0 ? cost + _sidewaysCost : double.infinity;
  }

  /// The spot after [from], or the one before it, row by row.
  static ArcadeSemanticsNode _inReadingOrder(
    List<ArcadeSemanticsNode> spots,
    ArcadeSemanticsNode from,
    bool forward,
  ) {
    final rows = [...spots]
      ..sort((a, b) {
        final (p, q) = (a.rect.center, b.rect.center);
        final down = p.dy.compareTo(q.dy);
        return down != 0 ? down : p.dx.compareTo(q.dx);
      });
    final next = rows.indexOf(from) + (forward ? 1 : -1);
    return next < 0 || next >= rows.length ? from : rows[next];
  }
}

/// Draws the ring of [cursor] over the board. Takes no touches.
class BoardCursorView extends StatelessWidget {
  const BoardCursorView({super.key, required this.cursor});

  final BoardCursor cursor;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: FocusRingPainter.inside(cursor.spot),
      child: const SizedBox.expand(),
    ),
  );
}
