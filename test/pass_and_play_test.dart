import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/pass_and_play.dart';

import 'support/english.dart';

void main() {
  group('Seat', () {
    test('names the players and finds the other one', () {
      expect(Seat.one.label, 'Player 1');
      expect(Seat.two.label, 'Player 2');
      expect(Seat.one.other, Seat.two);
      expect(Seat.two.other, Seat.one);
    });
  });

  group('Turn scores', () {
    test('the higher score wins, equal scores tie', () {
      expect(const PointsScore(42).against(const PointsScore(38)), 1);
      expect(const PointsScore(38).against(const PointsScore(42)), -1);
      expect(const PointsScore(40).against(const PointsScore(40)), 0);
      expect(const PointsScore(42).summary, 'Score 42');
    });

    test('fewer slips win, even when slower', () {
      const careful = SolveRun(slips: 0, tenths: 900);
      const quick = SolveRun(slips: 1, tenths: 300);
      expect(careful.against(quick), greaterThan(0));
      expect(quick.against(careful), lessThan(0));
    });

    test('with as many slips the quicker solve wins', () {
      const quick = SolveRun(slips: 2, tenths: 412);
      const slow = SolveRun(slips: 2, tenths: 413);
      expect(quick.against(slow), greaterThan(0));
      expect(slow.against(quick), lessThan(0));
      expect(quick.against(const SolveRun(slips: 2, tenths: 412)), 0);
    });

    test('a timed solve keeps whole tenths, so equal readings tie', () {
      final a = SolveRun.timed(slips: 0, seconds: 41.36);
      final b = SolveRun.timed(slips: 0, seconds: 41.31);
      expect(a.tenths, 413);
      expect(a.against(b), 0);
      expect(a.summary, '0 slips · 41.3 s');
      expect(
        SolveRun.timed(slips: 1, seconds: 62.5).summary,
        '1 slip · 1:02.5',
      );
    });

    test('formats tenths of a second', () {
      expect(formatTenths(0), '0.0 s');
      expect(formatTenths(425), '42.5 s');
      expect(formatTenths(599), '59.9 s');
      expect(formatTenths(600), '1:00.0');
      expect(formatTenths(625), '1:02.5');
    });
  });

  group('TurnMatch', () {
    test('player 1 plays first, then player 2, then it is over', () {
      final match = TurnMatch();
      expect(match.next, Seat.one);
      match.record(const PointsScore(30));
      expect(match.next, Seat.two);
      expect(match.over, isFalse);
      expect(match.winner, isNull);
      match.record(const PointsScore(35));
      expect(match.over, isTrue);
      expect(match.next, isNull);
      expect(match.winner, Seat.two);
      expect(match.resultOf(Seat.one)!.summary, 'Score 30');
    });

    test('equal results are a draw', () {
      final match = TurnMatch()
        ..record(const SolveRun(slips: 1, tenths: 200))
        ..record(const SolveRun(slips: 1, tenths: 200));
      expect(match.winner, isNull);
      expect(match.tied, isTrue);
    });

    test('a third result is ignored', () {
      final match = TurnMatch()
        ..record(const PointsScore(10))
        ..record(const PointsScore(5))
        ..record(const PointsScore(99));
      expect(match.resultOf(Seat.two)!.summary, 'Score 5');
      expect(match.winner, Seat.one);
    });

    test('a rematch clears the results and lets the other player start', () {
      final match = TurnMatch()
        ..record(const PointsScore(10))
        ..record(const PointsScore(5))
        ..rematch();
      expect(match.over, isFalse);
      expect(match.resultOf(Seat.one), isNull);
      expect(match.next, Seat.two);
      match
        ..record(const PointsScore(8))
        ..record(const PointsScore(12));
      // Results stay with their seats whoever went first.
      expect(match.resultOf(Seat.two)!.summary, 'Score 8');
      expect(match.winner, Seat.one);
    });
  });

  group('BestOfMatch', () {
    test('the starter changes every round', () {
      final match = BestOfMatch();
      expect(match.round, 1);
      expect(match.starter, Seat.one);
      match.winRound(Seat.two);
      expect(match.round, 2);
      expect(match.starter, Seat.two);
      match.winRound(Seat.two);
      expect(match.over, isTrue);
      expect(match.winner, Seat.two);
    });

    test('a 1 to 1 goes to a third round', () {
      final match = BestOfMatch()
        ..winRound(Seat.one)
        ..winRound(Seat.two);
      expect(match.over, isFalse);
      expect(match.round, 3);
      expect(match.starter, Seat.one);
      match.winRound(Seat.one);
      expect(match.winner, Seat.one);
      expect(match.winsOf(Seat.one), 2);
      expect(match.winsOf(Seat.two), 1);
      expect(match.round, match.maxRounds);
    });

    test('rounds after the end are ignored, a reset starts over', () {
      final match = BestOfMatch()
        ..winRound(Seat.one)
        ..winRound(Seat.one)
        ..winRound(Seat.two);
      expect(match.winsOf(Seat.two), 0);
      match.reset();
      expect(match.over, isFalse);
      expect(match.round, 1);
      expect(match.winsOf(Seat.one), 0);
    });
  });
}
