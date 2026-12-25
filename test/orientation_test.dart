import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/orientation_lock.dart';

const Size _outerScreen = Size(904, 2316);
const Size _innerScreen = Size(1812, 2176);
const double _density = 2.625;

void main() {
  late List<List<Object?>> asked;

  Future<OrientationLock> start(WidgetTester tester, Size display) async {
    asked = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          asked.add(call.arguments as List<Object?>);
        }
        return null;
      },
    );
    tester.view.display
      ..size = display
      ..devicePixelRatio = _density;
    addTearDown(tester.view.display.reset);
    addTearDown(tester.view.reset);
    final lock = OrientationLock(tester.view);
    addTearDown(lock.detach);
    await lock.attach();
    return lock;
  }

  testWidgets('a foldable turns once it is open, and not when closed', (
    tester,
  ) async {
    await start(tester, _outerScreen);
    expect(asked.single, hasLength(1));

    tester.view.display.size = _innerScreen;
    tester.binding.handleMetricsChanged();
    expect(asked.last, hasLength(DeviceOrientation.values.length));

    tester.view.display.size = _outerScreen;
    tester.binding.handleMetricsChanged();
    expect(asked.last, ['DeviceOrientation.portraitUp']);
    expect(asked, hasLength(3));
  });

  testWidgets('split screen changes nothing', (tester) async {
    for (final display in [_outerScreen, _innerScreen]) {
      final lock = await start(tester, display);
      tester.view.physicalSize = Size(display.width, 700);
      tester.view.physicalSize = Size(display.width / 3, display.height);
      expect(asked, hasLength(1));
      lock.detach();
    }
  });

  testWidgets('waits until the size of the display is known', (tester) async {
    await start(tester, Size.zero);
    expect(asked, isEmpty);
    tester.view.display.size = _outerScreen;
    tester.binding.handleMetricsChanged();
    expect(asked, hasLength(1));
  });
}
