import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/cell_shape.dart';

const _cell = 10.0;

Path _shape(List<String> rows, [CellShape? shape]) =>
    (shape ?? CellShape(rows.first.length, rows.length)).of(
      (i) => rows[i ~/ rows.first.length][i % rows.first.length] == '#',
      Offset.zero,
      _cell,
    );

Offset _center(int x, int y) => Offset((x + 0.5) * _cell, (y + 0.5) * _cell);

void main() {
  test('holds the middle of its own cells only', () {
    final random = Random(3);
    for (var round = 0; round < 60; round++) {
      final cols = 1 + random.nextInt(12);
      final rows = 1 + random.nextInt(12);
      final cells = [
        for (var y = 0; y < rows; y++)
          [for (var x = 0; x < cols; x++) random.nextBool() ? '#' : '.'].join(),
      ];
      final path = _shape(cells);
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < cols; x++) {
          expect(
            path.contains(_center(x, y)),
            cells[y][x] == '#',
            reason: '$cells at $x, $y',
          );
        }
      }
    }
  });

  test('rounds the outer corners and keeps holes open', () {
    final path = _shape(['###', '#.#', '###']);
    expect(path.contains(const Offset(0.5, 0.5)), isFalse);
    expect(path.contains(_center(1, 1)), isFalse);
    expect(path.contains(const Offset(15, 0.5)), isTrue);
    expect(path.getBounds(), const Rect.fromLTWH(0, 0, 30, 30));
  });

  test('traces again only when something changed', () {
    final shape = CellShape(2, 1);
    _shape(['#.'], shape);
    _shape(['#.'], shape);
    expect(shape.traces, 1);
    _shape(['##'], shape);
    expect(shape.traces, 2);
  });
}
