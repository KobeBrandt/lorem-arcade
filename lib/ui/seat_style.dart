import 'dart:ui';

import '../arcade/pass_and_play.dart';
import 'app_theme.dart';

/// The color of [seat] in two-player games: mint for Player 1, lavender
/// for Player 2, so a glance tells whose turn it is.
Color seatColor(Seat seat) =>
    seat == Seat.one ? AppColors.accentMint : AppColors.accentLavender;
