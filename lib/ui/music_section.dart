import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../audio/music_track.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'glass_page.dart';
import 'volume_slider.dart';

/// The Music setting: Off or a track (locked ones show their star cost)
/// and the music volume.
class MusicSection extends StatelessWidget {
  const MusicSection({super.key, required this.settings, required this.stars});

  final Settings settings;

  /// Total stars, which unlock the tracks.
  final int stars;

  @override
  Widget build(BuildContext context) {
    final selected = settings.music;
    return Column(
      children: [
        _MusicOption(
          title: context.l10n.off,
          label: context.l10n.musicOff,
          description: context.l10n.musicOffAbout,
          icon: Icons.music_off_rounded,
          selected: selected == null,
          onTap: () => settings.selectMusic(null, stars),
        ),
        for (final track in MusicTrack.values)
          _trackOption(context.l10n, track, selected),
        VolumeSlider(
          label: context.l10n.musicVolume,
          value: settings.musicVolume,
          onChanged: selected == null ? null : settings.setMusicVolume,
        ),
      ],
    );
  }

  Widget _trackOption(
    AppLocalizations l10n,
    MusicTrack track,
    MusicTrack? selected,
  ) {
    final unlocked = track.unlockedWith(stars);
    return _MusicOption(
      title: l10n.trackTitle(track),
      label: l10n.trackMusic(l10n.trackTitle(track)),
      description: l10n.trackAbout(track),
      icon: unlocked ? Icons.music_note_rounded : Icons.lock,
      selected: track == selected,
      lockedCost: unlocked ? null : track.cost,
      onTap: () => settings.selectMusic(track, stars),
    );
  }
}

/// One choice: icon, title and description, and a check when selected or
/// the star cost when locked.
class _MusicOption extends StatelessWidget {
  const _MusicOption({
    required this.title,
    required this.label,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.lockedCost,
  });

  final String title;

  /// What a screen reader says for this choice.
  final String label;

  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  /// Stars needed while locked, else null.
  final int? lockedCost;

  @override
  Widget build(BuildContext context) {
    final cost = lockedCost;
    final locked = cost != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !locked,
      label: locked ? context.l10n.lockedItem(label, cost) : label,
      hint: description,
      onTap: locked ? null : onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: locked ? 0.6 : 1,
        child: ListTile(
          leading: Icon(icon, color: AppColors.text),
          title: Text(title, style: AppText.title.copyWith(fontSize: 18)),
          subtitle: Text(description, style: AppText.caption),
          trailing: selected
              ? const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.accentMint,
                )
              : locked
              ? StarCountPill(stars: cost)
              : null,
          minTileHeight: kMinInteractiveDimension,
          onTap: locked ? null : onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        ),
      ),
    );
  }
}
