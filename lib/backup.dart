import 'dart:convert';

import 'package:archive/archive.dart'
    show ArchiveLimitException, GZipDecoder, GZipEncoder;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:shared_preferences/shared_preferences.dart';

/// Backup and restore of every saved value (progress, settings, unlocks).
///
/// A backup is versioned JSON:
/// `{app: "lorem_arcade", version: 1, createdAt, data: {key: {t, v}}}`.
/// Every key is exported with its type, so keys added later are included.
/// The share code is that JSON, gzipped and base64url-encoded behind
/// [backupCodePrefix].

/// App id written into every backup.
const String backupAppId = 'lorem_arcade';

/// Newest backup format this build reads and the one it writes.
const int backupVersion = 1;

/// Marks a compact backup code.
const String backupCodePrefix = 'LA1:';

/// Largest code or JSON text accepted, before and after unzipping.
const int backupMaxBytes = 1024 * 1024;

/// Stars of a level are saved under keys with this prefix.
const String _starsPrefix = 'stars_';

/// Saved value types and their names in the backup.
enum BackupType { bool, int, double, string, stringList }

/// Why a backup could not be read or restored. [message] is shown to
/// the player.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => 'BackupException: $message';
}

/// A checked backup, ready to restore.
class Backup {
  const Backup({required this.createdAt, required this.data});

  final DateTime createdAt;

  /// Saved values by key: bool, int, double, String or `List<String>`.
  final Map<String, Object> data;

  /// Stars from levels in this backup.
  int get levelStars => levelStarsIn(data);

  /// Number of saved values.
  int get valueCount => data.length;
}

/// Stars from levels in saved [data].
int levelStarsIn(Map<String, Object> data) => data.entries
    .where((e) => e.key.startsWith(_starsPrefix) && e.value is int)
    .fold(0, (sum, e) => sum + (e.value as int));

/// Every saved value in [prefs].
Map<String, Object> snapshotPrefs(SharedPreferences prefs) {
  final values = <String, Object>{};
  for (final key in prefs.getKeys()) {
    final value = prefs.get(key);
    if (value is List) {
      values[key] = List<String>.from(value);
    } else if (value != null) {
      values[key] = value;
    }
  }
  return values;
}

/// Backup JSON of every saved value in [prefs].
String exportBackupJson(SharedPreferences prefs, {DateTime? now}) {
  final data = snapshotPrefs(prefs);
  final keys = data.keys.toList()..sort();
  return jsonEncode({
    'app': backupAppId,
    'version': backupVersion,
    'createdAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'data': {for (final key in keys) key: _encodeValue(key, data[key]!)},
  });
}

/// Compact share code of every saved value in [prefs].
String exportBackupCode(SharedPreferences prefs, {DateTime? now}) {
  final json = exportBackupJson(prefs, now: now);
  final zipped = const GZipEncoder().encodeBytes(utf8.encode(json));
  return backupCodePrefix + base64Url.encode(zipped).replaceAll('=', '');
}

/// In a browser a whole double such as 1.0 also counts as an int, so a
/// key that is known to hold a double is always written as one.
Map<String, Object> _encodeValue(String key, Object value) {
  final type = switch (value) {
    num() when _typeOf(key) == BackupType.double => BackupType.double,
    bool() => BackupType.bool,
    int() => BackupType.int,
    double() => BackupType.double,
    String() => BackupType.string,
    List<String>() => BackupType.stringList,
    _ => throw ArgumentError.value(value, 'value', 'unsupported type'),
  };
  return {'t': type.name, 'v': value};
}

/// Reads a backup code or backup JSON. Throws [BackupException] with a
/// message for the player when it is not a valid backup of this app.
Backup parseBackup(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) throw const BackupException('Paste a backup code.');
  if (trimmed.length > backupMaxBytes) {
    throw const BackupException('This backup is too large.');
  }
  final json = trimmed.startsWith('{') ? trimmed : _unzipCode(trimmed);
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    throw const BackupException('This is not a valid backup code.');
  }
  return _readBackup(decoded);
}

String _unzipCode(String code) {
  var body = code.replaceAll(RegExp(r'\s'), '');
  if (body.startsWith(backupCodePrefix)) {
    body = body.substring(backupCodePrefix.length);
  }
  try {
    final zipped = base64Url.decode(base64Url.normalize(body));
    return utf8.decode(_gunzipLimited(zipped));
  } on BackupException {
    rethrow;
  } on Object {
    throw const BackupException('This is not a valid backup code.');
  }
}

/// Unzips [zipped], stopping as soon as the output passes
/// [backupMaxBytes]. Works in the browser too, unlike `dart:io`.
List<int> _gunzipLimited(List<int> zipped) {
  try {
    return const GZipDecoder().decodeBytes(
      zipped,
      throwOnError: true,
      verify: true,
      maxOutputSize: backupMaxBytes,
    );
  } on ArchiveLimitException {
    throw const BackupException('This backup is too large.');
  }
}

Backup _readBackup(Object? decoded) {
  if (decoded is! Map<String, Object?>) {
    throw const BackupException('This is not a valid backup code.');
  }
  if (decoded['app'] != backupAppId) {
    throw const BackupException('This backup is not from Lorem Arcade.');
  }
  final version = decoded['version'];
  if (version is! int || version < 1) {
    throw const BackupException('This backup has an unknown format.');
  }
  if (version > backupVersion) {
    throw const BackupException(
      'This backup is from a newer version. Update the app first.',
    );
  }
  final createdAt = DateTime.tryParse('${decoded['createdAt']}');
  final data = decoded['data'];
  if (createdAt == null || data is! Map<String, Object?>) {
    throw const BackupException('This backup is damaged.');
  }
  return Backup(
    createdAt: createdAt,
    data: {
      for (final entry in data.entries)
        entry.key: _decodeValue(entry.key, entry.value),
    },
  );
}

