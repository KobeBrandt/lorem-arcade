part of 'color_flow_game.dart';

/// Per-frame movement, rush spawns, limits and tube completion.
extension _ColorFlowUpdate on ColorFlowGame {
  /// Frame step after the pause check: moves blocks and applies the rules.
  void _step(double dt) {
    if (!_layoutReady || status == GameStatus.loading) return;
    final realDt = dt;
    dt = min(dt, 1 / 20);
    _time += dt;
    _slideTime += dt;
    final queued = _queuedTap;
    if (queued != null && !isSliding) {
      _queuedTap = null;
      tapTube(queued);
    }
    if (status == GameStatus.playing) _playTime += realDt;
    if (_comboLabelTime > 0) _comboLabelTime = max(0, _comboLabelTime - dt);

    for (var i = 0; i < _shake.length; i++) {
      if (_shake[i] > 0) _shake[i] = max(0, _shake[i] - dt);
      if (_pulse[i] > 0) _pulse[i] = max(0, _pulse[i] - dt);
    }
    _updateSparkles(dt);
    if (mode == GameMode.rush && status == GameStatus.playing) {
      _updateRush(dt);
    }

    final landed = <_FlyingBlock>[];
    for (final b in _flying) {
      b.phaseTime += dt;
      switch (b.phase) {
        case _Phase.rising:
          if (b.phaseTime >= b.phaseDelay + _riseDuration + 0.12) {
            b.phase = _Phase.looping;
            b.phaseTime = 0;
            b.lapMark = b.checkpoint;
            if (b.whooshOnLoop) sounds.whoosh();
          }
        case _Phase.looping:
          final before = b.checkpoint;
          b.distance += config.loopSpeed * dt;
          _checkDrops(b, before, b.checkpoint);
        case _Phase.falling:
          if (b.phaseTime >= _fallDuration + 0.12) landed.add(b);
      }
    }

    if (landed.isNotEmpty) {
      for (final b in landed) {
        final before = board.completeFlags();
        if (mode == GameMode.rush) {
          reservations.landBlock(board, b.target, b.color, locked: b.locked);
        } else {
          reservations.land(board, b.target);
        }
        _fallingInto[b.target]--;
        _flying.remove(b);
        // A completion opens a locked block, which can complete another.
        final completed = board.settleCompletions(
          before,
          repeats: mode == GameMode.rush,
        );
        for (final done in completed) {
          _onTubeComplete(done.tube, scores: done.first);
        }
      }
      _markProgress();
      _publishHud();
      _bumpVersion();
      if (_flying.isEmpty && !_loopPending) {
        _settled = _Snapshot(
          board: board.copy(),
          loop: const [],
          taps: _taps,
          movesLeft: _movesLeft,
        );
      }
    }

    if (mode != GameMode.rush &&
        status == GameStatus.playing &&
        _flying.isEmpty &&
        board.isWon) {
      status = GameStatus.won;
      _haptic(HapticFeedback.heavyImpact);
      sounds.win();
      onWon?.call(
        LevelResult(
          taps: _taps,
          solutionLength: _puzzle!.solutionLength,
          seconds: _playTime,
        ),
      );
      overlays.add('won');
      _publishHud();
    }

    _updateLimits(realDt);
    if (mode == GameMode.rush) {
      _checkOverflow();
    } else {
      _checkStuck();
    }
  }

  // ------------------------------------------------------------------ rush

  /// Rush: empties burst tubes and spawns new blocks.
  void _updateRush(double dt) {
    for (var i = 0; i < _clearTimers.length; i++) {
      if (_clearTimers[i] <= 0) continue;
      _clearTimers[i] = max(0, _clearTimers[i] - dt);
      if (_clearTimers[i] == 0) _clearTube(i);
    }

    if (!autoSpawn) return;
    _spawnTimer += dt;
    if (_spawnTimer < spawnInterval) return;
    // The group is picked once and held back until the loop has room
    // for all of it. When nothing moves any more, the part that fits
    // goes first: waiting for more room could take forever.
    final group = _nextSpawn ??= rollRushSpawn(
      _clears,
      config.colorCount,
      _random,
    );
    final room = config.loopCapacity - _loopCount;
    if (group.length > room && (room <= 0 || !_isIdle())) return;
    _spawnTimer = 0;
    _nextSpawn = group.length > room ? group.sublist(room) : null;
    spawnGroup(group.take(room).toList());
  }

  /// Rush: the blocks of a burst tube vanish. The board may grow, and
  /// waiting blocks may now land in the empty tube.
  void _clearTube(int tube) {
    board.tubes[tube].clear();
    board.hidden[tube].clear();
    board.locked[tube].clear();
    final next = LevelConfig.rush(_clears);
    if (next.tubeCount > board.tubeCount) {
      config = next;
      while (board.tubeCount < next.tubeCount) {
        board.addTube();
        reservations.addTube();
        _fallingInto = [..._fallingInto, 0];
        _shake = [..._shake, 0];
        _pulse = [..._pulse, 0];
        _pulseCombo = [..._pulseCombo, 1];
        _clearTimers = [..._clearTimers, 0];
      }
      _relayout();
    }
    _markProgress();
    _planFromPositions();
    _publishHud();
    _bumpVersion();
  }

  /// Rush game over: the loop is full, no tube is bursting, and every
  /// block went a full lap without landing. No tap fits a full loop.
  void _checkOverflow() {
    if (status != GameStatus.playing) return;
    if (_loopCount < config.loopCapacity) return;
    if (_clearTimers.any((t) => t > 0) || !_isIdle()) return;
    _fail('Belt overflow');
  }

