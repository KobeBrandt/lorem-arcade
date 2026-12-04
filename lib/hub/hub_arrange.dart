import 'hub_game.dart';

/// The hub's games as shown: [sorted] (already in the selected sort)
/// narrowed to [filter] (null shows every kind), with [favorites] first.
/// Both groups keep the order of [sorted].
List<HubGame> arrangeHub(
  List<HubGame> sorted, {
  Set<HubGame> favorites = const {},
  HubCategory? filter,
}) {
  final matching = [
    for (final game in sorted)
      if (filter == null || game.category == filter) game,
  ];
  return [
    ...matching.where(favorites.contains),
    ...matching.where((game) => !favorites.contains(game)),
  ];
}
