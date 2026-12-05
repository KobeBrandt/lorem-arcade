import 'arcade_catalog.dart';

/// Short, readable codes for one level or one endless run of a hub game,
/// so a player can send it to a friend without any network.
///
/// A level code reads `LA-GLYPH-42-18`: the `LA` prefix, a word for the
/// game ([shareWords]), the level and two check characters. An endless
/// run of a game that takes a seed ([ArcadeGame.hasSeededRuns]) reads
/// `LA-DOUSE-RUN-48213-TP`, with the run's seed in place of the level.
///
/// Decoding ([decodeShareCode]) ignores case and accepts any separators,
/// and reads the code out of a whole pasted message. Digits and check
/// characters read `O` as 0 and `I` or `L` as 1; game words read 0 as
/// `O`, 1 as `I`, 5 as `S` and 8 as `B`. The check characters catch every
/// single wrong character and every swap of two neighbours.
class ShareCode {
  /// Level [level] (1-based) of [game].
  const ShareCode.level(this.game, int this.level) : runSeed = null;

  /// The endless run of [game] that [runSeed] picks.
  const ShareCode.run(this.game, int this.runSeed) : level = null;

  final ArcadeGame game;

  /// The shared level, or null for a run.
  final int? level;

  /// The seed of the shared endless run, or null for a level.
  final int? runSeed;

  bool get isRun => runSeed != null;

  @override
  bool operator ==(Object other) =>
      other is ShareCode &&
      other.game == game &&
      other.level == level &&
      other.runSeed == runSeed;

  @override
  int get hashCode => Object.hash(game, level, runSeed);

  @override
  String toString() => encodeShareCode(this);
}

/// Why a text is not a code that can be played.
enum ShareCodeError {
  /// Nothing in the text looks like a code.
  notACode,

  /// A character is wrong or missing: the check characters do not match.
  typo,

  /// The game word is not one of [shareWords].
  unknownGame,

  /// The level or seed is outside [minShareLevel] to [maxShareLevel] or
  /// 0 to [maxRunSeed].
  outOfRange,

  /// A run code for a game without seeded endless runs.
  noRuns,
}

/// Thrown by [decodeShareCode]; [message] is shown to the player.
class ShareCodeException implements Exception {
  const ShareCodeException(this.error, this.message);

  final ShareCodeError error;
  final String message;

  @override
  String toString() => 'ShareCodeException(${error.name}): $message';
}

/// Lowest and highest level a code can hold.
const int minShareLevel = 1;
const int maxShareLevel = 9999;

/// Highest seed a run code can hold: the endless games pick their seeds
/// below 2^20.
const int maxRunSeed = (1 << 20) - 1;

/// First token of every code.
const String sharePrefix = 'LA';

/// Token between the game word and the seed of a run code.
const String runToken = 'RUN';

/// Short word for each game in its codes. Letters only, so the numbers
/// that follow never run into them.
const Map<ArcadeGame, String> shareWords = {
  ArcadeGame.beadBelt: 'BEAD',
  ArcadeGame.cogClash: 'COG',
  ArcadeGame.gateDrop: 'GATE',
  ArcadeGame.shikaku: 'SHIKAKU',
  ArcadeGame.kings: 'KINGS',
  ArcadeGame.douse: 'DOUSE',
  ArcadeGame.loopTurn: 'LOOP',
  ArcadeGame.icePush: 'ICE',
  ArcadeGame.railLay: 'RAIL',
  ArcadeGame.isleLink: 'ISLE',
  ArcadeGame.arrowOut: 'ARROW',
  ArcadeGame.bankShot: 'BANK',
  ArcadeGame.diceForge: 'DICE',
  ArcadeGame.gridGuard: 'GRID',
  ArcadeGame.powerClimb: 'CLIMB',
  ArcadeGame.pinDrop: 'PIN',
  ArcadeGame.beamBend: 'BEAM',
  ArcadeGame.inkRamp: 'INK',
  ArcadeGame.totterTower: 'TOTTER',
  ArcadeGame.tileTray: 'TILE',
  ArcadeGame.digFlow: 'DIG',
  ArcadeGame.mergeMuster: 'MERGE',
  ArcadeGame.boltOut: 'BOLT',
  ArcadeGame.glyphGlow: 'GLYPH',
  ArcadeGame.spokeSpin: 'SPOKE',
  ArcadeGame.glowTown: 'TOWN',
  ArcadeGame.mooMunch: 'MOO',
  ArcadeGame.starStitch: 'STITCH',
};

/// Characters of the check: digits and letters without I, L, O and U,
/// which are easy to mix up (Crockford's base 32).
const String checkAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// The check is a hash of the code below this prime. A prime keeps
/// every single changed character and every neighbour swap visible.
const int _checkPrime = 1021;

/// Multiplier of the check hash per character.
const int _checkBase = 31;

/// The part of a code the check covers: `GLYPH-42` or `DOUSE-RUN-48213`.
String _body(ShareCode code) => code.isRun
    ? '${shareWords[code.game]}-$runToken-${code.runSeed}'
    : '${shareWords[code.game]}-${code.level}';