  /// Move limit and timer checks.
  void _updateLimits(double dt) {
    if (status != GameStatus.playing) return;
    if (mode == GameMode.moves && _movesLeft == 0 && _isIdle()) {
      _fail('Out of moves');
    } else if (mode == GameMode.timed) {
      final shown = _timeLeft.ceil();
      _timeLeft = max(0, _timeLeft - dt);
      if (_timeLeft <= 0) {
        _fail('Time is up');
      } else if (_timeLeft.ceil() != shown) {
        _publishHud();
      }
    }
  }

  void _fail(String reason) {
    status = GameStatus.failed;
    failReason = reason;
    _haptic(HapticFeedback.heavyImpact);
    sounds.fail();
    overlays.remove('stuck');
    overlays.add('failed');
    _publishHud();
  }

  /// Nothing will change without a tap: no blocks move, or every block
  /// is on the loop and went a full lap since the last change.
  bool _isIdle() {
    final len = _metric.length;
    for (final b in _flying) {
      if (b.phase != _Phase.looping) return false;
      if (b.checkpoint - b.lapMark < len) return false;
    }
    return true;
  }

  void _checkDrops(_FlyingBlock b, double before, double after) {
    final tube = b.target;
    if (tube < 0) return;
    final len = _metric.length;
    final d = _dropDistance[tube];
    final at = d + ((after - d) / len).floorToDouble() * len;
    if (at <= before || at > after) return;

    final slot = board.tubes[tube].length + _fallingInto[tube];
    _fallingInto[tube]++;
    b.phase = _Phase.falling;
    b.phaseTime = 0;
    final slotRect = _slotRect(tube, slot);
    for (final p in b.particles) {
      p.from = _pointOnLoop(b.distance - p.along, p.lateral);
      p.to = Offset(
        slotRect.left + _random.nextDouble() * slotRect.width,
        slotRect.top + _random.nextDouble() * slotRect.height,
      );
    }
    _markProgress();
    _publishHud();
  }

  /// Something changed on the board: restart the stuck lap count.
  void _markProgress() {
    for (final b in _flying) {
      b.lapMark = b.checkpoint;
    }
    if (status == GameStatus.stuck) {
      status = GameStatus.playing;
      overlays.remove('stuck');
      _publishHud();
    }
  }

  /// Stuck: blocks are on the loop, each went a full lap without anything
  /// changing, and no tube can be tapped. Nothing can ever change again.
  void _checkStuck() {
    if (status != GameStatus.playing || _flying.isEmpty || !_isIdle()) return;
    final room = config.loopCapacity - _loopCount;
    for (var i = 0; i < board.tubeCount; i++) {
      final run = board.topRunLength(i);
      if (run > 0 && run <= room && !reservations.isBusy(i)) return;
    }
    status = GameStatus.stuck;
    overlays.add('stuck');
    _publishHud();
  }

  void _onTubeComplete(int tube, {required bool scores}) {
    _combo = _time - _lastCompleteTime <= _comboWindow ? _combo + 1 : 1;
    _lastCompleteTime = _time;
    if (_combo >= 2) _comboLabelTime = _comboLabelDuration;
    sounds.complete(_combo);

    _pulse[tube] = _pulseDuration;
    _pulseCombo[tube] = _combo;
    if (mode == GameMode.endless && scores) {
      _score++;
      onScore?.call(_score);
    } else if (mode == GameMode.rush) {
      // Each clear scores its combo level; growth counts clears.
      _clears++;
      _score += _combo;
      onScore?.call(_score);
    }
    if (mode == GameMode.rush) _clearTimers[tube] = _clearDelay;
    _haptic(switch (_combo) {
      1 => HapticFeedback.lightImpact,
      2 => HapticFeedback.mediumImpact,
      _ => HapticFeedback.heavyImpact,
    });
    final rect = _tubeRects[tube];
    final origin = Offset(rect.center.dx, rect.top + 8);
    final sparkles = 18 + 12 * (min(_combo, 4) - 1);
    for (var i = 0; i < sparkles; i++) {
      final angle = -pi / 2 + (_random.nextDouble() - 0.5) * pi * 0.9;
      final speed = 90 + _random.nextDouble() * 160;
      _sparkles.add(
        _Sparkle(
          origin,
          Offset(cos(angle), sin(angle)) * speed,
          i.isEven ? AppColors.accentMint : AppColors.accentLavender,
        ),
      );
    }
  }

  void _updateSparkles(double dt) {
    for (final s in _sparkles) {
      s.velocity += Offset(0, 260 * dt);
      s.position += s.velocity * dt;
      s.life -= dt / 0.9;
    }
    _sparkles.removeWhere((s) => s.life <= 0);
  }

  void _spawnGroup(List<RushSpawn> group) {
    final blocks = <_FlyingBlock>[];
    for (var i = 0; i < group.length; i++) {
      final spawn = group[i];
      final block = _FlyingBlock(
        color: spawn.color,
        source: -1,
        distance: _spawnDistance - i * (_blockLength + _blockGap),
        checkOffset: 0,
        particles: _makeParticles(spawn.color, locked: spawn.locked),
        phaseDelay: 0,
      );
      block
        ..phase = _Phase.looping
        ..spawned = true
        ..locked = spawn.locked
        ..lapMark = block.checkpoint;
      blocks.add(block);
    }
    _flying.addAll(blocks);
    _waiting.insertAll(0, blocks);
    _planFromPositions();
    _publishHud();
  }
}
