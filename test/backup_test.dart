import 'dart:convert';
import 'dart:io' show gzip;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/backup.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/backup_section.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

const Map<String, Object> _saved = {
  'setting_sound': false,
  'level': 7,
  'stars_levels_1': 3,
  'stars_levels_2': 2,
  'best_time_levels': 12.5,
  'whole_double': 4.0,
  'daily': '20261203:4',
  'achievements_seen': ['a', 'b'],
};

String _code(Map<String, Object?> json) =>
    backupCodePrefix +
    base64Url.encode(gzip.encode(utf8.encode(jsonEncode(json))));

Map<String, Object?> _json({
  Object? app = backupAppId,
  Object? version = backupVersion,
  Object? data = const {},
}) => {
  'app': app,
  'version': version,
  'createdAt': '2026-12-01T10:00:00.000Z',
  'data': data,
};

/// Real preferences whose write number [failAt] fails, and every later
/// one too with [keepFailing].
class _FailingPrefs implements SharedPreferences {
  _FailingPrefs(this._real, {required this.failAt, this.keepFailing = false});

  final SharedPreferences _real;
  final int failAt;
  final bool keepFailing;
  VoidCallback? onFail;
  int _writes = 0;

  Future<bool> _write(Future<bool> Function() write) {
    _writes++;
    if (_writes == failAt || (keepFailing && _writes > failAt)) {
      onFail?.call();
      return Future.value(false);
    }
    return write();
  }

  @override
  Set<String> getKeys() => _real.getKeys();

  @override
  Object? get(String key) => _real.get(key);

  @override
  Future<bool> setInt(String key, int value) =>
      _write(() => _real.setInt(key, value));

  @override
  Future<bool> setBool(String key, bool value) =>
      _write(() => _real.setBool(key, value));

  @override
  Future<bool> remove(String key) => _write(() => _real.remove(key));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('export and import', () {
    test('round trip keeps every key and type', () async {
      final prefs = await _prefs(_saved);
      final code = exportBackupCode(prefs);
      expect(code, startsWith(backupCodePrefix));

      await prefs.clear();
      await prefs.setInt('other', 1);
      await restoreBackup(prefs, parseBackup(code));

      expect(snapshotPrefs(prefs), _saved);
      expect(prefs.get('whole_double'), isA<double>());
      expect(prefs.get('level'), isA<int>());
      expect(prefs.getStringList('achievements_seen'), ['a', 'b']);
      expect(prefs.containsKey('other'), isFalse);
    });

    test('a code with one wrong character never gives other data', () async {
      final prefs = await _prefs({
        ..._saved,
        for (final id in ['douse', 'icePush', 'kings', 'shikaku']) ...{
          'level_$id': 12,
          'stars_${id}_1': 3,
        },
      });
      final saved = snapshotPrefs(prefs);
      final code = exportBackupCode(prefs);
      expect(
        parseBackup('${code.substring(0, 30)}\n${code.substring(30)}').data,
        saved,
      );
      for (var i = backupCodePrefix.length; i < code.length; i++) {
        for (final other in 'A7z_'.split('')) {
          final broken = code.replaceRange(i, i + 1, other);
          try {
            expect(parseBackup(broken).data, saved, reason: 'at $i: $other');
          } on BackupException {
            // Refused, as it should be.
          }
        }
      }
    });

    test('plain backup JSON is accepted too', () async {
      final prefs = await _prefs(_saved);
      final json = exportBackupJson(prefs, now: DateTime.utc(2026, 12, 4));
      final decoded = jsonDecode(json) as Map<String, Object?>;
      expect(decoded['app'], backupAppId);
      expect(decoded['version'], backupVersion);
      expect(decoded['createdAt'], '2026-12-04T00:00:00.000Z');

      final backup = parseBackup('  $json\n');
      expect(backup.data, _saved);
      expect(backup.levelStars, 5);
      expect(backup.valueCount, _saved.length);
    });

    test('restored progress is read by Progress and Settings', () async {
      final prefs = await _prefs(_saved);
      final code = exportBackupCode(prefs);
      await prefs.clear();
      final settings = Settings(prefs);
      var heard = 0;
      settings.addListener(() => heard++);

      await restoreBackup(prefs, parseBackup(code));
      settings.reload();

      expect(settings.sound, isFalse);
      expect(Progress(prefs).totalStars, greaterThanOrEqualTo(5));
      expect(heard, 1);
    });
  });

