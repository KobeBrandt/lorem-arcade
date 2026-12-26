import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/share_code.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import 'support/english.dart';

/// Expects [decodeShareCode] to reject [text] with [error].
void _rejects(String text, ShareCodeError error) => expect(
  () => decodeShareCode(text),
  throwsA(
    isA<ShareCodeException>()
        .having((e) => e.error, 'error', error)
        .having((e) => e.message(englishTexts), 'message', isNotEmpty),
  ),
  reason: text,
);

/// Characters a player might type in a code.
const String _typed = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

void main() {
  const glyph42 = ShareCode.level(ArcadeGame.glyphGlow, 42);
  const douseRun = ShareCode.run(ArcadeGame.douse, 48213);

  group('encode', () {
    test('reads LA, the game word, the level or seed and a check', () {
      expect(encodeShareCode(glyph42), 'LA-GLYPH-42-18');
      expect(encodeShareCode(douseRun), 'LA-DOUSE-RUN-48213-TP');
      expect(glyph42.toString(), 'LA-GLYPH-42-18');
    });

    test('every game has its own letters-only word', () {
      expect(shareWords.keys.toSet(), ArcadeGame.values.toSet());
      expect(shareWords.values.toSet(), hasLength(ArcadeGame.values.length));
      for (final word in shareWords.values) {
        expect(word, matches(RegExp(r'^[A-Z]+$')));
        expect(word, isNot(sharePrefix));
        expect(word, isNot(runToken));
      }
    });

    test('check characters avoid I, L, O and U', () {
      for (final c in ['I', 'L', 'O', 'U']) {
        expect(checkAlphabet, isNot(contains(c)));
      }
      for (var level = 1; level <= 500; level++) {
        final check = shareCodeCheck('GLYPH-$level');
        expect(check, hasLength(2));
        expect(check.split('').every(checkAlphabet.contains), isTrue);
      }
    });

    test('a level or seed no code holds throws', () {
      for (final code in [
        const ShareCode.level(ArcadeGame.kings, 0),
        const ShareCode.level(ArcadeGame.kings, maxShareLevel + 1),
        const ShareCode.run(ArcadeGame.douse, -1),
        const ShareCode.run(ArcadeGame.douse, maxRunSeed + 1),
      ]) {
        expect(() => encodeShareCode(code), throwsArgumentError);
      }
    });

    test('the message names the game and level and holds the code', () {
      final line = shareMessage(glyph42, englishTexts);
      expect(line, contains('level 42 of Glyph Glow'));
      expect(line, contains('LA-GLYPH-42-18'));
      expect(line, isNot(contains('\n')));
      expect(
        shareMessage(douseRun, englishTexts),
        contains('Douse endless run'),
      );
    });
  });

  group('round trip', () {
    test('every game, first, middle and last level', () {
      for (final game in ArcadeGame.values) {
        for (final level in [minShareLevel, 7, 42, 120, maxShareLevel]) {
          final code = ShareCode.level(game, level);
          expect(decodeShareCode(encodeShareCode(code)), code);
        }
      }
    });

    test('runs of every game with seeded runs', () {
      for (final game in ArcadeGame.values.where((g) => g.hasSeededRuns)) {
        for (final seed in [0, 1, 999, 48213, maxRunSeed]) {
          final code = ShareCode.run(game, seed);
          expect(decodeShareCode(encodeShareCode(code)), code);
        }
      }
    });

    test('a whole shared message decodes', () {
      expect(decodeShareCode(shareMessage(glyph42, englishTexts)), glyph42);
      expect(decodeShareCode(shareMessage(douseRun, englishTexts)), douseRun);
    });
  });

  group('lenient reading', () {
    test('any case, spaces or other separators, with or without LA', () {
      for (final text in [
        'la-glyph-42-18',
        'La Glyph 42 18',
        '  LA_GLYPH.42/18  ',
        'GLYPH-42-18',
        'glyph 42 18',
      ]) {
        expect(decodeShareCode(text), glyph42, reason: text);
      }
      expect(decodeShareCode('la douse run 48213 tp'), douseRun);
    });

    test('look-alike characters read as what they look like', () {
      // O for 0 and I or L for 1 in numbers and checks.
      const kings10 = ShareCode.level(ArcadeGame.kings, 10);
      final check = encodeShareCode(kings10).split('-').last;
      expect(decodeShareCode('LA-KINGS-IO-$check'), kings10);
      expect(decodeShareCode('la-kings-lo-$check'), kings10);
      // 0 for O, 1 for I, 5 for S and 8 for B in game words.
      expect(decodeShareCode('LA-D0U5E-RUN-48213-TP'), douseRun);
      expect(
        decodeShareCode(
          encodeShareCode(const ShareCode.level(ArcadeGame.beadBelt, 3))
              .replaceFirst('BEAD', '8EAD'),
        ),
        const ShareCode.level(ArcadeGame.beadBelt, 3),
      );
    });

    test('a later LA in the text is tried when the first is no code', () {
      expect(decodeShareCode('LA LA-GLYPH-42-18'), glyph42);
    });
  });

  group('typos', () {
    test('every single wrong character in the level and check is caught', () {
      for (final code in [glyph42, douseRun]) {
        final text = encodeShareCode(code);
        final start = text.indexOf(RegExp(r'\d'));
        for (var i = start; i < text.length; i++) {
          if (text[i] == '-') continue;
          for (final c in _typed.split('')) {
            if (c == text[i]) continue;
            final changed = text.replaceRange(i, i + 1, c);
            try {
              // A look-alike (O for 0) may still read the same code.
              expect(decodeShareCode(changed), code, reason: changed);
            } on ShareCodeException catch (e) {
              expect(e.error, isNot(ShareCodeError.notACode));
            }
          }
        }
      }
    });

    test('a wrong letter in the game word is caught', () {
      _rejects(
        'LA-GLYPH-42-18'.replaceFirst('GLYPH', 'GLYPT'),
        ShareCodeError.unknownGame,
      );
      // KINGS and PIN share no code: a wrong word with a good check for
      // the old word is a typo or an unknown game, never another game.
      final kings = encodeShareCode(const ShareCode.level(ArcadeGame.kings, 5));
      expect(
        () => decodeShareCode(kings.replaceFirst('KINGS', 'PIN')),
        throwsA(isA<ShareCodeException>()),
      );
    });

    test('every swap of two neighbouring characters is caught', () {
      for (final code in [
        const ShareCode.level(ArcadeGame.glyphGlow, 1234),
        douseRun,
      ]) {
        final text = encodeShareCode(code);
        for (var i = 3; i < text.length - 1; i++) {
          if (text[i] == text[i + 1]) continue;
          final swapped =
              text.substring(0, i) +
              text[i + 1] +
              text[i] +
              text.substring(i + 2);
          expect(
            () => decodeShareCode(swapped),
            throwsA(isA<ShareCodeException>()),
            reason: swapped,
          );
        }
      }
    });

    test('a leading zero or a missing digit is a typo', () {
      _rejects('LA-GLYPH-042-18', ShareCodeError.typo);
      _rejects('LA-GLYPH-4-18', ShareCodeError.typo);
      _rejects('LA-GLYPH-42-1', ShareCodeError.typo);
      _rejects('LA-GLYPH-4X-18', ShareCodeError.typo);
    });
  });

  group('rejected codes', () {
    test('text without a code', () {
      _rejects('', ShareCodeError.notACode);
      _rejects('hello', ShareCodeError.notACode);
      _rejects('LA-GLYPH', ShareCodeError.notACode);
    });

    test('an unknown game', () {
      final body = 'CHESS-4';
      _rejects('LA-$body-${shareCodeCheck(body)}', ShareCodeError.unknownGame);
    });

    test('a level out of range, even with a good check', () {
      for (final level in [0, maxShareLevel + 1, 123456]) {
        final body = 'GLYPH-$level';
        _rejects('LA-$body-${shareCodeCheck(body)}', ShareCodeError.outOfRange);
      }
    });

    test('a seed out of range', () {
      final body = 'DOUSE-$runToken-${maxRunSeed + 1}';
      _rejects('LA-$body-${shareCodeCheck(body)}', ShareCodeError.outOfRange);
    });

    test('a run of a game without seeded runs', () {
      for (final game in ArcadeGame.values.where((g) => !g.hasSeededRuns)) {
        final body = '${shareWords[game]}-$runToken-7';
        _rejects('LA-$body-${shareCodeCheck(body)}', ShareCodeError.noRuns);
      }
    });
  });

  group('Moo Munch', () {
    const moo = ShareCode.level(ArcadeGame.mooMunch, 3);

    test('its codes decode but wait until it is unlocked', () {
      expect(decodeShareCode(encodeShareCode(moo)), moo);
      expect(
        shareCodeBlocker(moo, lockedSecrets: {ArcadeGame.mooMunch}),
        isNotNull,
      );
      expect(shareCodeBlocker(moo, lockedSecrets: const {}), isNull);
    });

    test('other games never wait', () {
      expect(
        shareCodeBlocker(glyph42, lockedSecrets: {ArcadeGame.mooMunch}),
        isNull,
      );
    });
  });

  test('games with seeded runs play exactly the seed of the setup', () {
    for (final game in ArcadeGame.values.where((g) => g.hasEndless)) {
      final run = game.createEndless!(
        const ArcadeSetup(
          level: 1,
          style: BlockStyle(palette: AppColors.blocks),
          haptics: false,
          runSeed: 4242,
        ),
      );
      expect(
        run.runSeed,
        game.hasSeededRuns ? 4242 : isNull,
        reason: game.name,
      );
    }
  });
}
