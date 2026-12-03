import 'package:flutter/scheduler.dart';

/// How much of the glass Flutter draws on this phone.
enum GlassTier {
  /// All of it: the blur, the tint and the lens at the rim.
  full,

  /// No lens, and a lighter blur.
  light,

  /// Solid colour, which reads nothing of the page.
  veil;

  /// The tier below this one; the last stays.
  GlassTier get lower => this == full ? light : veil;
}

/// Tells from how long frames took to draw whether the glass is too much
/// for the phone: when [windowsInARow] windows of [window] frames in a row
/// each had at least [lateShare] of their frames late.
class GlassQualityJudge {
  GlassQualityJudge({
    this.window = 120,
    this.lateShare = 0.3,
    this.windowsInARow = 2,
  });

  final int window;
  final double lateShare;
  final int windowsInARow;

  int _frames = 0;
  int _late = 0;
  int _struggling = 0;

  /// Takes how long more frames took to draw, each against [budget]. True
  /// once the phone keeps falling behind; the count then starts afresh.
  bool add(Iterable<Duration> drawn, Duration budget) {
    var behind = false;
    for (final time in drawn) {
      _frames++;
      if (time > budget) _late++;
      if (_frames < window) continue;
      _struggling = _late >= window * lateShare ? _struggling + 1 : 0;
      _frames = 0;
      _late = 0;
      if (_struggling >= windowsInARow) {
        _struggling = 0;
        behind = true;
      }
    }
    return behind;
  }

  /// Forgets the frames so far.
  void reset() {
    _frames = 0;
    _late = 0;
    _struggling = 0;
  }
}

/// Watches how long the frames take to draw while the glass is drawn, and
/// takes the glass a tier down when the phone keeps falling behind.
///
/// It waits [warmUp] after it starts, as the first seconds of an app are
/// slow anyway. A frame counts as late when the raster thread takes longer
/// than a 60 Hz screen allows: on a faster screen a frame over its own
/// budget is still drawn in time for 60 Hz, which is no reason to take the
/// glass away. In the glass design the tab bar is always on the screen, so
/// whenever [drawn] says the glass is drawn, there is glass to measure.
class GlassQualityMonitor {
  GlassQualityMonitor({
    required this.tier,
    required this.drawn,
    required this.onLower,
    this.warmUp = const Duration(seconds: 5),
    GlassQualityJudge? judge,
  }) : _judge = judge ?? GlassQualityJudge();

  /// The tier now.
  final GlassTier Function() tier;

  /// Whether Flutter draws the glass now.
  final bool Function() drawn;

  /// Called with the tier the glass goes down to.
  final void Function(GlassTier tier) onLower;

  final Duration warmUp;
  final GlassQualityJudge _judge;
  final _clock = Stopwatch();
  bool _started = false;

  static const _budget = Duration(microseconds: 16667);

  void start() {
    if (_started) return;
    _started = true;
    _clock.start();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _clock.stop();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) {
    final now = tier();
    if (now == GlassTier.veil || !drawn() || _clock.elapsed < warmUp) {
      _judge.reset();
      return;
    }
    if (_judge.add([
      for (final frame in timings) frame.rasterDuration,
    ], _budget)) {
      onLower(now.lower);
    }
  }
}
