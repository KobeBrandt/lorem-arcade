import 'package:material_ui/material_ui.dart';

import '../audio/music_track.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'glass_page.dart';

/// Number of volume steps on the music slider (5% each).
const int _volumeSteps = 20;

const double _percent = 100;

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
          title: 'Off',
          label: 'Music off',
          description: 'No background music.',
          icon: Icons.music_off_rounded,
          selected: selected == null,
          onTap: () => settings.selectMusic(null, stars),
        ),
        for (final track in MusicTrack.values) _trackOption(track, selected),
        _VolumeSlider(settings: settings, enabled: selected != null),
      ],
    );
  }

  Widget _trackOption(MusicTrack track, MusicTrack? selected) {
    final unlocked = track.unlockedWith(stars);
    return _MusicOption(
      title: track.title,
      label: '${track.title} music',
      description: track.description,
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
      label: locked ? '$label, locked, $cost stars' : label,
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

/// Music volume, in 5% steps; greyed out while music is off.
class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.settings, required this.enabled});

  final Settings settings;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final volume = settings.musicVolume;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(Icons.volume_down_rounded, color: AppColors.text),
          ),
          Expanded(
            // Merged, or the slider is an item of its own without a name.
            child: MergeSemantics(
              child: Semantics(
                label: 'Music volume',
                child: Slider(
                  value: volume,
                  divisions: _volumeSteps,
                  onChanged: enabled ? settings.setMusicVolume : null,
                  semanticFormatterCallback: (value) =>
                      '${(value * _percent).round()}%',
                  activeColor: AppColors.accentMint,
                  inactiveColor: AppColors.glassStrong,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