  test(
    'a key that holds a double is written as one, also when whole',
    () async {
      final prefs = await _prefs({'setting_music_volume': 1.0});
      final json = jsonDecode(exportBackupJson(prefs)) as Map<String, Object?>;
      final data = json['data']! as Map<String, Object?>;
      expect(data['setting_music_volume'], {'t': 'double', 'v': 1.0});
    },
  );

  group('rejects', () {
    void rejects(String text, String message) => expect(
      () => parseBackup(text),
      throwsA(
        isA<BackupException>().having(
          (e) => e.message(englishTexts),
          'message',
          message,
        ),
      ),
    );

    test('empty and garbage text', () {
      rejects('   ', 'Paste a backup code.');
      rejects('hello there', 'This is not a valid backup code.');
      rejects('${backupCodePrefix}AAAA', 'This is not a valid backup code.');
      rejects('{not json', 'This is not a valid backup code.');
      rejects('[1, 2]', 'This is not a valid backup code.');
    });

    test('a backup of another app', () {
      rejects(
        _code(_json(app: 'other_app')),
        'This backup is not from Lorem Arcade.',
      );
    });

    test('a newer or unknown version', () {
      rejects(
        _code(_json(version: backupVersion + 1)),
        'This backup is from a newer version. Update the app first.',
      );
      rejects(_code(_json(version: '1')), 'This backup has an unknown format.');
      rejects(_code(_json(version: 0)), 'This backup has an unknown format.');
    });

    test('unknown types and values that do not match their type', () {
      const damaged = 'This backup is damaged.';
      for (final entry in [
        {'t': 'map', 'v': 1},
        {'t': 'int', 'v': 'seven'},
        {'t': 'int', 'v': 1.5},
        {'t': 'bool', 'v': 1},
        {
          't': 'stringList',
          'v': ['a', 2],
        },
        {'t': 'string'},
        'raw',
      ]) {
        rejects(_code(_json(data: {'key': entry})), damaged);
      }
      rejects(_code(_json(data: [1])), damaged);
      rejects(
        _code(
          _json(
            data: {
              '': {'t': 'int', 'v': 1},
            },
          ),
        ),
        damaged,
      );
    });

    test('values the app cannot read under their key', () {
      for (final (key, type, value) in <(String, String, Object)>[
        ('level_isleLink', 'int', -4),
        ('level', 'int', 0),
        ('played_kings', 'int', 9223372036854775807),
        ('level', 'string', '7'),
        ('setting_sound', 'int', 1),
        ('setting_music_volume', 'int', 1),
        ('stars_levels_1', 'int', 4),
        ('best_time_levels', 'int', 12),
        ('best_mooMunch', 'double', 12.0),
        ('hub_hidden', 'string', 'colorFlow'),
        ('saved_levels', 'bool', true),
        ('hint_seen_douse', 'int', 1),
      ]) {
        rejects(
          _code(
            _json(
              data: {
                key: {'t': type, 'v': value},
              },
            ),
          ),
          'This backup is damaged.',
        );
      }
    });

    test('codes that unzip to more than the size limit', () {
      final huge = 'x' * (backupMaxBytes + 10);
      final code =
          backupCodePrefix + base64Url.encode(gzip.encode(utf8.encode(huge)));
      expect(code.length, lessThan(backupMaxBytes));
      rejects(code, 'This backup is too large.');
      rejects('{${' ' * backupMaxBytes}}', 'This backup is too large.');
    });

    test('a failed import leaves saved values untouched', () async {
      final prefs = await _prefs(_saved);
      final bad = _code(
        _json(
          data: {
            'level': {'t': 'int', 'v': 99},
            'broken': {'t': 'blob', 'v': 1},
          },
        ),
      );
      expect(() => parseBackup(bad), throwsA(isA<BackupException>()));
      expect(snapshotPrefs(prefs), _saved);
    });
  });

