import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/audio/music_track.dart';
import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/celebration.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/hub/hub_secrets.dart';
import 'package:lorem_arcade/mastery.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/glass_page.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/mastery_badge.dart';
import 'package:lorem_arcade/ui/star_road_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Saved stars for levels 1..[levels] of [id], [each] stars per level.
Map<String, Object> _stars(String id, int levels, int each) => {
  for (var level = 1; level <= levels; level++) 'stars_${id}_$level': each,
};

void main() {
  group('MasteryTier', () {
    test('thresholds', () {
      expect(MasteryTier.forStars(0), MasteryTier.none);
      expect(MasteryTier.forStars(14), MasteryTier.none);
      expect(MasteryTier.forStars(15), MasteryTier.bronze);
      expect(MasteryTier.forStars(39), MasteryTier.bronze);
      expect(MasteryTier.forStars(40), MasteryTier.silver);
      expect(MasteryTier.forStars(74), MasteryTier.silver);
      expect(MasteryTier.forStars(75), MasteryTier.gold);
      expect(MasteryTier.forStars(200), MasteryTier.gold);
      expect(MasteryTier.forStars(90, perfect: true), MasteryTier.crown);
      expect(MasteryTier.crown.stars, 90);
      expect(MasteryTier.gold.next, MasteryTier.crown);
      expect(MasteryTier.crown.next, isNull);
      expect(
        englishTexts.tierReached(englishTexts.tierTitle(MasteryTier.silver)),
        'Silver mastery!',
      );
    });
  });

  group('Progress mastery', () {
    test('counts only the stars of one game', () async {
      final p = Progress(
        await _prefs({..._stars('gateDrop', 8, 2), ..._stars('kings', 20, 2)}),
      );
      expect(p.masteryStars('gateDrop'), 16);
      expect(p.mastery('gateDrop'), MasteryTier.bronze);
      expect(p.mastery('kings'), MasteryTier.silver);
      expect(p.mastery('douse'), MasteryTier.none);
    });

    test('Crown needs levels 1-30 all at 3 stars', () async {
      final almost = Progress(
        await _prefs({..._stars('douse', 30, 3), 'stars_douse_17': 2}),
      );
      expect(almost.masteryStars('douse'), 89);
      expect(almost.mastery('douse'), MasteryTier.gold);
      await almost.recordGameStars('douse', 17, 3);
      expect(almost.mastery('douse'), MasteryTier.crown);

      // 90 stars spread over more levels is Gold, not Crown.
      final spread = Progress(await _prefs(_stars('douse', 45, 2)));
      expect(spread.mastery('douse'), MasteryTier.gold);
    });

    test('Color Flow adds its level modes, not the daily', () async {
      final p = Progress(
        await _prefs({
          ..._stars('levels', 5, 3),
          ..._stars('moves', 5, 2),
          'stars_daily_20260101': 3,
        }),
      );
      expect(p.masteryStars(Progress.colorFlowId), 25);
      expect(p.mastery(Progress.colorFlowId), MasteryTier.bronze);
    });
  });

  Future<void> pumpHub(WidgetTester tester, SharedPreferences prefs) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
      ),
    );
  }

  testWidgets('hub shows the mastery tier in label, pill and badge', (
    tester,
  ) async {
    final prefs = await _prefs({
      ..._stars('gateDrop', 20, 2),
      'level_gateDrop': 21,
    });
    final handle = tester.ensureSemantics();
    await pumpHub(tester, prefs);
    expect(
      find.bySemanticsLabel('Gate Drop, Level 21 · 40 ★, Silver mastery'),
      findsOneWidget,
    );
    expect(find.text('Level 21 · 40 ★ · Silver'), findsOneWidget);
    // Games without a tier keep the old label.
    expect(find.bySemanticsLabel('Bead Belt, Level 1'), findsOneWidget);
    final tiers = tester
        .widgetList<MasteryBadge>(find.byType(MasteryBadge))
        .map((b) => b.tier)
        .where((t) => t != MasteryTier.none);
    expect(tiers, [MasteryTier.silver]);

    await Settings(prefs).setHubView(HubView.grid);
    await tester.pumpAndSettle();
    expect(find.text('Level 21 · 40 ★ · Silver'), findsOneWidget);
    await Settings(prefs).setHubView(HubView.compact);
    await tester.pumpAndSettle();
    expect(find.text('Level 21 · 40 ★ · Silver'), findsOneWidget);
    handle.dispose();
  });

  test('star road lists every unlock, '
      'cheapest first', () {
    final milestones = starMilestones(englishTexts);
    final costs = [
      for (final t in BlockTheme.values)
        if (t.cost > 0) t.cost,
      for (final b in BackgroundTheme.values)
        if (b.cost > 0) b.cost,
      for (final c in Celebration.values)
        if (c.cost > 0) c.cost,
      for (final p in SoundPack.values)
        if (p.cost > 0) p.cost,
      for (final m in MusicTrack.values)
        if (m.cost > 0) m.cost,
    ]..sort();
    expect(milestones.map((m) => m.stars), costs);
    expect(
      milestones.map((m) => m.title),
      containsAll([
        '${BlockTheme.neon.title} theme',
        '${BackgroundTheme.aurora.title} background',
        '${MusicTrack.lofiPluck.title} music',
      ]),
    );
    expect(nextMilestone(milestones, 0), milestones.first);
    expect(nextMilestone(milestones, 1 << 30), isNull);
  });

  testWidgets('the hub star pill opens the star road', (tester) async {
    final prefs = await _prefs({..._stars('kings', 10, 2)});
    await pumpHub(tester, prefs);
    await tester.tap(find.byType(StarCountPill));
    // The pill waits a moment for more taps, see [secretTaps].
    await tester.pump(secretTapGap);
    await tester.pumpAndSettle();
    expect(find.byType(StarRoadScreen), findsOneWidget);
    expect(find.text('Star road'), findsOneWidget);
    final first = starMilestones(englishTexts).first;
    expect(find.text(first.title), findsOneWidget);
    expect(
      find.text('${first.stars - 20} more to ${first.title}'),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Kings'), 200);
    expect(find.text('Bronze'), findsOneWidget);
  });

  Future<ArcadeLevelGame> pumpLevel(
    WidgetTester tester,
    Progress progress,
    SharedPreferences prefs,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.beadBelt,
          progress: progress,
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.pump();
    return tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!;
  }

  testWidgets('a win that reaches a new tier says so on the win card', (
    tester,
  ) async {
    // 13 stars before; level 5 with 3 stars makes 16: Bronze.
    final prefs = await _prefs({
      ..._stars('beadBelt', 4, 3),
      'stars_beadBelt_1': 1,
      'level_beadBelt': 5,
    });
    final progress = Progress(prefs);
    expect(progress.masteryStars('beadBelt'), 10);
    await progress.recordGameStars('beadBelt', 1, 3); // now 12
    await progress.recordGameStars('beadBelt', 6, 1); // now 13
    final game = await pumpLevel(tester, progress, prefs);
    game.result.value = const ArcadeResult.won(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Bronze mastery!'), findsOneWidget);

    // The next win stays Bronze: no line.
    await tester.tap(find.text('Next level'));
    await tester.pump();
    final next = tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!;
    next.result.value = const ArcadeResult.won(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Next level'), findsOneWidget);
    expect(find.textContaining('mastery!'), findsNothing);
  });
}
