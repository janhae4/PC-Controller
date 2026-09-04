import 'dart:async';
import 'package:flutter/foundation.dart';

/// Debouncer to prevent flooding WebSocket with rapid consecutive events (e.g. Volume Slider).
class Debouncer {
  final Duration duration;
  Timer? _timer;

  Debouncer({this.duration = const Duration(milliseconds: 50)});

  /// Runs the provided [action] after [duration] of inactivity.
  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(duration, action);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    cancel();
  }
}

/// Throttler ensuring an action runs at most once per duration interval.
class Throttler {
  final Duration duration;
  int _lastRun = 0;

  Throttler({this.duration = const Duration(milliseconds: 50)});

  void run(VoidCallback action) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastRun >= duration.inMilliseconds) {
      _lastRun = now;
      action();
    }
  }
}
