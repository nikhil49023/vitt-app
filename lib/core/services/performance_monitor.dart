import 'dart:async';
import 'package:flutter/foundation.dart';

/// Lightweight telemetry spans for measuring subsystem latency.
/// Each span tracks start/end time and reports via debugPrint.
class PerformanceMonitor {
  static final PerformanceMonitor _instance = PerformanceMonitor._internal();
  factory PerformanceMonitor() => _instance;
  PerformanceMonitor._internal();

  final Map<String, _Span> _activeSpans = {};

  /// Start a named telemetry span.
  void startSpan(String name) {
    _activeSpans[name] = _Span()..start();
  }

  /// End a span and log its duration.
  double? endSpan(String name) {
    final span = _activeSpans.remove(name);
    if (span == null) return null;
    span.stop();
    debugPrint('[Perf] $name: ${span.elapsedMs.toStringAsFixed(1)}ms');
    return span.elapsedMs;
  }

  /// Get elapsed time for an active span without stopping it.
  double? elapsedMs(String name) => _activeSpans[name]?.elapsedMs;

  /// Run a block inside a named span, returning its result.
  Future<T> track<T>(String name, Future<T> Function() block) async {
    startSpan(name);
    try {
      return await block();
    } finally {
      endSpan(name);
    }
  }

  /// Run a synchronous block inside a named span.
  T trackSync<T>(String name, T Function() block) {
    startSpan(name);
    try {
      return block();
    } finally {
      endSpan(name);
    }
  }

  /// Report a summary of all active spans (for diagnostics).
  void reportActive() {
    if (_activeSpans.isEmpty) return;
    debugPrint('[Perf] Active spans: ${_activeSpans.keys.join(', ')}');
  }
}

class _Span {
  late Stopwatch _sw;
  void start() {
    _sw = Stopwatch()..start();
  }
  void stop() => _sw.stop();
  double get elapsedMs => _sw.elapsedMilliseconds.toDouble();
}
