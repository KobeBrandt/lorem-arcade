import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved values whose writes never throw. A browser throws when its
/// storage is full or blocked, Android answers false; either way the write
/// returns false and [failed] turns true, and the game goes on with the
/// values in memory. Reading a value of the wrong type gives null.
class SafePrefs implements SharedPreferences {
  SafePrefs._(this._inner);

  /// [prefs] with safe writes. Wraps only once, so everyone who shares
  /// [prefs] also shares [failed].
  factory SafePrefs.of(SharedPreferences prefs) =>
      prefs is SafePrefs ? prefs : SafePrefs._(prefs);

  final SharedPreferences _inner;

  /// Whether a write failed since the app started.
  final ValueNotifier<bool> failed = ValueNotifier(false);

  Future<bool> _write(Future<bool> Function() write) async {
    var saved = false;
    try {
      saved = await write();
    } on Object catch (error) {
      debugPrint('Saving failed: $error');
    }
    if (!saved) failed.value = true;
    return saved;
  }

  /// Reads the values again, as another browser tab may have changed them.
  /// After a failed write the newest values are only in memory, so they
  /// stay.
  @override
  Future<void> reload() async {
    if (failed.value) return;
    try {
      await _inner.reload();
    } on Object catch (error) {
      debugPrint('Reading saved values failed: $error');
    }
  }

  @override
  Set<String> getKeys() => _inner.getKeys();

  @override
  Object? get(String key) => _inner.get(key);

  /// The value of [key], or null when it is not a [T]: a broken value
  /// counts as none.
  T? _read<T>(String key) => switch (_inner.get(key)) {
    final T value => value,
    _ => null,
  };

  @override
  bool? getBool(String key) => _read(key);

  @override
  int? getInt(String key) => _read(key);

  @override
  double? getDouble(String key) => _read(key);

  @override
  String? getString(String key) => _read(key);

  @override
  List<String>? getStringList(String key) =>
      _inner.get(key) is List ? _inner.getStringList(key) : null;

  @override
  bool containsKey(String key) => _inner.containsKey(key);

  @override
  Future<bool> setBool(String key, bool value) =>
      _write(() => _inner.setBool(key, value));

  @override
  Future<bool> setInt(String key, int value) =>
      _write(() => _inner.setInt(key, value));

  @override
  Future<bool> setDouble(String key, double value) =>
      _write(() => _inner.setDouble(key, value));

  @override
  Future<bool> setString(String key, String value) =>
      _write(() => _inner.setString(key, value));

  @override
  Future<bool> setStringList(String key, List<String> value) =>
      _write(() => _inner.setStringList(key, value));

  @override
  Future<bool> remove(String key) => _write(() => _inner.remove(key));

  @override
  Future<bool> clear() => _write(_inner.clear);

  @override
  @Deprecated('Writes are saved at once.')
  Future<bool> commit() async => true;
}
