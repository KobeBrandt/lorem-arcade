import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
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
        title: context.l10n.settings,
        children: [
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                _Toggle(
                  title: context.l10n.vibration,
                  subtitle: context.l10n.vibrationAbout,
                  value: settings.haptics,
                  onChanged: settings.setHaptics,
                ),
                _Toggle(
                  title: context.l10n.sound,
                  subtitle: context.l10n.soundAbout,
                  value: settings.sound,
                  onChanged: settings.setSound,
                ),
                VolumeSlider(
                  label: context.l10n.soundVolume,
                  value: settings.soundVolume,
                  onChanged: settings.sound ? settings.setSoundVolume : null,
                ),
                _Toggle(
                  title: context.l10n.colorBlind,
                  subtitle: context.l10n.colorBlindAbout,
                  value: settings.colorBlind,
                  onChanged: settings.setColorBlind,
                ),
                _MotionChoice(settings: settings),
                _SpeedChoice(settings: settings),
                _LanguageChoice(settings: settings),
                _Toggle(
                  title: context.l10n.leftHanded,
                  subtitle: context.l10n.leftHandedAbout,
                  value: settings.leftHanded,
                  onChanged: settings.setLeftHanded,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader(context.l10n.music),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: MusicSection(
              settings: settings,
              stars: stars ?? _progress.totalStars,
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader(context.l10n.justSomeGames),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _justSome(context.l10n),
          ),
          const SizedBox(height: 24),
          _sectionHeader(context.l10n.hiddenGames),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _hiddenGames(context.l10n),
          ),
          const SizedBox(height: 24),
          _sectionHeader(context.l10n.backup),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: BackupSection(settings: settings),
          ),
          const SizedBox(height: 24),
          _sectionHeader(context.l10n.about),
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
  Widget _justSome(AppLocalizations l10n) {
    final on = settings.justSome;
    final picked = settings.pickedGames.length;
    return Column(
      children: [
        _Toggle(
          title: l10n.justSomeGames,
          subtitle: on
              ? (picked == 0 ? l10n.justSomePick : l10n.justSomeShows(picked))
              : l10n.justSomeAbout,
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

  Widget _hiddenGames(AppLocalizations l10n) {
    final hidden = settings.hiddenGames;
    if (hidden.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Text(l10n.noHiddenGames, style: AppText.caption),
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
              child: Text(l10n.show, semanticsLabel: l10n.showGame(game.title)),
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
                  context.l10n.reduceMotion,
                  style: AppText.title.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 2),
                Text(
                  reduced
                      ? context.l10n.reduceMotionOn
                      : context.l10n.reduceMotionOff,
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _Choice<MotionSetting>(
            values: MotionSetting.values,
            selected: settings.motion,
            titleOf: context.l10n.motionTitle,
            spokenOf: (choice) =>
                context.l10n.reduceMotionIs(_spoken(context.l10n, choice)),
            onChanged: settings.setMotion,
          ),
        ],
      ),
    );
  }

  static String _spoken(AppLocalizations l10n, MotionSetting choice) =>
      switch (choice) {
        MotionSetting.system => l10n.motionFollows,
        MotionSetting.reduce => l10n.onWord,
        MotionSetting.full => l10n.offWord,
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
        Text(
          context.l10n.gameSpeed,
          style: AppText.title.copyWith(fontSize: 18),
        ),
        const SizedBox(height: 2),
        Text(context.l10n.gameSpeedAbout, style: AppText.caption),
        const SizedBox(height: 10),
        _Choice<GameSpeed>(
          values: GameSpeed.values,
          selected: settings.gameSpeed,
          titleOf: context.l10n.speedTitle,
          spokenOf: (choice) => context.l10n.gameSpeedIs(
            context.l10n.speedTitle(choice).toLowerCase(),
          ),
          onChanged: settings.setGameSpeed,
        ),
      ],
    ),
  );
}

/// Language: that of the phone, or one of the app's own.
class _LanguageChoice extends StatelessWidget {
  const _LanguageChoice({required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String nameOf(AppLanguage choice) => choice.ownName ?? l10n.languageSystem;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.language, style: AppText.title.copyWith(fontSize: 18)),
          const SizedBox(height: 2),
          Text(l10n.languageAbout, style: AppText.caption),
          const SizedBox(height: 10),
          _Choice<AppLanguage>(
            values: AppLanguage.values,
            selected: settings.language,
            titleOf: nameOf,
            spokenOf: (choice) => l10n.languageIs(nameOf(choice)),
            onChanged: settings.setLanguage,
          ),
        ],
      ),
    );
  }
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
