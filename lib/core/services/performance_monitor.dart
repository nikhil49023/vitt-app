import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';

/// Lightweight telemetry spans for measuring subsystem latency.
/// Each span tracks start/end time and reports via debugPrint.
class PerformanceMonitor {
  static final PerformanceMonitor _instance = PerformanceMonitor._internal();
  factory PerformanceMonitor() => _instance;
  PerformanceMonitor._internal();

  @visibleForTesting
  PerformanceMonitor.forTesting() : enabled = true;

  bool enabled = const bool.fromEnvironment('VITT_BENCHMARK');
  static const capacity = 512;
  final Queue<Map<String, Object?>> _samples = Queue();
  int _sequence = 0;
  String newRequestId() => 'perf-${++_sequence}';

  /// Only fixed metric names and numeric values; never accepts prompt metadata.
  void record(
    String metric,
    double value, {
    required String requestId,
    bool success = true,
  }) {
    if (!enabled ||
        !value.isFinite ||
        value < 0 ||
        !RegExp(r'^[a-z_]{1,64}$').hasMatch(metric) ||
        !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(requestId)) {
      return;
    }
    if (_samples.length == capacity) _samples.removeFirst();
    _samples.add({
      'metric': metric,
      'value': value,
      'request_id': requestId,
      'success': success,
    });
  }

  List<Map<String, Object?>> snapshot() => _samples
      .map((s) => Map<String, Object?>.unmodifiable(s))
      .toList(growable: false);
  void clear() => _samples.clear();

  Future<T> measure<T>(
    String metric,
    String requestId,
    Future<T> Function() block,
  ) async {
    final watch = Stopwatch()..start();
    var success = false;
    try {
      final value = await block();
      success = true;
      return value;
    } finally {
      record(
        metric,
        watch.elapsedMicroseconds / 1000,
        requestId: requestId,
        success: success,
      );
    }
  }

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
  double get elapsedMs => _sw.elapsedMicroseconds / 1000;
}
