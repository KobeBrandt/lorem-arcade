import 'dart:math';

import 'package:flutter/widgets.dart';

/// Smallest window that gets the wide layout: a PC window or a tablet in
/// landscape. A phone on its side is too low for it.
const double wideMinWidth = 840;
const double wideMinHeight = 480;

/// Width of the panel beside the board, with its margin.
const double sidePanelWidth = 344;

/// Whether a window of [size] shows the board beside a panel.
bool isWideWindow(Size size) =>
    size.width >= wideMinWidth &&
    size.height >= wideMinHeight &&
    size.width > size.height;

/// Smallest window whose board has room for a panel beside it.
const double _sideMinWidth = 560;

/// Largest share of the window the panel takes.
const double _maxPanelShare = 0.4;

/// Whether a game puts its buttons beside the board: in every window that
/// is wider than high, unless it is tiny.
bool hasSidePanel(Size size) =>
    size.width >= _sideMinWidth && size.width > size.height;

/// Width of the panel beside the board in a window of [size].
double sidePanelWidthIn(Size size) =>
    min(sidePanelWidth, size.width * _maxPanelShare);

/// How the bar with the title and the main buttons is laid out.
enum HeaderShape {
  /// The title over the level, between the buttons.
  normal,

  /// The buttons in a row and the title under them, in a narrow panel.
  stacked,

  /// One row without the title, in a low window.
  low;

  /// Height under which the header gives its room to the board.
  static const double _lowHeight = 480;

  static HeaderShape of(Size window) {
    if (isWideWindow(window)) return normal;
    if (hasSidePanel(window)) return stacked;
    return window.height < _lowHeight ? low : normal;
  }
}

/// Largest zoom of a board, so a small puzzle does not become huge.
const double maxBoardScale = 2;

/// How many times larger a board of [fullSize] can be drawn in [area]:
/// 1 when it only just fits or is too big.
double boardScale(Size area, Size fullSize) => min(
  area.width / fullSize.width,
  area.height / fullSize.height,
).clamp(1, maxBoardScale);
