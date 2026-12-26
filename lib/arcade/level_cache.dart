import 'dart:async';
import 'dart:isolate';

/// Keeps the last built levels of one game, and builds levels ahead in
/// the background for games whose level search is slow.
///
/// [K] is the level number, or a record for games with more inputs. The
/// built value is shared, so a game must never change it.
class LevelCache<K extends Object, T extends Object> {
  /// [_build] must be a top-level or static function: it runs in another
  /// isolate, which can not take a closure over a live object.
  LevelCache(this._build);

  final T Function(K key) _build;

  /// Levels kept per game: the current one, its neighbours for a restart
  /// and the one built ahead.
  static const int size = 8;

  /// Whether [prepare] may use a background isolate. `main` turns it on;
  /// widget tests run on a fake clock where an isolate never answers.
  static bool background = false;

  final Map<K, T> _built = {};
  final Map<K, Future<void>> _pending = {};

  bool has(K key) => _built.containsKey(key);

  /// The level for [key], built right here when it is not ready yet.
  T of(K key) {
    final ready = _built.remove(key) ?? _build(key);
    _keep(key, ready);
    return ready;
  }

  /// Builds the level for [key] in the background. Returns null when
  /// there is nothing to wait for. The future never fails: when the
  /// background build breaks, [of] builds the level itself.
  Future<void>? prepare(K key) {
    if (!background || has(key)) return null;
    return _pending[key] ??= _prepare(key);
  }

  Future<void> _prepare(K key) async {
    try {
      final level = await _inBackground(_build, key);
      if (!has(key)) _keep(key, level);
    } on Object {
      // [of] builds it on the spot, and shows the error if there is one.
    } finally {
      unawaited(_pending.remove(key));
    }
  }

  /// Static, so the closure holds only its two arguments.
  static Future<T> _inBackground<K, T>(T Function(K) build, K key) =>
      Isolate.run(() => build(key));

  /// Adds a level as the newest and drops the oldest over [size].
  void _keep(K key, T level) {
    _built[key] = level;
    if (_built.length > size) _built.remove(_built.keys.first);
  }
}
