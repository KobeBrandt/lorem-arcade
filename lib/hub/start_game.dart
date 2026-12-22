import '../progress.dart';
import 'hub_game.dart';
import 'hub_secrets.dart';

/// Query parameter of the web build that names the game to open, as in
/// `/app/?game=kings`. Its value is a [HubGame.id].
const String startGameParameter = 'game';

/// The game [uri] asks to open, or null when it names none, an unknown
/// one or a secret game the player has not found yet.
HubGame? startGameFrom(Uri uri, Progress progress) {
  final id = uri.queryParameters[startGameParameter];
  final game = id == null ? null : HubGame.byId(id);
  return game != null && hubGameUnlocked(game, progress) ? game : null;
}
