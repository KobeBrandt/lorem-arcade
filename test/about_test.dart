import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/app_info.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/about_section.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the version is the one of the build', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
  });

  testWidgets('the licences of the app and its fonts ship with it', (
    tester,
  ) async {
    registerLicences();
    final texts = <String, String>{};
    await tester.runAsync(() async {
      await for (final entry in LicenseRegistry.licenses) {
        for (final name in entry.packages) {
          texts[name] = entry.paragraphs.map((p) => p.text).join(' ');
        }
      }
    });
    expect(texts[appName], contains('GNU GENERAL PUBLIC LICENSE'));
    expect(texts['Noto Sans Symbols'], contains('SIL Open Font License'));
    expect(texts['Roboto'], contains('Apache License'));
    expect(texts['Material Icons'], contains('Attribution 4.0'));
  });

  testWidgets('About shows the version and opens the source and licences', (
    tester,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AboutSection(
            openUrl: (url) async {
              opened.add(url);
              return true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Version $appVersion'), findsOneWidget);
    await tester.tap(find.text('Source code and new versions'));
    await tester.pump();
    expect(opened, [sourceUrl]);
    await tester.tap(find.text('Licences'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a solved daily opens again and keeps the best stars', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'tutorial_seen_${GameMode.daily.name}': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final progress = Progress(prefs);
    final today = DateTime.now();
    await progress.markDailySolved(today);
    await progress.recordDailyStars(today, 1);
    final solved = progress.dailiesSolved;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(412, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          progress: progress,
          settings: Settings(prefs),
          sounds: const SilentSounds(),
        ),
      ),
    );
    await tester.tap(find.textContaining('solved, play again'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(GameScreen), findsOneWidget);

    await progress.markDailySolved(today);
    await progress.recordDailyStars(today, 3);
    await progress.recordDailyStars(today, 2);
    expect(progress.dailiesSolved, solved);
    expect(progress.dailyStars(today), 3);
    expect(progress.totalStars, 3);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
