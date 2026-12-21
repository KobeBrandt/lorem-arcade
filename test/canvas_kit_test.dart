import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/canvas_kit.dart';
import 'package:lorem_arcade/arcade/tool_button.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _white = Color(0xFFFFFFFF);

void main() {
  group('CanvasTexts', () {
    test('follows the text size of the player', () {
      final texts = CanvasTexts();
      final normal = texts.get('Next', 14, _white).height;
      texts.scaler = const TextScaler.linear(1.3);
      expect(texts.get('Next', 14, _white).height, greaterThan(normal));
    });

    test('shrinks to fit its room', () {
      final texts = CanvasTexts()..scaler = const TextScaler.linear(1.3);
      final text = texts.get(
        'A long label',
        20,
        _white,
        maxWidth: 120,
        maxHeight: 14,
      );
      expect(text.width, lessThanOrEqualTo(120));
      expect(text.height, lessThanOrEqualTo(14));
      expect(text.didExceedMaxLines, isFalse);
    });

    test('keeps a text and never too many', () {
      final texts = CanvasTexts();
      expect(texts.get('a', 14, _white), same(texts.get('a', 14, _white)));
      for (var i = 0; i < CanvasTexts.maxEntries * 2; i++) {
        texts.get('$i', 14, _white);
      }
      expect(texts.length, lessThanOrEqualTo(CanvasTexts.maxEntries));
    });
  });

  test('tips, hearts and buttons paint', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final texts = CanvasTexts();
    paintTip(canvas, texts, 'Drag to steer', const Offset(100, 20), 200);
    paintHearts(canvas, const Offset(100, 60), 2, 3);
    for (final (main, enabled) in [
      (true, true),
      (true, false),
      (false, true),
    ]) {
      paintButton(
        canvas,
        texts,
        const Rect.fromLTWH(0, 80, 200, 48),
        'Fight',
        main: main,
        enabled: enabled,
      );
    }
    recorder.endRecording().dispose();
  });

  testWidgets('a disabled tool button does nothing', (tester) async {
    var taps = 0;
    Widget row({required bool enabled}) => MaterialApp(
      home: Scaffold(
        body: ToolRow(
          children: [
            ToolButton.undo(onPressed: () => taps++, enabled: enabled),
          ],
        ),
      ),
    );
    await tester.pumpWidget(row(enabled: false));
    await tester.tap(find.byIcon(Icons.undo_rounded), warnIfMissed: false);
    expect(taps, 0);
    await tester.pumpWidget(row(enabled: true));
    await tester.tap(find.byIcon(Icons.undo_rounded));
    expect(taps, 1);
  });

  for (final game in ArcadeGame.values) {
    testWidgets('${game.title} fits a small phone with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      SharedPreferences.setMockInitialValues({'hint_seen_${game.id}': true});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeLevelScreen(
            game: game,
            progress: Progress(prefs),
            settings: Settings(prefs),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      final state = tester.state(find.byType(ArcadeLevelScreen));
      expect(state.mounted, isTrue);
    });
  }
}