  group('a restore that stops halfway', () {
    const backup = {'level': 9, 'stars_levels_1': 3, 'setting_sound': true};

    test('has removed nothing before every new value is saved', () async {
      final prefs = _FailingPrefs(await _prefs(_saved), failAt: 3);
      final before = Map.of(_saved);
      Map<String, Object>? halfway;
      prefs.onFail = () => halfway = snapshotPrefs(prefs);
      await expectLater(
        restoreBackup(
          prefs,
          Backup(createdAt: DateTime(2026), data: Map.of(backup)),
        ),
        throwsA(isA<BackupException>()),
      );
      expect(halfway!.keys, containsAll(before.keys));
      expect(snapshotPrefs(prefs), before);
    });

    test('says so when the old values cannot be put back', () async {
      final prefs = _FailingPrefs(
        await _prefs(_saved),
        failAt: 2,
        keepFailing: true,
      );
      await expectLater(
        restoreBackup(
          prefs,
          Backup(createdAt: DateTime(2026), data: Map.of(backup)),
        ),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message(englishTexts),
            'message',
            contains('may have changed'),
          ),
        ),
      );
    });
  });

  group('settings screen', () {
    Future<Settings> pumpScreen(
      WidgetTester tester,
      Map<String, Object> values, {
      BackupSharer? share,
      BackupPicker? pickFile,
    }) async {
      final settings = Settings(await _prefs(values));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: share == null && pickFile == null
                ? SettingsScreen(settings: settings)
                : BackupSection(
                    settings: settings,
                    share: share ?? (_) async {},
                    pickFile: pickFile ?? () async => null,
                  ),
          ),
        ),
      );
      return settings;
    }

    Future<void> openRestore(WidgetTester tester) async {
      await tester.scrollUntilVisible(find.text('Restore backup'), 100);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the backup section with labels', (tester) async {
      await pumpScreen(tester, const {});
      await tester.scrollUntilVisible(find.text('Restore backup'), 100);
      expect(find.text('Backup'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Share backup')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Copy code')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Restore backup')), findsOneWidget);
    });

    testWidgets('shares a json file', (tester) async {
      final shared = <ShareParams>[];
      await pumpScreen(tester, _saved, share: (p) async => shared.add(p));
      await tester.tap(find.text('Share backup'));
      await tester.pumpAndSettle();

      expect(shared, hasLength(1));
      final file = shared.single.files!.single;
      expect(shared.single.fileNameOverrides!.single, endsWith('.json'));
      expect(parseBackup(utf8.decode(await file.readAsBytes())).data, _saved);
    });

    testWidgets('shows an error for a bad code and keeps progress', (
      tester,
    ) async {
      final settings = await pumpScreen(tester, _saved);
      await openRestore(tester);
      await tester.enterText(find.byType(TextField), 'nonsense');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('This is not a valid backup code.'), findsOneWidget);
      expect(snapshotPrefs(settings.prefs), _saved);
    });

    testWidgets('restores after confirming', (tester) async {
      final source = await _prefs(_saved);
      final code = exportBackupCode(source);
      final settings = await pumpScreen(tester, const {'level': 1});
      await openRestore(tester);
      await tester.enterText(find.byType(TextField), code);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.textContaining(': 5 level stars.'), findsOneWidget);
      expect(find.textContaining('This replaces'), findsOneWidget);
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();

      expect(snapshotPrefs(settings.prefs), _saved);
      expect(find.text('Backup restored.'), findsOneWidget);
    });

    Future<void> chooseFile(WidgetTester tester) async {
      await tester.tap(find.text('Restore backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose file'));
      await tester.pumpAndSettle();
    }

    testWidgets('restores a chosen file and warns about lost stars', (
      tester,
    ) async {
      final json = exportBackupJson(await _prefs(_saved));
      final settings = await pumpScreen(tester, const {
        'stars_kings_1': 3,
        'stars_kings_2': 3,
        'stars_kings_3': 3,
      }, pickFile: () async => json);
      await chooseFile(tester);
      expect(find.textContaining('Now on this device: 9'), findsOneWidget);
      expect(find.textContaining('you will lose 4 stars'), findsOneWidget);
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(snapshotPrefs(settings.prefs), _saved);
    });

    final failures = <String, (BackupPicker, String)>{
      'too large': (
        () => throw BackupException((_) => 'This file is too large.'),
        'This file is too large.',
      ),
      'not text': (
        () => throw const FormatException(),
        'This file can not be read.',
      ),
      'of another app': (() async => '{}', 'not from Lorem Arcade'),
    };
    for (final MapEntry(key: name, value: (picker, message))
        in failures.entries) {
      testWidgets('a file $name gives an error', (tester) async {
        final settings = await pumpScreen(tester, _saved, pickFile: picker);
        await chooseFile(tester);
        expect(find.textContaining(message), findsOneWidget);
        expect(snapshotPrefs(settings.prefs), _saved);
      });
    }

    testWidgets('choosing no file keeps the dialog open', (tester) async {
      await pumpScreen(tester, _saved, pickFile: () async => null);
      await chooseFile(tester);
      expect(find.text('Choose file'), findsOneWidget);
    });

    testWidgets('cancelling the confirm keeps progress', (tester) async {
      final source = await _prefs(_saved);
      final code = exportBackupCode(source);
      final settings = await pumpScreen(tester, const {'level': 1});
      await openRestore(tester);
      await tester.enterText(find.byType(TextField), code);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(snapshotPrefs(settings.prefs), {'level': 1});
    });
  });
}
