import 'package:flutter/material.dart';

import '../album/sticker_album.dart';
import '../album/sticker_catalog.dart';
import '../album/sticker_pen.dart';
import '../progress.dart';
import 'app_theme.dart';
import 'glass_page.dart';

const List<Color> _holoColors = [
  Color(0xFFFFB3D9),
  Color(0xFFB8F5D6),
  Color(0xFFB3E0FF),
  Color(0xFFC9B8FF),
  Color(0xFFFFE6A8),
  Color(0xFFFFB3D9),
];

const List<Color> _foilColors = [
  Color(0xFFFFE6A8),
  Color(0xFFFFC94F),
  Color(0xFFFFF4D6),
  Color(0xFFE0A93C),
];

/// Hub header button that opens the album. A dot shows while there are
/// earned stickers the player has not looked at yet.
class AlbumButton extends StatelessWidget {
  const AlbumButton({
    super.key,
    required this.progress,
    required this.onPressed,
  });

  final Progress progress;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final hasNew = StickerAlbum(progress).hasNew;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        RoundIconButton(
          icon: Icons.collections_bookmark_outlined,
          tooltip: hasNew ? 'Sticker album, new stickers' : 'Sticker album',
          onPressed: onPressed,
        ),
        if (hasNew)
          Positioned(
            top: 2,
            right: 2,
            child: IgnorePointer(
              child: Container(
                key: const Key('album_new_dot'),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.accentMint,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.bgDeep, width: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The sticker album: the cover, earned titles and one page per set.
class AlbumScreen extends StatefulWidget {
  const AlbumScreen({super.key, required this.progress});

  final Progress progress;

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late final StickerAlbum _album = StickerAlbum(widget.progress);

  Future<void> _openSet(StickerSet set) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StickerSetScreen(album: _album, set: set),
      ),
    );
    // Stickers seen on the page stop glowing here too.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final titles = _album.titles;
    return GlassPage(
      title: 'Sticker album',
      children: [
        _CoverCard(album: _album),
        if (titles.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final title in titles) GlassPill(text: title)],
          ),
        ],
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) => GridView.count(
            crossAxisCount: constraints.maxWidth > 420 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.82,
            children: [
              for (final set in stickerSets)
                _SetTile(album: _album, set: set, onTap: () => _openSet(set)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({required this.album});

  final StickerAlbum album;

  @override
  Widget build(BuildContext context) {
    final cover = album.cover;
    final done = album.completedGameSets;
    final gameSets = stickerSets.where((s) => s.isGameSet).length;
    final earned = album.earnedIds.length;
    final next = cover.next;
    final textColor = cover.holographic
        ? AppColors.textOnAccent
        : AppColors.text;
    final small = AppText.caption.copyWith(color: textColor);
    return Semantics(
      container: true,
      child: Container(
        key: Key('album_cover_${cover.name}'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: AppColors.glassBorder),
          gradient: switch (cover) {
            AlbumCover.plain => const LinearGradient(
              colors: [AppColors.glassFill, AppColors.glassFillLow],
            ),
            AlbumCover.silver => const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFE8E8F4),
                Color(0xFFB8F5D6),
                Color(0xFFD6D6E8),
                Color(0xFFC9B8FF),
              ],
            ),
            AlbumCover.gold => const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _foilColors,
            ),
            AlbumCover.prism => const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _holoColors,
            ),
          },
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  cover.holographic
                      ? Icons.auto_awesome_rounded
                      : Icons.collections_bookmark_outlined,
                  color: textColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cover.title,
                    style: AppText.title.copyWith(color: textColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$earned of ${allStickers.length} stickers · '
              '$done of $gameSets game sets complete',
              style: small,
            ),
            const SizedBox(height: 4),
            Text(
              next == null
                  ? 'Every set is complete. What a collection!'
                  : 'Complete ${next.setsNeeded - done} more '
                        '${next.setsNeeded - done == 1 ? 'set' : 'sets'} '
                        'for the ${next.title.toLowerCase()} cover.',
              style: small,
            ),
          ],
        ),
      ),
    );
  }
}

/// Gold foil border around a completed set.
class FoilFrame extends StatelessWidget {
  const FoilFrame({super.key, required this.shiny, required this.child});

  final bool shiny;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!shiny) return child;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _foilColors,
        ),
        boxShadow: const [BoxShadow(color: Color(0x55FFD86B), blurRadius: 12)],
      ),
      child: child,
    );
  }
}

class _SetTile extends StatelessWidget {
  const _SetTile({required this.album, required this.set, required this.onTap});

