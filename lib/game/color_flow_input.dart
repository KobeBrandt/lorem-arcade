part of 'color_flow_game.dart';

/// Taps on tubes and the blocks they send onto the loop.
extension _ColorFlowInput on ColorFlowGame {
  /// Tube whose tap area contains [p], or null.
  int? _tubeAt(Offset p) {
    for (var i = 0; i < _tapRects.length; i++) {
      if (_tapRects[i].contains(p)) return i;
    }
    return null;
  }

  void _tapTube(int tube) {
    if (_paused || status != GameStatus.playing) return;
    if (tube < 0 || tube >= board.tubeCount) return;
    if (isSliding) {
      _queuedTap = tube;
      return;
    }
    _hintVisible = false;
    if (board.tubes[tube].isEmpty) return;

    // Rush: a bursting tube cannot be tapped.
    if (_clearTimers[tube] > 0) {
      _reject(tube);
      return;
    }

    // Locked top: the tube cannot be tapped.
    final run = board.topRunLength(tube);
    if (run == 0) {
      _reject(tube);
      return;
    }

    // Move limit: no taps left. The last blocks may still land.
    if (mode == GameMode.moves && _movesLeft == 0) {
      _reject(tube);
      return;
    }

    // Blocks are still falling into this tube; wait until they land.
    if (_fallingInto[tube] > 0) {
      _reject(tube);
      return;
    }

    // Loop has no room for the whole run: nothing is added.
    if (_loopCount + run > config.loopCapacity) {
      _blockedTaps++;
      _reject(tube);
      _publishHud();
      return;
    }

    // Blocks on the loop that were heading here look for a tube again
    // once the run has left.
    if (reservations.isBusy(tube)) _releaseTargets(tube);

    _haptic(HapticFeedback.lightImpact);
    sounds.tap();
    _taps++;
    if (mode == GameMode.moves) _movesLeft--;
    final topSlot = board.tubes[tube].length - 1;
    final slotRects = [
      for (var j = 0; j < run; j++) _slotRect(tube, topSlot - j),
    ];
    final colors = board.takeRun(tube);
    final start = _dropDistance[tube];
    final released = <_FlyingBlock>[];
    for (var j = 0; j < run; j++) {
      final spacing = j * (_blockLength + _blockGap);
      final block = _FlyingBlock(
        color: colors[j],
        source: tube,
        distance: start - spacing,
        checkOffset: spacing,
        particles: _makeParticles(colors[j]),
        phaseDelay: j * 0.08,
      )..whooshOnLoop = j == 0;
      final slotRect = slotRects[j];
      for (final p in block.particles) {
        p.from = Offset(
          slotRect.left + _random.nextDouble() * slotRect.width,
          slotRect.top + _random.nextDouble() * slotRect.height,
        );
      }
      _flying.add(block);
      released.add(block);
    }
    _waiting.insertAll(0, released);
    if (mode == GameMode.rush) {
      // Waiting spawns are planned again from their own place.
      _planFromPositions();
    } else {
      _planTargets(board.passOrder(tube));
    }
    _markProgress();
    _publishHud();
    _bumpVersion();
  }

  /// A tap that does nothing: the tube shakes.
  void _reject(int tube) {
    _shake[tube] = _shakeDuration;
    _haptic(HapticFeedback.mediumImpact);
    sounds.blocked();
  }

  List<_Particle> _makeParticles(int colorId, {bool locked = false}) {
    final rainbow = colorId == Board.rainbow && !locked;
    final hsl = locked
        ? HSLColor.fromColor(_lockedColor)
        : rainbow
        ? const HSLColor.fromAHSL(1, 0, 0.8, 0.62)
        : HSLColor.fromColor(style.palette[colorId]);
    return List.generate(_particlesPerBlock, (_) {
      final shade = (rainbow ? hsl.withHue(_random.nextDouble() * 360) : hsl)
          .withLightness(
            (hsl.lightness + (_random.nextDouble() - 0.5) * 0.18).clamp(0, 1),
          )
          .toColor();
      return _Particle(
        along: _random.nextDouble() * _blockLength,
        lateral: (_random.nextDouble() - 0.5) * (_channelWidth - 10),
        delay: _random.nextDouble() * 0.12,
        rotation: _random.nextDouble() * pi,
        color: shade.toARGB32(),
      );
    });
  }
}
