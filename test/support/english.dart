import 'package:lorem_arcade/arcade/pass_and_play.dart';
import 'package:lorem_arcade/audio/music_track.dart';
import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/l10n/l10n.dart';
import 'package:lorem_arcade/settings.dart';

export 'package:lorem_arcade/l10n/l10n.dart';

/// The English names, as the tests see them on screen.
extension EnglishMode on GameMode {
  String get title => englishTexts.modeTitle(this);
}

extension EnglishTheme on BlockTheme {
  String get title => englishTexts.themeTitle(this);
}

extension EnglishBackground on BackgroundTheme {
  String get title => englishTexts.backgroundTitle(this);
}

extension EnglishPack on SoundPack {
  String get title => englishTexts.packTitle(this);
}

extension EnglishTrack on MusicTrack {
  String get title => englishTexts.trackTitle(this);
}

extension EnglishSeat on Seat {
  String get label => labelIn(englishTexts);
}

extension EnglishScore on TurnScore {
  String get summary => summaryIn(englishTexts);
}
