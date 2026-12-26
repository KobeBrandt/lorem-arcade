import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/color_symbol.dart';

import 'support/english.dart';

/// Contrast WCAG 2.2 (1.4.11) asks of a graphic that carries meaning.
const double _minContrast = 3;

void main() {
  final palettes = {
    'color-blind': colorBlindStyle.palette,
    for (final theme in BlockTheme.values) theme.title: theme.palette,
  };
  for (final MapEntry(key: name, value: palette) in palettes.entries) {
    test('shapes stand out on every color of the $name palette', () {
      for (final color in palette) {
        final mark = symbolColorOn(color);
        expect(mark.a, 1);
        expect(contrastRatio(mark, color), greaterThan(_minContrast));
      }
    });
  }
}
