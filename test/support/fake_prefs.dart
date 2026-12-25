import 'package:shared_preferences/shared_preferences.dart';

/// Real preferences whose every write first runs [onWrite]: to wait, to
/// throw, or to answer false.
class FakePrefs implements SharedPreferences {
  FakePrefs(this.real, {required this.onWrite, this.afterWrite});

  /// Numbers another browser tab saved, seen after a [reload].
  final Map<String, int> otherTab = {};

  @override
  Future<void> reload() async {
    for (final MapEntry(:key, :value) in otherTab.entries) {
      await real.setInt(key, value);
    }
    otherTab.clear();
  }

  final SharedPreferences real;

  /// Runs once the value is in memory, as on a real phone. False or an
  /// error means that it is not saved.
  final Future<bool> Function() onWrite;

  /// Runs after every write with all values as they are then.
  final void Function(Map<String, Object> values)? afterWrite;

  Future<bool> _write(Future<bool> write) async {
    final snapshot = {for (final key in real.getKeys()) key: real.get(key)!};
    await write;
    final saved = await onWrite();
    afterWrite?.call(snapshot);
    return saved;
  }

  @override
  Set<String> getKeys() => real.getKeys();
  @override
  Object? get(String key) => real.get(key);
  @override
  bool? getBool(String key) => real.getBool(key);
  @override
  int? getInt(String key) => real.getInt(key);
  @override
  double? getDouble(String key) => real.getDouble(key);
  @override
  String? getString(String key) => real.getString(key);
  @override
  List<String>? getStringList(String key) => real.getStringList(key);
  @override
  bool containsKey(String key) => real.containsKey(key);
  @override
  Future<bool> setBool(String key, bool value) =>
      _write(real.setBool(key, value));
  @override
  Future<bool> setInt(String key, int value) => _write(real.setInt(key, value));
  @override
  Future<bool> setDouble(String key, double value) =>
      _write(real.setDouble(key, value));
  @override
  Future<bool> setString(String key, String value) =>
      _write(real.setString(key, value));
  @override
  Future<bool> setStringList(String key, List<String> value) =>
      _write(real.setStringList(key, value));
  @override
  Future<bool> remove(String key) => _write(real.remove(key));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
