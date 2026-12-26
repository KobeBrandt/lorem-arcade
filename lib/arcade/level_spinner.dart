import 'package:material_ui/material_ui.dart';

import '../ui/app_theme.dart';

/// The spinner of a level that is being built. It fades in late, so a
/// level that is ready soon shows none.
class LevelSpinner extends StatelessWidget {
  const LevelSpinner({super.key});

  /// How long a level may build before the spinner shows.
  static const Duration delay = Duration(milliseconds: 250);

  static const Duration _fade = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: _fade,
    curve: Interval(delay.inMilliseconds / _fade.inMilliseconds, 1),
    builder: (context, opacity, child) =>
        Opacity(opacity: opacity, child: child),
    child: const Center(
      child: CircularProgressIndicator(color: AppColors.accentMint),
    ),
  );
}
