import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/album/sticker_album.dart';
import 'package:lorem_arcade/album/sticker_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/album_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// [stars] stars in [id], as full 3-star levels plus a rest level.
Map<String, Object> _stars(String id, int stars) => {
  for (var i = 0; i < stars ~/ 3; i++) 'stars_${id}_${i + 1}': 3,
  if (stars % 3 > 0) 'stars_${id}_${stars ~/ 3 + 1}': stars % 3,
};

StickerSet _set(String id) => stickerSetById(id)!;

/// Scrolls the album to the tile of set [id] and opens it.
Future<void> _openSet(WidgetTester tester, String id) async {
  final tile = find.byKey(Key('set_$id'));
  await tester.scrollUntilVisible(
    tile,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
}

void main() {
  group('catalog', () {
    test('one set per hub game except Moo Munch, plus feats', () {
      final games = stickerSets.where((s) => s.isGameSet).toList();
      expect(games, hasLength(24));
      expect(
        games.map((s) => s.game).toSet(),
        HubGame.values.where((g) => g != HubGame.mooMunch).toSet(),
      );
      expect(stickerSetById('feats'), isNotNull);
      final ids = allStickers.map((s) => s.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final set in stickerSets) {
        expect(set.stickers, hasLength(6), reason: set.id);
      }
      expect(_set('cogClash').masterTitle, 'Cog Master');
    });

    test('game stickers unlock at 3, 9, 18, 30, 45 and 60 stars', () {
      expect(
        _set('douse').stickers.map((s) => s.target),
        stickerStarThresholds,
      );
    });
  });

  group('earning', () {
    test('stickers follow the stars of their own game', () async {
      final album = StickerAlbum(
        Progress(
          await _prefs({..._stars('cogClash', 10), ..._stars('kings', 2)}),
        ),
      );
      final cog = _set('cogClash');
      expect(album.setStars(cog), 10);
      expect(album.earnedCount(cog), 2);
      expect(album.isEarned(cog.stickers[1]), isTrue);
      expect(album.isEarned(cog.stickers[2]), isFalse);
      expect(album.hint(cog.stickers[2]), '8 more stars in Cog Clash');
      expect(album.earnedCount(_set('kings')), 0);
      expect(album.hint(_set('kings').stickers[0]), '1 more star in Kings');
      expect(album.isComplete(cog), isFalse);
    });

    test('Color Flow counts every level mode and the daily', () async {
      final album = StickerAlbum(
        Progress(
          await _prefs({
            'stars_levels_1': 3,
            'stars_moves_1': 3,
            'stars_daily_20260101': 3,
            ..._stars('beadBelt', 3),
          }),
        ),
      );
      expect(album.setStars(_set('colorFlow')), 9);
      expect(album.earnedCount(_set('colorFlow')), 2);
    });

    test('feats count games, total stars and the daily streak', () async {
      final album = StickerAlbum(
        Progress(
          await _prefs({
            ..._stars('beadBelt', 30),
            ..._stars('gateDrop', 15),
            ..._stars('shikaku', 6),
            'daily_longest': 7,
          }),
        ),
      );
      final feats = _set('feats');
      expect(album.gamesWon, 3);
      expect(album.isEarned(feats.stickers[0]), isTrue); // 3 games
      expect(album.isEarned(feats.stickers[1]), isFalse); // 10 games
      expect(album.hint(feats.stickers[1]), 'Win a level in 7 more games');
      expect(album.isEarned(feats.stickers[2]), isTrue); // 50 stars
      expect(album.hint(feats.stickers[3]), '49 more stars in any game');
      expect(album.isEarned(feats.stickers[5]), isTrue); // 7-day streak
    });

    test('a full set gives its title; 5, 10, 20 sets give covers', () async {
      final ids = stickerSets.where((s) => s.isGameSet).map((s) => s.id);
      Future<StickerAlbum> withFull(int count) async {
        final values = <String, Object>{};
        for (final id in ids.take(count)) {
          if (id == 'colorFlow') {
            values.addAll(_stars('levels', 60));
          } else {
            values.addAll(_stars(id, 60));
          }
        }
        return StickerAlbum(Progress(await _prefs(values)));
      }

      final one = await withFull(1);
      expect(one.isComplete(_set('colorFlow')), isTrue);
      expect(one.titles, contains('Flow Master'));
      expect(one.cover, AlbumCover.plain);
      expect((await withFull(5)).cover, AlbumCover.silver);
      expect((await withFull(10)).cover, AlbumCover.gold);
      final all = await withFull(20);
      expect(all.cover, AlbumCover.prism);
      expect(all.completedGameSets, 20);
      expect(all.cover.next, isNull);
    });

    test('gained lists only the stickers that are new', () {
      expect(
        StickerAlbum.gained(
          {'cogClash_0'},
          {'cogClash_0', 'cogClash_1'},
        ).map((s) => s.id),
        ['cogClash_1'],
      );
    });
  });

  group('seen', () {
    test('earned stickers are new until marked seen', () async {
      final prefs = await _prefs(_stars('icePush', 9));
      final album = StickerAlbum(Progress(prefs));
      final set = _set('icePush');
      expect(album.hasNew, isTrue);
      expect(album.newCount(set), 2);
      expect(album.isNew(set.stickers[2]), isFalse); // locked
      await album.markSeen([set.stickers[0]]);
      expect(album.newCount(set), 1);
      await album.markSeen(set.stickers.take(2));
      expect(album.hasNew, isFalse);
      expect(prefs.getStringList(StickerAlbum.seenKey), [
        'icePush_0',
        'icePush_1',
      ]);
      // Seen state survives a new album over the same prefs.
      expect(StickerAlbum(Progress(prefs)).hasNew, isFalse);
    });
  });

  group('album screen', () {
    testWidgets('shows sets, locked hints, new glow and marks seen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final prefs = await _prefs({
        ..._stars('railLay', 60),
        ..._stars('beamBend', 4),
      });
      final progress = Progress(prefs);
      await tester.pumpWidget(
        MaterialApp(home: AlbumScreen(progress: progress)),
      );
      expect(find.text('Sticker album'), findsOneWidget);
      expect(find.text('Rail Lay'), findsOneWidget);
      // Rail Lay is complete: its title shows on the tile and as a pill.
      expect(find.text('Rail Baron'), findsNWidgets(2));
      FoilFrame foil(String id) =>
          tester.widget<FoilFrame>(find.byKey(Key('set_$id')));
      expect(foil('railLay').shiny, isTrue);
      expect(foil('colorFlow').shiny, isFalse);
      expect(find.byKey(const Key('album_cover_plain')), findsOneWidget);

      await _openSet(tester, 'beamBend');
      await tester.pumpAndSettle();
      expect(find.text('4 stars in Beam Bend'), findsOneWidget);
      expect(find.text('Mirror'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      expect(find.text('5 more stars in Beam Bend'), findsOneWidget);
      expect(find.textContaining('Light Bender'), findsOneWidget);
      // Opening the page saved the earned sticker as seen.
      expect(
        StickerAlbum(progress).isNew(_set('beamBend').stickers[0]),
        isFalse,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await _openSet(tester, 'railLay');
      await tester.pumpAndSettle();
      expect(find.textContaining('Set complete'), findsOneWidget);
      expect(find.text('Earned'), findsNWidgets(6));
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

    testWidgets('album button has no dot without new stickers', (tester) async {
      await pumpHub(tester, await _prefs());
      expect(find.byTooltip('Sticker album'), findsOneWidget);
      expect(find.byKey(const Key('album_new_dot')), findsNothing);
    });

    testWidgets('dot shows for new stickers and goes once seen', (
      tester,
    ) async {
      await pumpHub(tester, await _prefs(_stars('kings', 3)));
      expect(find.byKey(const Key('album_new_dot')), findsOneWidget);
      await tester.tap(find.byTooltip('Sticker album, new stickers'));
      await tester.pumpAndSettle();
      await _openSet(tester, 'kings');
      await tester.pumpAndSettle();
      expect(find.text('3 stars in Kings'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      // The album's own back button scrolled away; leave it directly.
      Navigator.of(tester.element(find.byType(AlbumScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('album_new_dot')), findsNothing);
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

    testWidgets('a win that reaches a threshold names the new sticker', (
      tester,
    ) async {
      final game = await pumpLevel(tester, await _prefs());
      game.result.value = const ArcadeResult.won(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('New sticker! Bead'), findsOneWidget);
    });

    testWidgets('a win without a new sticker has no sticker line', (
      tester,
    ) async {
      final game = await pumpLevel(tester, await _prefs());
      game.result.value = const ArcadeResult.won(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Level complete'), findsOneWidget);
      expect(find.textContaining('New sticker!'), findsNothing);
    });
  });
}
