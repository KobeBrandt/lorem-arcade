import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/achievements/achievement.dart';
import 'package:lorem_arcade/achievements/achievement_book.dart';
import 'package:lorem_arcade/achievements/achievement_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/achievements_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// [stars] stars in [id], as full 3-star levels plus a rest level.
Map<String, Object> _stars(String id, int stars) => {
  for (var i = 0; i < stars ~/ 3; i++) 'stars_${id}_${i + 1}': 3,
  if (stars % 3 > 0) 'stars_${id}_${stars ~/ 3 + 1}': stars % 3,
};

/// [count] won levels of [id] with [stars] each.
Map<String, Object> _wins(String id, int count, {int stars = 1}) => {
  for (var i = 1; i <= count; i++) 'stars_${id}_$i': stars,
};

Achievement _a(String id) => allAchievements.firstWhere((a) => a.id == id);

/// An empty seen list: the book has migrated, so unlocks show as new.
const Map<String, Object> _migrated = {AchievementBook.seenKey: <String>[]};

void main() {
  group('catalog', () {
    test('a set per game except the secret ones, plus the whole arcade', () {
      final games = achievementSets.where((s) => s.game != null).toList();
      expect(
        games.map((s) => s.game).toSet(),
        HubGame.values.where((g) => !g.isSecret).toSet(),
      );
      expect(games, hasLength(27));
      expect(achievementSetById('arcade'), isNotNull);
      expect(achievementSetById('mooMunch'), isNull);
      expect(achievementSetById('starStitch'), isNull);
      for (final a in allAchievements) {
        expect(a.game?.isSecret ?? false, isFalse);
        expect(a.id.toLowerCase(), isNot(contains('stitch')));
        expect(a.id.toLowerCase(), isNot(contains('moo')));
        expect(a.description.toLowerCase(), isNot(contains('moo')));
      }
      for (final set in achievementSets) {
        expect(
          set.achievements.length,
          inInclusiveRange(5, 12),
          reason: set.id,
        );
      }
    });

    test('ids are unique and stable', () {
      final ids = allAchievements.map((a) => a.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, hasLength(173));
      expect(achievementSetById('kings')!.achievements.map((a) => a.id), [
        'kings_win1',
        'kings_win10',
        'kings_perfect10',
        'kings_silver',
        'kings_stars60',
        'kings_win30',
      ]);
      expect(_a('cogClash_endless').target, 10);
      expect(_a('colorFlow_modes').target, 4);
      expect(_a('arcade_gamesAll').target, 27);
      expect(achievementSetById('cogClash')!.masterTitle, 'Cog Master');
      expect(_a('kings_win10').description, 'Win 10 Kings levels');
    });
  });

  group('goals', () {
    test('game goals read wins, 3-star levels, stars and mastery', () async {
      final book = AchievementBook(
        Progress(
          await _prefs({
            ..._stars('kings', 12), // 4 levels at 3 stars
            ..._wins('railLay', 12, stars: 2),
          }),
        ),
      );
      expect(book.value(_a('kings_win10')), 4);
      expect(book.isUnlocked(_a('kings_win1')), isTrue);
      expect(book.isUnlocked(_a('kings_win10')), isFalse);
      expect(book.value(_a('kings_perfect10')), 4);
      expect(book.value(_a('kings_silver')), 12);
      expect(book.value(_a('railLay_win10')), 10); // capped at the target
      expect(book.isUnlocked(_a('railLay_win10')), isTrue);
      expect(book.value(_a('railLay_perfect10')), 0);
      expect(book.value(_a('railLay_stars60')), 24);
      expect(book.isUnlocked(_a('railLay_silver')), isFalse);
    });

    test('endless goals read the best run', () async {
      final book = AchievementBook(
        Progress(
          await _prefs({
            'best_cogClash': 12,
            'best_totterTower': 45, // 4.5 blocks
            'endless_best': 7,
            'rush_best': 20,
          }),
        ),
      );
      expect(book.isUnlocked(_a('cogClash_endless')), isTrue);
      expect(book.value(_a('totterTower_endless')), 4);
      expect(book.value(_a('colorFlow_endless')), 7);
      expect(book.isUnlocked(_a('colorFlow_rush')), isTrue);
    });

    test('Color Flow counts its level modes', () async {
      final book = AchievementBook(
        Progress(
          await _prefs({
            ..._wins('levels', 3, stars: 3),
            ..._wins('moves', 2, stars: 3),
            ..._wins('timed', 1),
          }),
        ),
      );
      expect(book.isUnlocked(_a('colorFlow_win1')), isTrue);
      expect(book.value(_a('colorFlow_win25')), 3);
      expect(book.value(_a('colorFlow_modes')), 3);
      expect(book.value(_a('colorFlow_perfect10')), 5);
      expect(book.value(_a('colorFlow_silver')), 16);
    });

    test('arcade goals: games, total stars, streaks, mastery', () async {
      final book = AchievementBook(
        Progress(
          await _prefs({
            ..._stars('beadBelt', 90), // levels 1 to 30 at 3 stars: Crown
            ..._stars('gateDrop', 75), // Gold
            ..._stars('shikaku', 15), // Bronze
            ..._stars('mooMunch', 30), // secret, not a game here
            'stars_daily_20260101': 2,
            'daily_longest': 7,
          }),
        ),
      );
      expect(book.value(_a('arcade_games3')), 3);
      expect(book.isUnlocked(_a('arcade_games3')), isTrue);
      // Color Flow's daily counts as a Color Flow win.
      expect(book.value(_a('arcade_games10')), 4);
      expect(book.value(_a('arcade_stars250')), 212);
      expect(book.isUnlocked(_a('arcade_daily7')), isTrue);
      expect(book.value(_a('arcade_bronzeAll')), 3);
      expect(book.value(_a('arcade_gold3')), 2);
      expect(book.isUnlocked(_a('arcade_crown1')), isTrue);
    });

    test('completing a set gives its title', () async {
      final book = AchievementBook(
        Progress(await _prefs(_stars('railLay', 90))),
      );
      expect(book.isComplete(achievementSetById('railLay')!), isTrue);
      expect(book.titles, ['Rail Baron']);
    });

    test('gained lists only the newly unlocked ones', () {
      expect(
        AchievementBook.gained(
          {'kings_win1'},
          {'kings_win1', 'kings_win10'},
        ).map((a) => a.id),
        ['kings_win10'],
      );
    });
  });

  group('seen', () {
    test('unlocks are new until marked seen', () async {
      final prefs = await _prefs({..._migrated, ..._wins('icePush', 10)});
      final book = AchievementBook(Progress(prefs));
      final set = achievementSetById('icePush')!;
      expect(book.hasNew, isTrue);
      expect(book.newCount(set), 2);
      expect(book.isNew(_a('icePush_win30')), isFalse); // locked
      await book.markSeen([_a('icePush_win1')]);
      expect(book.newCount(set), 1);
      await book.markSeen(set.achievements);
      expect(book.hasNew, isFalse);
      expect(prefs.getStringList(AchievementBook.seenKey), [
        'icePush_win1',
        'icePush_win10',
      ]);
      expect(AchievementBook(Progress(prefs)).hasNew, isFalse);
    });

    test('migration marks old unlocks seen and drops the album', () async {
      final prefs = await _prefs({
        ..._wins('kings', 10),
        'album_seen': ['kings_0'],
      });
      final book = AchievementBook(Progress(prefs));
      expect(book.hasNew, isFalse);
      await book.migrate();
      expect(prefs.getStringList(AchievementBook.seenKey), [
        'kings_win1',
        'kings_win10',
      ]);
      expect(prefs.containsKey('album_seen'), isFalse);
      expect(book.hasNew, isFalse);
      // Unlocks after the migration are new.
      await Progress(prefs).recordGameStars('kings', 11, 3);
      await Progress(prefs).recordGameStars('kings', 12, 3);
      expect(book.hasNew, isFalse);
      await prefs.setStringList(AchievementBook.seenKey, ['kings_win1']);
      expect(book.isNew(_a('kings_win10')), isTrue);
      // Running it again keeps the saved list.
      await book.migrate();
      expect(prefs.getStringList(AchievementBook.seenKey), ['kings_win1']);
    });

    test('migration drops the old Daily 3 keys', () async {
      final prefs = await _prefs({
        ..._migrated,
        'daily3': '{"day":20260101,"picks":[],"done":[]}',
        'daily3_streak': '20260101:3',
        'daily3_longest': 3,
        'daily_longest': 7,
        AchievementBook.seenKey: ['arcade_daily3x3', 'arcade_daily7'],
      });
      final book = AchievementBook(Progress(prefs));
      await book.migrate();
      for (final key in AchievementBook.oldDailyThreeKeys) {
        expect(prefs.containsKey(key), isFalse, reason: key);
      }
      // Color Flow's daily streak stays; a removed id in the seen list
      // matches nothing.
      expect(prefs.getInt('daily_longest'), 7);
      expect(book.hasNew, isFalse);
      await book.markSeen(allAchievements);
      expect(book.hasNew, isFalse);
    });
  });

  group('screen', () {
    Future<void> pump(
      WidgetTester tester,
      Progress progress, {
      Size size = const Size(1080, 4000),
      double ratio = 2.5,
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: AchievementsScreen(progress: progress),
        ),
      );
    }

    testWidgets('header, new sets open, semantics, marks seen', (tester) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({..._migrated, ..._stars('kings', 12)});
      final progress = Progress(prefs);
      final book = AchievementBook(progress);
      final unlocked = book.unlockedCount;
      await pump(tester, progress);
      expect(find.text('Achievements'), findsOneWidget);
      expect(
        find.text('$unlocked / ${allAchievements.length}'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          '$unlocked of ${allAchievements.length} achievements unlocked',
        ),
        findsOneWidget,
      );
      // Kings has a new unlock, so it opened by itself.
      expect(find.byKey(const Key('achievement_kings_win1')), findsOneWidget);
      expect(
        find.bySemanticsLabel('Royal Court. Win 10 Kings levels, 4 of 10'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'First Reign. Win a Kings level, 1 of 1, unlocked, new',
        ),
        findsOneWidget,
      );
      expect(find.text('New'), findsNWidgets(2)); // section and tile
      expect(find.text('4 / 10'), findsNWidgets(2)); // wins and perfect
      expect(find.textContaining('Kingmaker'), findsOneWidget);
      // Opening saved the unlock as seen.
      expect(book.hasNew, isFalse);

      // A closed set opens on tap.
      expect(find.byKey(const Key('achievement_arcade_games3')), findsNothing);
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^Whole arcade, \d+ of 10 achievements')),
      );
      await tester.pump();
      expect(
        find.bySemanticsLabel('Explorer. Win a level in 3 games, 1 of 3'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a complete set shows its title', (tester) async {
      final progress = Progress(await _prefs(_stars('railLay', 90)));
      await pump(tester, progress);
      expect(find.text('Rail Baron'), findsOneWidget); // title pill
      expect(find.text('6 / 6 · Rail Baron'), findsOneWidget);
    });

    testWidgets('no overflow at 2x text on a 360 wide screen', (tester) async {
      final prefs = await _prefs({
        ..._migrated,
        ..._stars('kings', 12),
        ..._stars('totterTower', 40),
        ..._wins('levels', 2),
      });
      await pump(
        tester,
        Progress(prefs),
        size: const Size(360, 800),
        ratio: 1,
        textScale: 2,
      );
      await tester.tap(find.text('Whole arcade'));
      await tester.pump();
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 80; i++) {
        await tester.drag(list, const Offset(0, -300));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Bolt Out'), findsOneWidget);
    });
  });

  group('hub', () {
    Future<void> pumpHub(WidgetTester tester, SharedPreferences prefs) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
        ),
      );
    }

    testWidgets('button has no dot without new unlocks', (tester) async {
      await pumpHub(tester, await _prefs(_migrated));
      expect(byTooltip('Achievements'), findsOneWidget);
      expect(find.byKey(const Key('achievements_new_dot')), findsNothing);
    });

    testWidgets('dot shows for new unlocks and goes once seen', (tester) async {
      await pumpHub(tester, await _prefs({..._migrated, ..._wins('kings', 1)}));
      expect(find.byKey(const Key('achievements_new_dot')), findsOneWidget);
      await tester.tap(byTooltip('Achievements, new unlocked'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('achievement_kings_win1')), findsOneWidget);
      Navigator.of(tester.element(find.byType(AchievementsScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('achievements_new_dot')), findsNothing);
    });
  });

  group('win card', () {
    Future<ArcadeLevelGame> pumpLevel(
      WidgetTester tester,
      SharedPreferences prefs,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeLevelScreen(
            game: ArcadeGame.beadBelt,
            progress: Progress(prefs),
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

    testWidgets('a win that unlocks one names it', (tester) async {
      final game = await pumpLevel(tester, await _prefs(_migrated));
      game.result.value = const ArcadeResult.won(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.textContaining('Achievement unlocked: First Scoop'),
        findsOneWidget,
      );
    });

    testWidgets('a win without an unlock has no line', (tester) async {
      final game = await pumpLevel(
        tester,
        await _prefs({..._migrated, 'stars_beadBelt_5': 1}),
      );
      game.result.value = const ArcadeResult.won(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Level complete'), findsOneWidget);
      expect(find.textContaining('Achievement unlocked'), findsNothing);
    });
  });
}
