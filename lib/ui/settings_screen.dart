import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../hub/hub_game.dart';
import '../progress.dart';
import '../settings.dart';
import 'about_section.dart';
import 'app_theme.dart';
import 'backup_section.dart';
import 'glass_page.dart';
import 'music_section.dart';
import 'volume_slider.dart';

Future<bool> _openInBrowser(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Vibration, sound, the color-blind palette, reduce motion, left-handed
/// controls, music, just some games, hidden games, backup and the
/// facts about the app.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    this.openUrl = _openInBrowser,
    this.stars,
  });

  final Settings settings;

  /// Total stars, which unlock the music tracks; the saved ones when
  /// null.
  final int? stars;

  /// Read on every build, so a restored backup shows at once.
  Progress get _progress => Progress(settings.prefs);

  /// Opens links. Tests pass a fake to avoid starting a browser.
  final UrlOpener openUrl;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => GlassPage(
        title: 'Settings',
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                _Toggle(
                  title: 'Vibration',
                  subtitle: 'On taps and wins.',
                  value: settings.haptics,
                  onChanged: settings.setHaptics,
                ),
                _Toggle(
                  title: 'Sound',
                  subtitle: 'Sound effects while playing.',
                  value: settings.sound,
                  onChanged: settings.setSound,
                ),
                VolumeSlider(
                  label: 'Sound volume',
                  value: settings.soundVolume,
                  onChanged: settings.sound ? settings.setSoundVolume : null,
                ),
                _Toggle(
                  title: 'Color-blind palette',
                  subtitle:
                      'Colors that are easier to tell apart, with shapes. Replaces the '
                      'theme.',
                  value: settings.colorBlind,
                  onChanged: settings.setColorBlind,
                ),
                _MotionChoice(settings: settings),
                _SpeedChoice(settings: settings),
                _Toggle(
                  title: 'Left-handed controls',
                  subtitle:
                      'Mirror the buttons under a game, main action left.',
                  value: settings.leftHanded,
                  onChanged: settings.setLeftHanded,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader('Music'),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: MusicSection(
              settings: settings,
              stars: stars ?? _progress.totalStars,
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader('Just some games'),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _justSome(),
          ),
          const SizedBox(height: 24),
          _sectionHeader('Hidden games'),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _hiddenGames(),
          ),
          const SizedBox(height: 24),
          _sectionHeader('Backup'),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: BackupSection(settings: settings),
          ),
          const SizedBox(height: 24),
          _sectionHeader('About'),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: AboutSection(openUrl: openUrl),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Semantics(header: true, child: Text(title, style: AppText.title)),
    );
  }

  /// The switch, and while it is on, a check list of the games to keep.
  Widget _justSome() {
    final on = settings.justSome;
    final picked = settings.pickedGames.length;
    return Column(
      children: [
        _Toggle(
          title: 'Just some games',
          subtitle: on
              ? (picked == 0
                    ? 'Pick the games to keep on the home screen.'
                    : 'The home screen shows $picked of your games.')
              : 'Show only the games you pick on the home screen.',
          value: on,
          onChanged: settings.setJustSome,
        ),
        if (on)
          for (final game in settings.gameOrder)
            if ((game != HubGame.mooMunch || _progress.mooMunchUnlocked) &&
                (game != HubGame.starStitch || _progress.starStitchUnlocked))
              CheckboxListTile(
                value: settings.isPicked(game),
                onChanged: (value) => settings.setPicked(game, value ?? false),
                secondary: Icon(game.icon, color: AppColors.text),
                title: Text(
                  game.title,
                  style: AppText.title.copyWith(fontSize: 18),
                ),
                activeColor: AppColors.accentMint,
                checkColor: AppColors.textOnAccent,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              ),
      ],
    );
  }

  Widget _hiddenGames() {
    final hidden = settings.hiddenGames;
    if (hidden.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Text(
          'No hidden games. Long-press a game in the hub to hide it.',
          style: AppText.caption,
        ),
      );
    }
    return Column(
      children: [
        for (final game in hidden)
          ListTile(
            leading: Icon(game.icon, color: AppColors.text),
            title: Text(
              game.title,
              style: AppText.title.copyWith(fontSize: 18),
            ),
            trailing: TextButton(
              onPressed: () => settings.setHidden(game, false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentMint,
                minimumSize: const Size(64, 48),
              ),
              child: Text('Show', semanticsLabel: 'Show ${game.title}'),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          ),
      ],
    );
  }
}

/// Reduce motion: follow the phone (System), always (On) or never (Off).
class _MotionChoice extends StatelessWidget {
  const _MotionChoice({required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final system = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final reduced = settings.reduceMotion(system: system);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // One item of its own, read right before the choices.
          Semantics(
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Reduce motion',
                  style: AppText.title.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 2),
                Text(
                  reduced
                      ? 'On: no screen shake, calm wins, still backgrounds.'
                      : 'Off: screen shake, win celebrations, moving '
                            'backgrounds.',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _Choice<MotionSetting>(
            values: MotionSetting.values,
            selected: settings.motion,
            titleOf: (choice) => choice.title,
            spokenOf: (choice) => 'Reduce motion: ${_spoken(choice)}',
            onChanged: settings.setMotion,
          ),
        ],
      ),
    );
  }

  static String _spoken(MotionSetting choice) => switch (choice) {
    MotionSetting.system => 'follow the phone setting',
    MotionSetting.reduce => 'on',
    MotionSetting.full => 'off',
  };
}

/// Game speed: Full, Relaxed or Slow.
class _SpeedChoice extends StatelessWidget {
  const _SpeedChoice({required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Game speed', style: AppText.title.copyWith(fontSize: 18)),
        const SizedBox(height: 2),
        const Text(
          'Slower games that move by themselves, with the same stars. '
          'Two-player games stay at full speed.',
          style: AppText.caption,
        ),
        const SizedBox(height: 10),
        _Choice<GameSpeed>(
          values: GameSpeed.values,
          selected: settings.gameSpeed,
          titleOf: (choice) => choice.title,
          spokenOf: (choice) => 'Game speed: ${choice.title.toLowerCase()}',
          onChanged: settings.setGameSpeed,
        ),
      ],
    ),
  );
}

/// A row with one button per value; the [selected] one is lit.
class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({
    required this.values,
    required this.selected,
    required this.titleOf,
    required this.spokenOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) titleOf;

  /// The tooltip, for screen readers.
  final String Function(T value) spokenOf;
  final ValueChanged<T> onChanged;

  /// The 48 dp touch minimum.
  static const double _height = 48;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    segments: [
      for (final value in values)
        ButtonSegment(
          value: value,
          label: Text(titleOf(value)),
          tooltip: spokenOf(value),
        ),
    ],
    selected: {selected},
    showSelectedIcon: false,
    onSelectionChanged: (choice) => onChanged(choice.first),
    style: SegmentedButton.styleFrom(
      minimumSize: const Size.fromHeight(_height),
      foregroundColor: AppColors.text,
      selectedForegroundColor: AppColors.textOnAccent,
      selectedBackgroundColor: AppColors.accentMint,
      side: const BorderSide(color: AppColors.glassBorder),
    ),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(title, style: AppText.title.copyWith(fontSize: 18)),
      subtitle: Text(subtitle, style: AppText.caption),
      value: value,
      onChanged: onChanged,
      activeThumbColor: AppColors.textOnAccent,
      activeTrackColor: AppColors.accentMint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
    );
  }
}
