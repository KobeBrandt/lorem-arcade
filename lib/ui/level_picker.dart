import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'app_theme.dart';
import 'glass_page.dart';

/// Losses in a row on one level before the game offers to skip it. A
/// skipped level stays open in the level picker.
const int skipAfterFails = 3;

/// Stars of one level, from 0 (not won) to 3.
typedef LevelStars = int Function(int level);

/// Opens a sheet with every level from 1 to [reached] and its stars, so
/// an earlier level can be played again for more stars. Returns the
/// picked level, or null when the sheet was closed.
Future<int?> showLevelPicker(
  BuildContext context, {
  required String title,
  required int reached,
  required int current,
  required LevelStars starsOf,
  List<int> startLevels = const [],
}) => showModalBottomSheet<int>(
  context: context,
  backgroundColor: AppColors.bgMid,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => LevelPicker(
    title: title,
    reached: reached,
    current: current,
    starsOf: starsOf,
    startLevels: startLevels,
    onPick: (level) => Navigator.of(context).pop(level),
  ),
);

/// The body of [showLevelPicker]: a title and a grid of level tiles.
class LevelPicker extends StatelessWidget {
  const LevelPicker({
    super.key,
    required this.title,
    required this.reached,
    required this.current,
    required this.starsOf,
    required this.onPick,
    this.startLevels = const [],
  });

  final String title;

  /// The highest level that can be played.
  final int reached;

  /// The level being played now; its tile is marked.
  final int current;
  final LevelStars starsOf;
  final ValueChanged<int> onPick;

  /// Harder levels to jump to; those already [reached] are left out.
  final List<int> startLevels;

  List<int> get _ahead => [
    for (final level in startLevels)
      if (level > reached) level,
  ];

  Widget _jumpRow(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(l10n.tooEasy, style: AppText.caption),
        for (final level in _ahead)
          TextButton(
            onPressed: () => onPick(level),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accentMint,
              minimumSize: const Size.square(minTapTarget),
            ),
            child: Text('$level', semanticsLabel: l10n.startAtLevel(level)),
          ),
      ],
    ),
  );

  /// Smallest tap target, in logical pixels.
  static const double minTapTarget = 48;

  /// Widest a level tile grows, in logical pixels.
  static const double tileWidth = 72;

  /// Share of the screen height the sheet may take.
  static const double heightShare = 0.75;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * heightShare,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Semantics(
                header: true,
                child: Text(title, style: AppText.title),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                context.l10n.levelPickerAbout,
                style: AppText.caption,
              ),
            ),
            if (_ahead.isNotEmpty) _jumpRow(context.l10n),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: tileWidth,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: reached,
                itemBuilder: (context, i) => _LevelTile(
                  level: i + 1,
                  stars: starsOf(i + 1),
                  current: i + 1 == current,
                  onTap: () => onPick(i + 1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.stars,
    required this.current,
    required this.onTap,
  });

  final int level;
  final int stars;
  final bool current;
  final VoidCallback onTap;

  static const int maxStars = 3;

  String _label(AppLocalizations l10n) => [
    l10n.pickedLevelSaid(
      level,
      stars == 0 ? l10n.notWonYet : l10n.levelStars(stars, maxStars),
    ),
    if (current) l10n.playingNow,
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.tube);
    return Semantics(
      button: true,
      label: _label(context.l10n),
      excludeSemantics: true,
      child: Material(
        color: current ? AppColors.glassStrong : AppColors.glassFillLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: current ? AppColors.accentMint : AppColors.glassBorder,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$level', style: AppText.title.copyWith(fontSize: 20)),
                  StarRow(filled: stars, size: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
