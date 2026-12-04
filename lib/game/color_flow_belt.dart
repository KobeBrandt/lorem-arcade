part of 'color_flow_game.dart';

/// Board start, belt blocks, target planning and the HUD.
extension _ColorFlowBelt on ColorFlowGame {
  void _removeResultOverlays() {
    overlays.remove('won');
    overlays.remove('stuck');
    overlays.remove('failed');
  }

  /// Starts the current puzzle, or continues from [from] (a restored game).
  void _begin({_Snapshot? from}) {
    overlays.remove('loading');
    final puzzle = _puzzle!;
    final newBoard = (from?.board ?? puzzle.board).copy();
    _board = newBoard;
    _queuedTap = null;
    _layoutReady = false;
    reservations = TubeReservations(newBoard.tubeCount);
    _flying.clear();
    _waiting.clear();
    _fallingInto = List.filled(newBoard.tubeCount, 0);
    _sparkles.clear();
    _shake = List.filled(newBoard.tubeCount, 0);
    _pulse = List.filled(newBoard.tubeCount, 0);
    _pulseCombo = List.filled(newBoard.tubeCount, 1);
    _taps = 0;
    _playTime = 0;
    _combo = 0;
    _lastCompleteTime = double.negativeInfinity;
    _comboLabelTime = 0;
    _slideTime = 0;
    _spawnTimer = 0;
    _clearTimers = List.filled(newBoard.tubeCount, 0);
    if (mode == GameMode.rush) {
      _score = 0;
      _clears = 0;
      _nextSpawn = null;
      config = LevelConfig.rush(0);
    }
    _movesLeft = moveLimitFor(puzzle.solutionLength);
    _timeLeft = secondsFor(config).toDouble();
    _pendingLoop = List<int>.of(from?.loop ?? puzzle.loop);
    if (from != null) {
      _taps = from.taps;
      _movesLeft = from.movesLeft;
    }
    _settled = _Snapshot(
      board: newBoard.copy(),
      loop: _pendingLoop,
      taps: _taps,
      movesLeft: _movesLeft,
    );
    _hintVisible = mode == GameMode.levels && level == 1 && _taps == 0;
    if (_hintVisible) {
      final path = Solver(config.loopCapacity, 60000).solve(newBoard);
      _hintTube = (path == null || path.isEmpty) ? 0 : path.first;
    }
    _removeResultOverlays();
    status = GameStatus.playing;
    _loopPending = _pendingLoop.isNotEmpty;
    _relayout();
    _publishHud();
  }

  /// Belt-full start: the loop blocks are spread evenly around the loop.
  void _spawnLoop() {
    _loopPending = false;
    final loop = _pendingLoop;
    final len = _metric.length;
    for (var i = 0; i < loop.length; i++) {
      final block = _FlyingBlock(
        color: loop[i],
        source: -1,
        distance: len * i / loop.length,
        checkOffset: 0,
        particles: _makeParticles(loop[i]),
        phaseDelay: 0,
      )..phase = _Phase.looping;
      block.lapMark = block.checkpoint;
      _flying.add(block);
      _waiting.add(block);
    }
    _planTargets([for (var i = 0; i < board.tubeCount; i++) i]);
    _publishHud();
  }

  /// Gives waiting blocks a target tube, exactly like [settleLoop] in the
  /// solver: the waiting block with the best score takes its best tube
  /// (ties: the first waiting block), then the search starts again, until
  /// no waiting block fits. Rush spawns score 0, so they go last. A block
  /// only drops at its target, so the game always matches the solver.
  /// [order] gives the tubes in the order a block passes them; by default
  /// every block uses [order]. Rush passes [orderFor] instead, so each
  /// block counts from where it is on the loop. Rush spawns do not look
  /// for the best tube: see [_messyTarget].
  void _planTargets(
    List<int> order, {
    List<int> Function(_FlyingBlock b)? orderFor,
  }) {
    while (true) {
      _FlyingBlock? best;
      var bestTube = -1;
      var bestScore = -1;
      for (final b in _waiting) {
        final tubes = orderFor?.call(b) ?? order;
        final target = b.spawned
            ? _messyTarget(b, tubes)
            : reservations.chooseTube(board, tubes, b.color);
        if (target == null) continue;
        final s = b.spawned ? 0 : reservations.score(board, target, b.color)!;
        if (s > bestScore) {
          best = b;
          bestTube = target;
          bestScore = s;
        }
      }
      if (best == null) break;
      reservations.reserve(bestTube, best.color, locked: best.locked);
      best.target = bestTube;
      _waiting.remove(best);
    }
  }

  /// Takes the target away from every block still on the loop that was
  /// heading for [tube] and puts it back with the waiting blocks.
  void _releaseTargets(int tube) {
    reservations.release(tube);
    for (final b in _flying) {
      if (b.target != tube || b.phase == _Phase.falling) continue;
      b.target = -1;
      _waiting.add(b);
    }
  }

  /// Rush spawn: the first tube in [order] with room, whatever its top
  /// color. A bursting tube and a locked top take nothing. A locked block
  /// also skips tubes with blocks still falling in, so nothing can land
  /// on top of it.
  int? _messyTarget(_FlyingBlock b, List<int> order) {
    for (final tube in order) {
      if (_clearTimers[tube] > 0) continue;
      if (b.locked && reservations.isBusy(tube)) continue;
      if (reservations.hasRoom(board, tube)) return tube;
    }
    return null;
  }

  /// Tubes in the order [b] reaches their drop points from where it is now.
  List<int> _orderAhead(_FlyingBlock b) {
    // A tapped block that has not reached the loop yet sits at its source.
    if (b.phase == _Phase.rising) return board.passOrder(b.source);
    final len = _metric.length;
    double ahead(int tube) {
      final a = (_dropDistance[tube] - b.checkpoint) % len;
      // A drop point right under the block is only reached after a lap.
      return a <= 0 ? len : a;
    }

    return [for (var i = 0; i < board.tubeCount; i++) i]
      ..sort((x, y) => ahead(x).compareTo(ahead(y)));
  }

  /// Plans every waiting block from its own place on the loop (rush).
  void _planFromPositions() => _planTargets(const [], orderFor: _orderAhead);

  int get _loopCount => _flying.where((b) => b.phase != _Phase.falling).length;

  void _publishHud() => _publishHudFor(level);

  void _publishHudFor(int shownLevel) {
    if (_resourcesDisposed) return;
    final value = HudState(
      level: shownLevel,
      loopCount: _board == null ? 0 : _loopCount,
      loopCapacity: mode.configFor(shownLevel).loopCapacity,
      status: status,
      blockedTaps: _blockedTaps,
      movesLeft: mode == GameMode.moves && _board != null ? _movesLeft : null,
      secondsLeft: mode == GameMode.timed && _board != null
          ? _timeLeft.ceil()
          : null,
      score: mode == GameMode.endless || mode == GameMode.rush ? _score : null,
    );
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (!_resourcesDisposed) hud.value = value;
      });
    } else {
      hud.value = value;
    }
  }

  void _haptic(Future<void> Function() feedback) {
    if (haptics) feedback();
  }

  void _bumpVersion() {
    if (_resourcesDisposed) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_versionBumpScheduled) return;
      _versionBumpScheduled = true;
      binding.addPostFrameCallback((_) {
        _versionBumpScheduled = false;
        if (!_resourcesDisposed) layoutVersion.value++;
      });
    } else {
      layoutVersion.value++;
    }
  }
}
