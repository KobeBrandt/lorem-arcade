import 'package:flutter_test/flutter_test.dart';

import 'support/level_digest.dart';

/// Runs on the Dart VM and in a browser (`flutter test --platform chrome`):
/// a level code must give a friend the same level on both. A changed
/// number means that the levels changed for every player.
void main() {
  test('Arrow Out levels are the same on every platform', () {
    expect(arrowOutDigest(40), 2136389996);
  });

  test('Dig Flow levels are the same on every platform', () {
    expect(digFlowDigest(40), 338803743);
  });

  test('Glow Town levels are the same on every platform', () {
    expect(glowTownDigest(24), 1648041968);
  });
}