Object _decodeValue(String key, Object? entry) {
  const damaged = BackupException('This backup is damaged.');
  if (key.isEmpty || entry is! Map<String, Object?>) throw damaged;
  final value = entry['v'];
  final type = BackupType.values.where((t) => t.name == entry['t']);
  if (type.isEmpty) throw damaged;
  final decoded = switch (type.single) {
    BackupType.bool when value is bool => value,
    BackupType.int when value is int => value,
    BackupType.double when value is num => value.toDouble(),
    BackupType.string when value is String => value,
    BackupType.stringList
        when value is List && value.every((v) => v is String) =>
      List<String>.from(value),
    _ => throw damaged,
  };
  if (!_fits(key, decoded)) throw damaged;
  return decoded;
}

/// Saved keys with a fixed name, by the type the app reads them as.
const Map<String, BackupType> _keyTypes = {
  'setting_haptics': BackupType.bool,
  'setting_sound': BackupType.bool,
  'setting_color_blind': BackupType.bool,
  'setting_left_handed': BackupType.bool,
  'setting_theme': BackupType.string,
  'setting_motion': BackupType.string,
  'setting_game_speed': BackupType.string,
  'setting_sound_volume': BackupType.double,
  'setting_background': BackupType.string,
  'setting_celebration': BackupType.string,
  'setting_sound_pack': BackupType.string,
  'setting_music': BackupType.string,
  'setting_music_volume': BackupType.double,
  'hub_hidden': BackupType.stringList,
  'hub_order': BackupType.stringList,
  'hub_view': BackupType.string,
  'hub_sort': BackupType.string,
  'hub_favorites': BackupType.stringList,
  'hub_filter': BackupType.string,
  'hub_just_some': BackupType.bool,
  'hub_picked': BackupType.stringList,
  'level': BackupType.int,
  'endless_best': BackupType.int,
  'rush_best': BackupType.int,
  'endless_points': BackupType.int,
  'daily': BackupType.string,
  'daily_longest': BackupType.int,
  'moo_munch_unlocked': BackupType.bool,
  'star_stitch_unlocked': BackupType.bool,
  'achievements_seen': BackupType.stringList,
};

/// Types of the keys saved per game or mode, by prefix. The first match
/// counts, so 'best_time_' stands before 'best_'.
const List<(String, BackupType)> _prefixTypes = [
  ('best_time_', BackupType.double),
  ('best_', BackupType.int),
  ('level_', BackupType.int),
  (_starsPrefix, BackupType.int),
  ('points_', BackupType.int),
  ('played_', BackupType.int),
  ('hint_seen_', BackupType.bool),
  ('tutorial_seen_', BackupType.bool),
  ('saved_', BackupType.string),
];

/// The type the app reads [key] as, or null for a key it does not know.
BackupType? _typeOf(String key) =>
    _keyTypes[key] ??
    _prefixTypes.where((p) => key.startsWith(p.$1)).firstOrNull?.$2;

/// Whether the app can read [value] under [key]. A wrong type would make
/// it crash at every start, and a level below 1 does not exist. Keys this
/// build does not know are kept as they are.
bool _fits(String key, Object value) {
  return switch (_typeOf(key)) {
    null => true,
    BackupType.bool => value is bool,
    BackupType.int => value is int && _inRange(key, value),
    BackupType.double => value is double && value.isFinite && value >= 0,
    BackupType.string => value is String,
    BackupType.stringList => value is List<String>,
  };
}

/// Latest moment a [DateTime] can hold, in milliseconds.
const int _maxDateMs = 8640000000000000;

bool _inRange(String key, int value) {
  if (key == 'level' || key.startsWith('level_')) return value >= 1;
  if (key.startsWith(_starsPrefix)) return value >= 0 && value <= 3;
  if (key.startsWith('played_')) return value >= 0 && value <= _maxDateMs;
  return value >= 0;
}

/// Replaces every saved value in [prefs] with [backup]. When a write
/// fails, the values from before are put back and a [BackupException]
/// is thrown.
Future<void> restoreBackup(SharedPreferences prefs, Backup backup) async {
  final before = snapshotPrefs(prefs);
  try {
    await _replaceAll(prefs, backup.data);
  } on Object {
    try {
      await _replaceAll(prefs, before);
    } on Object {
      throw const BackupException(
        'Could not restore, and some progress may have changed. '
        'Restore the backup again.',
      );
    }
    throw const BackupException('Could not restore. Nothing was changed.');
  }
}

/// Makes [prefs] hold exactly [values]. New values are written before old
/// keys go, so when the app is closed halfway no progress is lost that is
/// in both.
Future<void> _replaceAll(
  SharedPreferences prefs,
  Map<String, Object> values,
) async {
  final current = snapshotPrefs(prefs);
  for (final MapEntry(:key, :value) in values.entries) {
    if (_sameValue(current[key], value)) continue;
    final ok = switch (value) {
      bool() => await prefs.setBool(key, value),
      int() => await prefs.setInt(key, value),
      double() => await prefs.setDouble(key, value),
      String() => await prefs.setString(key, value),
      List<String>() => await prefs.setStringList(key, value),
      _ => false,
    };
    if (!ok) throw StateError('write failed for $key');
  }
  for (final key in current.keys) {
    if (values.containsKey(key)) continue;
    if (!await prefs.remove(key)) throw StateError('remove failed for $key');
  }
}

/// Whether [a] and [b] are the same value of the same type.
bool _sameValue(Object? a, Object b) {
  if (a is List<String> && b is List<String>) return listEquals(a, b);
  return a.runtimeType == b.runtimeType && a == b;
}
