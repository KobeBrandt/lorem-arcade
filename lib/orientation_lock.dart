import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Smallest side (dp) from which a device counts as a tablet.
const double tabletShortestSide = 600;

/// Allowed orientations: portrait up on phones, all on tablets.
List<DeviceOrientation> orientationsFor(double shortestSide) =>
    shortestSide < tabletShortestSide
    ? const [DeviceOrientation.portraitUp]
    : DeviceOrientation.values;

/// Keeps phones in portrait and lets tablets turn. Looks at the whole
/// display, not at the window, so split screen does not count, and looks
/// again when a foldable opens or closes.
class OrientationLock with WidgetsBindingObserver {
  OrientationLock(this._view);

  final FlutterView _view;
  bool? _tablet;

  /// Locks now, when the size is known, and after every change of it.
  Future<void> attach() {
    WidgetsBinding.instance.addObserver(this);
    return update();
  }

  void detach() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeMetrics() => unawaited(update());

  Future<void> update() async {
    final display = _view.display;
    if (display.size.isEmpty) return;
    final side = display.size.shortestSide / display.devicePixelRatio;
    final tablet = side >= tabletShortestSide;
    if (tablet == _tablet) return;
    _tablet = tablet;
    await SystemChrome.setPreferredOrientations(orientationsFor(side));
  }
}
