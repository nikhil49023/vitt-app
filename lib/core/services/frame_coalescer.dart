import 'package:flutter/scheduler.dart';

/// Deliver only the newest pending update on each Flutter frame.
class FrameCoalescer<T> {
  final void Function(T value) _deliver;
  T? _pending;
  bool _hasPending = false;
  int? _callback;
  bool _disposed = false;
  FrameCoalescer(this._deliver);

  void add(T value) {
    if (_disposed) return;
    _pending = value;
    _hasPending = true;
    _callback ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _callback = null;
      flush();
    });
  }

  void flush() {
    if (_disposed) return;
    if (_callback != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(_callback!);
    }
    _callback = null;
    if (_hasPending) {
      final value = _pending as T;
      _pending = null;
      _hasPending = false;
      _deliver(value);
    }
  }

  void dispose() {
    if (_callback != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(_callback!);
    }
    _callback = null;
    _hasPending = false;
    _pending = null;
    _disposed = true;
  }
}
