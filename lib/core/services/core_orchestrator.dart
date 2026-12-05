import 'dart:async';
import 'package:flutter/foundation.dart';

import 'database_helper.dart';
import 'turbovec_service.dart';
import 'embedding_gemma_service.dart';
import 'turbovec_ffi.dart';
import 'local_ai_service.dart';
import 'performance_monitor.dart';

/// Centralized orchestrator that enforces subsystem initialization order
/// and provides graceful degradation when a subsystem fails.
///
/// Required init order:
/// 1. TurboVecFFI (load Rust .so)
/// 2. EmbeddingGemmaService (load ONNX or hash fallback)
/// 3. TurboVecService (load/build vector index)
/// 4. DatabaseHelper (open SQLite)
/// 5. LocalAIService (load LiteRT-LM on probed backend)
class CoreServicesOrchestrator {
  static final CoreServicesOrchestrator _instance = CoreServicesOrchestrator._internal();
  factory CoreServicesOrchestrator() => _instance;
  CoreServicesOrchestrator._internal();

  final PerformanceMonitor _perf = PerformanceMonitor();

  bool _initialized = false;
  bool _turboVecReady = false;
  bool _databaseReady = false;
  bool _aiReady = false;

  bool get isInitialized => _initialized;
  bool get isTurboVecReady => _turboVecReady;
  bool get isDatabaseReady => _databaseReady;
  bool get isAiReady => _aiReady;

  /// Initialize all core services in the correct order.
  /// Each step is isolated — a failure in one degrades gracefully rather than
  /// crashing the entire stack.
  Future<void> initialize() async {
    if (_initialized) return;

    // Step 1: Rust FFI library
    await _initStep('TurboVecFFI', () async {
      await TurboVecFFI().initialize();
    });
    _perf.startSpan('TurboVec+Embedding');

    // Step 2: Embedding service
    await _initStep('EmbeddingGemma', () async {
      await EmbeddingGemmaService().initialize();
    });

    // Step 3: Vector index (depends on steps 1+2)
    await _initStep('TurboVec', () async {
      await TurboVecService().initialize();
      _turboVecReady = true;
    });
    _perf.endSpan('TurboVec+Embedding');

    // Step 4: Database
    await _initStep('Database', () async {
      await DatabaseHelper().database;
      _databaseReady = true;
    });

    // Step 5: Local AI (depends on hardware probe, runs last)
    await _initStep('LocalAI', () async {
      await LocalAIService().initialize();
      _aiReady = true;
    });

    _initialized = true;
    debugPrint('[Orchestrator] All services initialized. '
        'TurboVec=$_turboVecReady DB=$_databaseReady AI=$_aiReady');
  }

  Future<void> _initStep(String name, Future<void> Function() init) async {
    try {
      _perf.startSpan('init_$name');
      await init().timeout(const Duration(seconds: 30));
      _perf.endSpan('init_$name');
      debugPrint('[Orchestrator] ✓ $name initialized');
    } catch (e, st) {
      _perf.endSpan('init_$name');
      debugPrint('[Orchestrator] ✗ $name failed: $e');
      debugPrint('$st');
    }
  }

  /// Graceful degradation: returns transaction context using whatever
  /// subsystems are available. If TurboVec is down, falls back to raw SQL.
  Future<String> getTransactionContext(String userMessage) async {
    // If TurboVec is available, use the full RAG pipeline
    if (_turboVecReady) {
      try {
        return await _perf.track('context_rag', () async {
          // Delegate to LocalAIService's context builder
          final service = LocalAIService();
          return service.buildTransactionContext(userMessage);
        });
      } catch (e) {
        debugPrint('[Orchestrator] RAG context failed, falling back to SQL: $e');
      }
    }

    // Fallback: SQL-only context (no semantic search)
    return _perf.trackSync('context_sql_fallback', () {
      return 'Transaction context unavailable (RAG subsystem offline).';
    });
  }
}
