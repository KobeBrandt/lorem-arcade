import '../progress.dart';
import 'hub_game.dart';

/// Quick taps in a row on the hub star pill that find Star Stitch.
const int secretTaps = 7;

/// Longest pause between two taps on the star pill that still counts as
/// quick. A single tap opens the star road after this pause.
const Duration secretTapGap = Duration(milliseconds: 400);

/// Whether [game] may show anywhere in the app: every game but a secret
/// one the player has not found yet.
bool hubGameUnlocked(HubGame game, Progress progress) => switch (game) {
  HubGame.mooMunch => progress.mooMunchUnlocked,
  HubGame.starStitch => progress.starStitchUnlocked,
  _ => true,
};
