import 'star_stitch_level.dart';

/// What a tap or a drag step did.
enum StitchMove {
  /// The line grew by one star.
  linked,

  /// The line went back to an earlier star: one step back.
  steppedBack,

  /// A rule stopped the move: a numbered star out of order, or the end
  /// star before every other star.
  blocked,

  /// Nothing happened: empty sky, a star too far away, or the level is
  /// already won.
  ignored,
}

/// Stars for a won level: 3 without step backs, 2 for up to
/// [stitchTwoStarSteps], else 1.
int stitchStars(int stepBacks) {
  if (stepBacks <= 0) return 3;
  if (stepBacks <= stitchTwoStarSteps) return 2;
  return 1;
}

/// Most step backs that still give 2 stars.
const int stitchTwoStarSteps = 3;

/// The player's line on a [StitchLevel] and its rules. Free of Flame so
/// it can be tested on its own.
class StitchBoard {
  StitchBoard(this.level) : _path = [level.start];

  final StitchLevel level;

  /// The line so far, from the start star to its open end.
  final List<int> _path;

  /// Times the line went back.
  int stepBacks = 0;

  List<int> get path => List.unmodifiable(_path);

  /// The open end of the line.
  int get head => _path.last;

  int get linkedCount => _path.length;

  int get starCount => level.stars.length;

  bool isLinked(int cell) => _path.contains(cell);

  bool get solved => _path.length == starCount;

  /// The numbered star the line must reach next, or null when none is
  /// left.
  int? get nextNumber {
    for (final cell in level.numbered) {
      if (!_path.contains(cell)) return cell;
    }
    return null;
  }

  /// A tap on [cell]: a free star next to the line end joins the line,
  /// a linked star becomes the line end again (one step back).
  StitchMove tap(int cell) {
    if (_path.contains(cell)) return _backTo(cell);
    return _link(cell);
  }

  /// A drag over [cell]: it only links the next star or goes back one
  /// star, so a finger never cuts the line by accident.
  StitchMove dragOver(int cell) {
    if (_path.length > 1 && cell == _path[_path.length - 2]) {
      return _backTo(cell);
    }
    if (_path.contains(cell)) return StitchMove.ignored;
    return _link(cell);
  }

  /// Whether linking [cell] next is allowed by the rules: a numbered
  /// star only in its turn and the end star only as the last star.
  bool allowedNext(int cell) {
    final number = level.numberOf(cell);
    if (number > 0 && cell != nextNumber) return false;
    if (cell == level.end && _path.length != starCount - 1) return false;
    return true;
  }

  StitchMove _link(int cell) {
    if (solved || !level.stars.contains(cell)) return StitchMove.ignored;
    if (!level.adjacent(head, cell)) return StitchMove.ignored;
    if (!allowedNext(cell)) return StitchMove.blocked;
    _path.add(cell);
    return StitchMove.linked;
  }

  StitchMove _backTo(int cell) {
    if (solved || cell == head) return StitchMove.ignored;
    _path.removeRange(_path.indexOf(cell) + 1, _path.length);
    stepBacks++;
    return StitchMove.steppedBack;
  }
}
