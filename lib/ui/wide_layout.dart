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

/// Largest zoom of a board, so a small puzzle does not become huge.
const double maxBoardScale = 2;

/// How many times larger a board of [fullSize] can be drawn in [area]:
/// 1 when it only just fits or is too big.
double boardScale(Size area, Size fullSize) => min(
  area.width / fullSize.width,
  area.height / fullSize.height,
).clamp(1, maxBoardScale);