/// The two check characters of [body], for example `18`.
String shareCodeCheck(String body) {
  var hash = 0;
  for (final unit in body.codeUnits) {
    hash = (hash * _checkBase + unit) % _checkPrime;
  }
  final base = checkAlphabet.length;
  return '${checkAlphabet[hash ~/ base]}${checkAlphabet[hash % base]}';
}

/// The code for [code], for example `LA-GLYPH-42-18`. Throws an
/// [ArgumentError] for a level or seed no code can hold.
String encodeShareCode(ShareCode code) {
  final level = code.level;
  final seed = code.runSeed;
  if (level != null && (level < minShareLevel || level > maxShareLevel)) {
    throw ArgumentError.value(level, 'level', 'out of range');
  }
  if (seed != null && (seed < 0 || seed > maxRunSeed)) {
    throw ArgumentError.value(seed, 'runSeed', 'out of range');
  }
  final body = _body(code);
  return '$sharePrefix-$body-${shareCodeCheck(body)}';
}

/// One line to send with [code], for example `Try level 42 of Glyph Glow
/// in Lorem Arcade: LA-GLYPH-42-18 (hub, View menu, Play a code)`.
String shareMessage(ShareCode code) {
  final what = code.isRun
      ? 'this ${code.game.title} endless run'
      : 'level ${code.level} of ${code.game.title}';
  return 'Try $what in Lorem Arcade: ${encodeShareCode(code)} '
      '(hub, View menu, Play a code)';
}

/// Reads a code out of [text]: the code alone, with or without the `LA`
/// prefix, or a whole shared message. Throws a [ShareCodeException] with
/// a message for the player when it can not.
ShareCode decodeShareCode(String text) {
  final tokens = text
      .toUpperCase()
      .split(RegExp('[^A-Z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  final starts = [
    for (var i = 0; i < tokens.length; i++)
      if (tokens[i] == sharePrefix) i + 1,
  ];
  if (starts.isEmpty) return _decodeTokens(tokens);
  ShareCodeException? first;
  for (final start in starts) {
    try {
      return _decodeTokens(tokens.sublist(start));
    } on ShareCodeException catch (e) {
      first ??= e;
    }
  }
  throw first!;
}

/// Reads `GAME [RUN] NUMBER CHECK` from the start of [tokens]; later
/// tokens are ignored.
ShareCode _decodeTokens(List<String> tokens) {
  final run = tokens.length > 1 && tokens[1] == runToken;
  final needed = run ? 4 : 3;
  if (tokens.length < needed) {
    throw const ShareCodeException(
      ShareCodeError.notACode,
      'That is not a level code. A code looks like LA-GLYPH-42-18.',
    );
  }
  final word = _asLetters(tokens[0]);
  final game = _gameOf(word);
  final digits = _asDigits(tokens[needed - 2]);
  final number = int.tryParse(digits);
  final check = _asDigits(tokens[needed - 1]);
  // A leading zero is a typo too: the check covers the number as written.
  if (number == null || '$number' != digits) throw _typo;
  final code = run
      ? ShareCode.run(game, number)
      : ShareCode.level(game, number);
  if (check != shareCodeCheck(_body(code))) throw _typo;
  _checkRange(code);
  return code;
}

const ShareCodeException _typo = ShareCodeException(
  ShareCodeError.typo,
  'This code has a typo. Check it and try again.',
);

ArcadeGame _gameOf(String word) {
  for (final entry in shareWords.entries) {
    if (entry.value == word) return entry.key;
  }
  throw ShareCodeException(
    ShareCodeError.unknownGame,
    'There is no game called $word. Check the code for typos.',
  );
}

void _checkRange(ShareCode code) {
  final level = code.level;
  if (level != null && (level < minShareLevel || level > maxShareLevel)) {
    throw ShareCodeException(
      ShareCodeError.outOfRange,
      'Levels go from $minShareLevel to $maxShareLevel. '
      'Check the code for typos.',
    );
  }
  final seed = code.runSeed;
  if (seed == null) return;
  if (!code.game.hasSeededRuns) {
    throw ShareCodeException(
      ShareCodeError.noRuns,
      '${code.game.title} has no endless runs to share.',
    );
  }
  if (seed > maxRunSeed) {
    throw const ShareCodeException(
      ShareCodeError.outOfRange,
      'This run code is out of range. Check the code for typos.',
    );
  }
}

/// Reads letters typed as look-alike digits as letters.
String _asLetters(String token) => token
    .replaceAll('0', 'O')
    .replaceAll('1', 'I')
    .replaceAll('5', 'S')
    .replaceAll('8', 'B');

/// Reads digits typed as look-alike letters as digits.
String _asDigits(String token) =>
    token.replaceAll('O', '0').replaceAll('I', '1').replaceAll('L', '1');

/// A friendly message when [code] can not be played yet, else null: a
/// secret game in [lockedSecrets] only takes codes once it is found.
String? shareCodeBlocker(
  ShareCode code, {
  required Set<ArcadeGame> lockedSecrets,
}) {
  if (!lockedSecrets.contains(code.game)) return null;
  return 'This code is for a secret game you have not found yet. '
      'It works once you find it.';
}
