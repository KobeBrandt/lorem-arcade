import 'hub_game.dart';

/// The hub's games as shown: [sorted] (already in the selected sort)
/// narrowed to [filter] (null shows every kind) and to titles with a word
/// that starts with [query] (case ignored, see [titleMatches]), with
/// [favorites] first. Both groups
/// keep the order of [sorted].
List<HubGame> arrangeHub(
  List<HubGame> sorted, {
  Set<HubGame> favorites = const {},
  HubCategory? filter,
  String query = '',
}) {
  final matching = [
    for (final game in sorted)
      if ((filter == null || game.category == filter) &&
          titleMatches(game.title, query))
        game,
  ];
  return [
    ...matching.where(favorites.contains),
    ...matching.where((game) => !favorites.contains(game)),
  ];
}

/// Whether [query] (case ignored) starts at a word of [title]: 'ice'
/// finds Ice Push but not Dice Forge, and 'totter to' finds Totter Tower.
bool titleMatches(String title, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final t = title.toLowerCase();
  return t.startsWith(q) || t.contains(' $q');
}
