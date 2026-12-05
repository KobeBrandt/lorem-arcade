import 'package:flutter/widgets.dart';

import '../settings.dart';

/// Sets MediaQuery.disableAnimations below it to the player's Reduce
/// motion choice (the phone's own value while the choice is System), so
/// every widget that honours reduced motion follows the in-app setting:
/// win celebrations, moving backgrounds and the games.
class MotionScope extends StatelessWidget {
  const MotionScope({super.key, required this.settings, required this.child});

  final Settings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      child: child,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final reduce = settings.reduceMotion(system: media.disableAnimations);
        // Always the same widget shape, so a change keeps the app's state.
        return MediaQuery(
          data: media.copyWith(disableAnimations: reduce),
          child: child!,
        );
      },
    );
  }
}

/// Whether to reduce motion at [context]: [settings] applied to what the
/// MediaQuery above says. It does not listen for changes, so it also
/// works in initState; a game reads it once when it is built.
bool reduceMotionAt(BuildContext context, Settings settings) {
  final media = context.getInheritedWidgetOfExactType<MediaQuery>();
  return settings.reduceMotion(system: media?.data.disableAnimations ?? false);
}