  final StickerAlbum album;
  final StickerSet set;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final earned = album.earnedCount(set);
    final complete = album.isComplete(set);
    final fresh = album.newCount(set);
    final cover = set.stickers.firstWhere(
      album.isEarned,
      orElse: () => set.stickers.first,
    );
    return Semantics(
      button: true,
      label:
          '${set.title}, $earned of ${set.stickers.length} stickers'
          '${complete ? ', complete' : ''}'
          '${fresh > 0 ? ', $fresh new' : ''}',
      child: ExcludeSemantics(
        child: FoilFrame(
          key: Key('set_${set.id}'),
          shiny: complete,
          child: Material(
            color: AppColors.glassStrong,
            borderRadius: BorderRadius.circular(AppRadii.card - 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.card - 2),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: fresh > 0
                          ? const _NewPill()
                          : const SizedBox(height: 22),
                    ),
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: StickerArt(
                          sticker: cover,
                          tint: set.tint,
                          earned: album.isEarned(cover),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      set.title,
                      style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      complete
                          ? set.masterTitle
                          : '$earned / ${set.stickers.length}',
                      style: AppText.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NewPill extends StatelessWidget {
  const _NewPill();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.accentMint,
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    child: Text(
      'New',
      style: AppText.caption.copyWith(
        color: AppColors.textOnAccent,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );
}

/// One sticker drawn in code, or its silhouette while locked.
class StickerArt extends StatelessWidget {
  const StickerArt({
    super.key,
    required this.sticker,
    required this.tint,
    required this.earned,
  });

  final StickerDef sticker;
  final Color tint;
  final bool earned;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: StickerPainter(
      draw: sticker.draw,
      tint: tint,
      silhouette: !earned,
    ),
  );
}

/// One set's page: its stickers, what each still needs, and the reward.
/// Opening the page marks its earned stickers as seen; they keep their
/// "New" glow until the page is closed.
class StickerSetScreen extends StatefulWidget {
  const StickerSetScreen({super.key, required this.album, required this.set});

  final StickerAlbum album;
  final StickerSet set;

  @override
  State<StickerSetScreen> createState() => _StickerSetScreenState();
}

class _StickerSetScreenState extends State<StickerSetScreen> {
  /// Stickers that were new when the page opened.
  late final Set<String> _fresh;

  @override
  void initState() {
    super.initState();
    _fresh = {
      for (final s in widget.set.stickers)
        if (widget.album.isNew(s)) s.id,
    };
    widget.album.markSeen(widget.set.stickers.where(widget.album.isEarned));
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    final set = widget.set;
    final complete = album.isComplete(set);
    return GlassPage(
      title: set.title,
      children: [
        FoilFrame(
          shiny: complete,
          child: GlassCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  complete
                      ? Icons.workspace_premium_rounded
                      : Icons.lock_outline_rounded,
                  color: complete ? starColor : AppColors.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    complete
                        ? 'Set complete! You are a ${set.masterTitle}.'
                        : 'Collect all ${set.stickers.length} to earn a foil '
                              'frame and the title ${set.masterTitle}.',
                    style: AppText.body,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (set.isGameSet) ...[
          const SizedBox(height: 12),
          Text(
            '${album.setStars(set)} stars in ${set.title}',
            style: AppText.caption,
          ),
        ],
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) => GridView.count(
            crossAxisCount: constraints.maxWidth > 420 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.72,
            children: [
              for (final sticker in set.stickers)
                _StickerCard(
                  album: album,
                  sticker: sticker,
                  tint: set.tint,
                  fresh: _fresh.contains(sticker.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StickerCard extends StatelessWidget {
  const _StickerCard({
    required this.album,
    required this.sticker,
    required this.tint,
    required this.fresh,
  });

  final StickerAlbum album;
  final StickerDef sticker;
  final Color tint;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final earned = album.isEarned(sticker);
    final hint = album.hint(sticker);
    return Semantics(
      label: earned
          ? '${sticker.name}, earned${fresh ? ', new' : ''}'
          : '${sticker.name}, locked. $hint',
      child: ExcludeSemantics(
        child: Container(
          key: Key('sticker_${sticker.id}'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.glassFill,
            borderRadius: BorderRadius.circular(AppRadii.card - 8),
            border: Border.all(
              color: fresh ? AppColors.accentMint : AppColors.glassBorder,
              width: fresh ? 2 : 1,
            ),
            boxShadow: fresh
                ? [
                    BoxShadow(
                      color: tint.withValues(alpha: 0.6),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: fresh ? const _NewPill() : const SizedBox(height: 22),
              ),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: StickerArt(
                    sticker: sticker,
                    tint: tint,
                    earned: earned,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                sticker.name,
                style: AppText.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: earned ? AppColors.text : AppColors.textMuted,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                earned ? 'Earned' : hint,
                style: AppText.caption.copyWith(fontSize: 12),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
