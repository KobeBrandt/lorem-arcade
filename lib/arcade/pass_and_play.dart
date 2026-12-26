/// Rules of local two-player games, without Flutter: two people share one
/// phone and take turns. Nothing of a two-player match is saved.
library;

import '../l10n/l10n.dart';

/// One of the two players at the phone.
enum Seat {
  one,
  two;

  /// Friendly name: 'Player 1' or 'Player 2'.
  String labelIn(AppLocalizations l10n) => l10n.seatName(index + 1);

  /// The other player.
  Seat get other => this == one ? two : one;
}

/// One player's result of a turn, to compare with the other player's.
abstract class TurnScore {
  const TurnScore();

  /// Positive when this result beats [other], negative when it loses and
  /// 0 for a tie. [other] is always the same kind of score.
  int against(covariant TurnScore other);

  /// A short line for the result card, for example 'Score 42'.
  String summaryIn(AppLocalizations l10n);
}

/// A game that one player plays as a whole turn of a [TurnMatch]: once
/// its result is set, [turnScore] is that player's result.
abstract interface class TurnGame {
  TurnScore get turnScore;
}

/// A game that plays one round of a [BestOfMatch]: once its result is
/// set, [roundLoser] is the player who lost the round.
abstract interface class RoundGame {
  Seat? get roundLoser;
}

/// Points of a scored turn: the higher score wins.
class PointsScore extends TurnScore {
  const PointsScore(this.points);

  final int points;

  @override
  int against(PointsScore other) => points.compareTo(other.points);

  @override
  String summaryIn(AppLocalizations l10n) => l10n.scoreIs(points);
}

/// Says a count in words, such as '2 slips'.
typedef CountText = String Function(AppLocalizations l10n, int count);

String slipsIn(AppLocalizations l10n, int count) => l10n.slipCount(count);

String mistakesIn(AppLocalizations l10n, int count) => l10n.mistakeCount(count);

String tapsIn(AppLocalizations l10n, int count) => l10n.tapCount(count);

/// One player's solve of a puzzle: what counts against it and the time
/// taken.
class SolveRun extends TurnScore {
  const SolveRun({
    required this.slips,
    required this.tenths,
    this.countIn = slipsIn,
  });

  /// [seconds] rounded down to tenths, as the result card shows them, so
  /// two times that read the same are a tie.
  SolveRun.timed({
    required this.slips,
    required double seconds,
    this.countIn = slipsIn,
  }) : tenths = (seconds * 10).floor();

  /// Wrong moves, or every tap in a game without wrong moves.
  final int slips;

  /// Says how many [slips] there are: '2 slips' or '2 mistakes'.
  final CountText countIn;

  /// Time taken, in tenths of a second.
  final int tenths;

  /// Fewer slips win; with as many slips, the quicker solve wins.
  @override
  int against(SolveRun other) {
    if (slips != other.slips) return other.slips.compareTo(slips);
    return other.tenths.compareTo(tenths);
  }

  @override
  String summaryIn(AppLocalizations l10n) =>
      '${countIn(l10n, slips)} · ${formatTenths(tenths)}';
}

/// [tenths] of a second as '42.5 s' or '1:02.5'.
String formatTenths(int tenths) {
  final seconds = tenths ~/ 10;
  final rest = tenths % 10;
  if (seconds < 60) return '$seconds.$rest s';
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '${seconds ~/ 60}:$s.$rest';
}

/// A match where each player plays the same puzzle once, [first] before
/// the other, and their results are compared.
class TurnMatch {
  TurnMatch({this.first = Seat.one});

  /// The player who plays first. A rematch swaps it, see [rematch].
  Seat first;

  final Map<Seat, TurnScore> _results = {};

  /// The player whose turn is next, or null once both have played.
  Seat? get next => switch (_results.length) {
    0 => first,
    1 => first.other,
    _ => null,
  };

  bool get over => next == null;

  /// The result of [seat], or null before its turn ended.
  TurnScore? resultOf(Seat seat) => _results[seat];

  /// Ends the turn of [next] with [result]. Ignored once [over].
  void record(TurnScore result) {
    final seat = next;
    if (seat != null) _results[seat] = result;
  }

  /// The winner once [over], or null for a tie (and before the end).
  Seat? get winner {
    if (!over) return null;
    final order = _results[Seat.one]!.against(_results[Seat.two]!);
    if (order == 0) return null;
    return order > 0 ? Seat.one : Seat.two;
  }

  /// True once [over] without a winner.
  bool get tied => over && winner == null;

  /// Forgets both results and lets the other player go first.
  void rematch() {
    _results.clear();
    first = first.other;
  }
}

/// A best-of match: rounds go on until one player has [roundsToWin]
/// rounds. Every round has a winner; [Seat.one] starts the odd rounds,
/// [Seat.two] the even ones.
class BestOfMatch {
  BestOfMatch({this.roundsToWin = 2});

  /// Rounds a player needs; 2 makes a best of three.
  final int roundsToWin;

  final List<int> _wins = [0, 0];

  /// The round being played, from 1.
  int round = 1;

  /// Most rounds a match can take.
  int get maxRounds => roundsToWin * 2 - 1;

  /// Rounds [seat] has won.
  int winsOf(Seat seat) => _wins[seat.index];

  /// The player who starts the current round.
  Seat get starter => round.isOdd ? Seat.one : Seat.two;

  bool get over => _wins.any((w) => w >= roundsToWin);

  /// The match winner, or null while it runs.
  Seat? get winner {
    if (!over) return null;
    return _wins[0] >= roundsToWin ? Seat.one : Seat.two;
  }

  /// [seat] won the current round; the next one starts unless [over].
  void winRound(Seat seat) {
    if (over) return;
    _wins[seat.index]++;
    if (!over) round++;
  }

  /// Back to round 1 at 0 to 0, for a rematch.
  void reset() {
    _wins
      ..[0] = 0
      ..[1] = 0;
    round = 1;
  }
}
