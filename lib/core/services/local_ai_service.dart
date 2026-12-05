import 'agent_tool_contract.dart';
import 'performance_monitor.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'financial_action_validator.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_agent_service.dart';
import 'data_service.dart';
import 'database_helper.dart';
import 'turbovec_service.dart';
import 'local_tools_service.dart';
import 'transaction_categorizer.dart';

/// Configuration for a local AI model.
class LocalModel {
  final String id;
  final String name;
  final String filename;
  final String url;
  final int sizeBytes;
  final String description;
  final String sha256;
  final int minRamMb;
  final int minStorageMb;

  const LocalModel({
    required this.id,
    required this.name,
    required this.filename,
    required this.url,
    required this.sizeBytes,
    required this.description,
    required this.sha256,
    this.minRamMb = 5500,
    this.minStorageMb = 4000,
  });
}

/// Performance metrics for inference monitoring
class PerformanceMetrics {
  final Stopwatch _prefillStopwatch = Stopwatch();
  final Stopwatch _decodeStopwatch = Stopwatch();

  int promptTokens = 0;
  int outputTokens = 0;
  double? tps;
  String? backend;
  String? modelId;

  void startPrefill() {
    _prefillStopwatch.reset();
    _prefillStopwatch.start();
  }

  void endPrefill() {
    _prefillStopwatch.stop();
  }

  void startDecode() {
    _decodeStopwatch.reset();
    _decodeStopwatch.start();
  }

  void endDecode() {
    _decodeStopwatch.stop();
    if (outputTokens > 0 && _decodeStopwatch.elapsedMilliseconds > 0) {
      tps = (outputTokens * 1000.0) / _decodeStopwatch.elapsedMilliseconds;
    }
  }

  double get prefillTimeMs => _prefillStopwatch.elapsedMilliseconds.toDouble();
  double get decodeTimeMs => _decodeStopwatch.elapsedMilliseconds.toDouble();
  double get totalTimeMs => prefillTimeMs + decodeTimeMs;

  void log() {
    debugPrint('[Performance] Model: $modelId | Backend: $backend');
    debugPrint(
      '[Performance] Prefill: ${prefillTimeMs.toStringAsFixed(0)}ms | Decode: ${decodeTimeMs.toStringAsFixed(0)}ms | Total: ${totalTimeMs.toStringAsFixed(0)}ms',
    );
    debugPrint('[Performance] TPS: ${tps?.toStringAsFixed(1) ?? "N/A"}');
  }

  Map<String, dynamic> toJson() => {
    'promptTokens': promptTokens,
    'outputTokens': outputTokens,
    'prefillTimeMs': prefillTimeMs,
    'decodeTimeMs': decodeTimeMs,
    'totalTimeMs': totalTimeMs,
    'tps': tps,
    'backend': backend,
    'modelId': modelId,
  };
}

/// Prompt cache for system prompt and database context
class _PromptCache {
  String? _systemPrompt;
  String? _databaseContext;
  String? _financialProfile;
  DateTime? _lastSystemPromptTime;
  DateTime? _lastDatabaseContextTime;

  // Cache durations
  static const Duration _systemPromptCacheDuration = Duration(minutes: 5);
  static const Duration _databaseContextCacheDuration = Duration(minutes: 2);

  String? getSystemPrompt(
    String financialProfile, {
    bool isDetailRequest = false,
  }) {
    if (_systemPrompt == null ||
        _lastSystemPromptTime == null ||
        DateTime.now().difference(_lastSystemPromptTime!) >
            _systemPromptCacheDuration ||
        _financialProfile != financialProfile) {
      return null; // Cache miss
    }
    return _systemPrompt;
  }

  void cacheSystemPrompt(String prompt, String financialProfile) {
    _systemPrompt = prompt;
    _financialProfile = financialProfile;
    _lastSystemPromptTime = DateTime.now();
  }

  String? getDatabaseContext() {
    if (_databaseContext == null ||
        _lastDatabaseContextTime == null ||
        DateTime.now().difference(_lastDatabaseContextTime!) >
            _databaseContextCacheDuration) {
      return null; // Cache miss
    }
    return _databaseContext;
  }

  void cacheDatabaseContext(String context) {
    _databaseContext = context;
    _lastDatabaseContextTime = DateTime.now();
  }

  void invalidate() {
    _systemPrompt = null;
    _databaseContext = null;
    _financialProfile = null;
    _lastSystemPromptTime = null;
    _lastDatabaseContextTime = null;
  }
}

/// Helper structure for managing prompt formatting tags dynamically across models
class ModelTags {
  final String startUser;
  final String endUser;
  final String startModel;
  final String endModel;
  final String startSystem;
  final String endSystem;

  const ModelTags({
    required this.startUser,
    required this.endUser,
    required this.startModel,
    required this.endModel,
    required this.startSystem,
    required this.endSystem,
  });
}

/// Local AI Service running 100% on-device local inference with ReAct loop.
/// Integrates with the "com.vitt/aicore" MethodChannel in MainActivity.kt
/// and local tools in LocalToolsService.
class LocalAIService {
  LocalAIService._internal() : supportedModels = _modelCatalog;
  @visibleForTesting
  LocalAIService.forTesting(this.supportedModels);
  static final LocalAIService _instance = LocalAIService._internal();
  factory LocalAIService() => _instance;

  static const _channel = MethodChannel('com.vitt/aicore');
  static const _streamChannel = EventChannel('com.vitt/aicore_stream');
  static const _downloadChannel = MethodChannel('com.vitt/model_download');
  static const _downloadEventChannel = EventChannel(
    'com.vitt/download_progress',
  );
  final _downloadStates = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get downloadStates => _downloadStates.stream;
  StreamSubscription<dynamic>? _downloadSubscription;
  String downloadState = 'cancelled';
  String? _installingFilename;
  Completer<void>? _downloadCompletion;
  String? _downloadRequestId;
  Future<void>? _downloadTask;
  Future<void>? _settingsFuture;
  Future<void> _selectionTail = Future.value();
  int _selectionRevision = 0;
  String? _activeModelId;
  String? initializationError;
  bool setupFailed = false;

  static const _hardwareChannel = MethodChannel('com.vitt/hardware_profile');

  static const String _prefSelectedModel = 'selected_local_model_id';

  // Prompt cache for system prompt and database context
  final _PromptCache _promptCache = _PromptCache();

  final List<LocalModel> supportedModels;
  static const List<LocalModel> _modelCatalog = [
    LocalModel(
      id: 'smollm2_135m',
      name: 'Compact Assistant',
      filename: 'SmolLM2_135M_Instruct.litertlm',
      url:
          'https://huggingface.co/litert-community/SmolLM2-135M-Instruct/resolve/8111e0a65fda719f0a6855e8e1a8ec8c3f9ccb22/SmolLM2_135M_Instruct.litertlm',
      sha256:
          'ccdc5c85735743f081b7d44ca309cab569f76c0f2f0e8e163449a63721969c37',
      sizeBytes: 142819328,
      description:
          'Smallest model (143 MB). Setup verifies integrity and tests this device.',
      minRamMb: 2000,
      minStorageMb: 300,
    ),
    LocalModel(
      id: 'qwen3_0_6b',
      name: 'Smart Assistant',
      filename: 'qwen3_0.6b_nothink_q4_block32_ekv1280.litertlm',
      url:
          'https://huggingface.co/litert-community/Qwen3-0.6B-int4/resolve/6aa2daf8aba4aa456797fb8040b36a3948bcfda7/qwen3_0.6b_nothink_q4_block32_ekv1280.litertlm',
      sha256:
          '2df6821ec12702dafd33915e7a1a1adc7c4b053f3672fd9555dfaf3a114c4139',
      sizeBytes: 347251840,
      description:
          'Optional larger model (347 MB). Setup verifies integrity and tests this device.',
      minRamMb: 2500,
      minStorageMb: 1000,
    ),
    LocalModel(
      id: 'gemma_4_e2b',
      name: 'Advanced Assistant',
      filename: 'gemma-4-E2B-it.litertlm',
      url:
          'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/b3ca0d2f076785a8f4b2219ddbd2bdb99954eae1/gemma-4-E2B-it.litertlm',
      sha256:
          '181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c',
      sizeBytes: 2588147712,
      description:
          'Large download (2.59 GB). Select deliberately; needs 6 GB RAM and on-device validation.',
      minRamMb: 5500,
      minStorageMb: 4000,
    ),
  ];

  LocalModel get selectedModel {
    final id = _selectedModelId;
    return supportedModels.firstWhere(
      (m) => m.id == id,
      orElse: () => supportedModels.first,
    );
  }

  String? _selectedModelId;
  bool _initialized = false;
  bool _isModelLoaded = false;
  Future<bool>? _initFuture;

  bool get isModelLoaded => _isModelLoaded;
  bool get isReady => _isModelLoaded && _activeModelId == selectedModel.id;
  String? get activeModelId => isReady ? _activeModelId : null;
  String? get installingModelId => supportedModels
      .where((m) => m.filename == _installingFilename)
      .firstOrNull
      ?.id;

  Future<Map<String, dynamic>> getDeviceSupport() async =>
      await _channel.invokeMapMethod<String, dynamic>(
        'checkDeviceHardwareSupport',
      ) ??
      {};

  @visibleForTesting
  Future<void> disposeForTesting() async {
    await _downloadSubscription?.cancel();
    await _downloadStates.close();
  }

  /// Hardware profile from Android NNAPI/OpenGL probe. Cached on Kotlin side.
  Future<Map<String, dynamic>> getHardwareProfile() async {
    try {
      final result = await _hardwareChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getHardwareProfile',
      );
      return Map<String, dynamic>.from(result ?? {});
    } catch (e) {
      debugPrint('[LocalAIService] getHardwareProfile failed: $e');
      return {'optimalLlmBackend': 'CPU', 'hasNpu': false, 'hasGpu': false};
    }
  }

  /// Clears the cached hardware probe result (e.g. after an OS update).
  Future<void> clearHardwareProbeCache() async {
    try {
      await _hardwareChannel.invokeMethod<bool>('clearHardwareProbeCache');
    } catch (e) {
      debugPrint('[LocalAIService] clearHardwareProbeCache failed: $e');
    }
  }

  // Queue to serialize all local LLM generation requests to prevent parallel execution/overheating
  Future<void>? _activeGeneration;

  Future<T> _synchronized<T>(Future<T> Function() computation) async {
    final previous = _activeGeneration;
    final completer = Completer<void>();
    _activeGeneration = completer.future;
    try {
      if (previous != null) {
        await previous.catchError((_) {}); // ignore error to not block queue
      }
      return await computation();
    } finally {
      completer.complete();
    }
  }

  // Model download fields
  double downloadProgress = 0.0;
  bool isDownloading = false;
  String? downloadError;
  int downloadedBytes = 0;
  int totalDownloadBytes = 0;
  String downloadStageText = 'Choose an on-device model';

  // Token speed settings
  double? _evaluatedTps;
  double get evaluatedTps =>
      _evaluatedTps ?? 0.0; // Unknown until a diagnostic is run.
  String? _evaluatedSpeedText;
  String get evaluatedSpeedText => _evaluatedSpeedText ?? "Not evaluated yet";

  // Performance metrics for current inference
  final PerformanceMetrics metrics = PerformanceMetrics();

  // Dynamic parameters based on performance - optimized for speed
  int get dynamicMaxTokens {
    // Reduced from 768 to 512 for faster decode while still allowing thinking + answer.
    return isReasoningModel ? 512 : 256;
  }

  double get dynamicTemperature {
    return 0.6; // Slightly lower for faster, more deterministic decode
  }

  int get dynamicHistoryLimit {
    return 8; // Reduced history for faster prefill
  }

  int get dynamicRagLimit {
    return 6; // Reduced RAG context for faster prefill
  }

  // Token budget limits to prevent SIGSEGV crashes and optimize prefill (reduced for speed)
  // Structured budget: System(400) + SQL(150) + RAG(350) + History(300) + Query(100) = 1300
  static const int _maxTransactionTokens = 350; // RAG semantic results
  static const int _maxHistoryTokens = 300; // Sliding window history
  static const int maxSqlSummaryTokens = 150; // SQL aggregate context
  static const int maxSystemPromptTokens =
      400; // Detailed system prompt (increased for v2)

  // === Adaptive Model Switching: TPS hysteresis ===
  final List<double> _tpsHistory = [];
  static const int _tpsWindowSize = 3;
  static const double _tpsSwitchThreshold = 6.0;
  bool _modelSwitchSuggested = false;

  void recordTps(double currentTps) {
    _tpsHistory.add(currentTps);
    if (_tpsHistory.length > _tpsWindowSize) _tpsHistory.removeAt(0);
  }

  double get rollingAverageTps => _tpsHistory.isEmpty
      ? 0.0
      : _tpsHistory.reduce((a, b) => a + b) / _tpsHistory.length;

  /// Check if model switch should be suggested based on rolling TPS
  bool get shouldSuggestModelSwitch =>
      !_modelSwitchSuggested &&
      _tpsHistory.isNotEmpty &&
      rollingAverageTps < _tpsSwitchThreshold;

  void markSwitchSuggested() => _modelSwitchSuggested = true;
  void resetSwitchSuggestion() => _modelSwitchSuggested = false;

  // Internal stream for aggregating responses
  Stream<Map<dynamic, dynamic>> get _responseStream =>
      _streamChannel.receiveBroadcastStream().cast<Map<dynamic, dynamic>>();

  /// Load persisted model selection
  Future<void> loadPersistedSettings() => _settingsFuture ??= _loadSettings();

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _selectedModelId = prefs.getString(_prefSelectedModel);
    _selectedModelId =
        {
          'smollm_135m': 'smollm2_135m',
          'qwen2_5_0_5b': 'qwen3_0_6b',
        }[_selectedModelId] ??
        _selectedModelId;
    if (!supportedModels.any((m) => m.id == _selectedModelId)) {
      _selectedModelId = supportedModels.first.id;
    }
    await prefs.setString(_prefSelectedModel, _selectedModelId!);
    _installingFilename = selectedModel.filename;
  }

  /// Change the selected model and persist it
  Future<void> selectModel(String modelId) {
    final operation = _selectionTail.then((_) => _selectModel(modelId));
    _selectionTail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _selectModel(String modelId) async {
    await loadPersistedSettings();
    if (!supportedModels.any((m) => m.id == modelId)) {
      throw ArgumentError.value(modelId, 'modelId', 'Unknown model');
    }
    if (_selectedModelId == modelId) return;
    if (isDownloading || _downloadTask != null) {
      throw StateError('Pause or finish setup before choosing another model.');
    }
    if (_initFuture != null) await _initFuture;
    if (_isModelLoaded) await unload();
    _selectedModelId = modelId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSelectedModel, modelId);
    _selectionRevision++;
    _installingFilename = selectedModel.filename;
    _downloadRequestId = null;
    downloadProgress = 0;
    downloadedBytes = 0;
    totalDownloadBytes = selectedModel.sizeBytes;
    initializationError = null;
    setupFailed = false;
    _evaluatedTps = null;
    _evaluatedSpeedText = null;
    _setDownloadState('idle');
    _isModelLoaded = false; // Need to re-init
    _initFuture =
        null; // Clear pending init future so initialize() actually runs
    resetSwitchSuggestion(); // Reset hysteresis on manual switch
  }

  /// Seed the native LiteRT conversation with historical messages for KV cache reuse
  int _conversationRevision = 0;
  int get conversationRevision => _conversationRevision;
  Future<bool> resetNativeConversation(
    List<Map<String, String>> messages,
  ) async {
    _conversationRevision++;
    try {
      final result = await _channel.invokeMethod<bool>('resetConversation', {
        'messages': messages,
      });
      debugPrint(
        '[LocalAIService] resetNativeConversation: seeded ${messages.length} messages',
      );
      return result ?? false;
    } catch (e) {
      debugPrint('[LocalAIService] resetNativeConversation failed: $e');
      return false;
    }
  }

  /// Check if a model file exists locally (in the filesDir/llm/ or filesDir/ folder)
  Future<bool> isModelFilePresent({String? modelId}) async {
    try {
      if (_selectedModelId == null) {
        await loadPersistedSettings();
      }
      final targetModel = modelId != null
          ? supportedModels.firstWhere((m) => m.id == modelId)
          : selectedModel;

      final supportDir = await getApplicationSupportDirectory();
      final modelFile = File('${supportDir.path}/llm/${targetModel.filename}');
      if (await modelFile.exists() &&
          await modelFile.length() == targetModel.sizeBytes) {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[LocalAI] Error checking model status: $e');
      return false;
    }
  }

  /// Download the specified model, or the currently selected model if none specified
  Stream<double> downloadModel({String? modelId}) {
    final controller = StreamController<double>();
    if (_downloadTask != null || isDownloading) {
      controller.addError(StateError('Model setup is already in progress.'));
      unawaited(controller.close());
    } else {
      _downloadTask = _runNativeDownload(controller, modelId: modelId);
      unawaited(_downloadTask!.whenComplete(() => _downloadTask = null));
    }
    return controller.stream;
  }

  Future<void> observeDownloadState() async {
    _downloadSubscription ??= _downloadEventChannel
        .receiveBroadcastStream()
        .listen(
          (event) => unawaited(
            _acceptDownloadState(Map<String, dynamic>.from(event as Map)),
          ),
          onError: (Object error) =>
              _setDownloadState('failed', error: error.toString()),
        );
    final saved = await _downloadChannel.invokeMapMethod<String, dynamic>(
      'getState',
    );
    if (saved != null) await _acceptDownloadState(saved);
  }

  void _setDownloadState(String state, {String? error}) {
    downloadState = state;
    downloadError = error;
    isDownloading = {
      'checking',
      'downloading',
      'verifying',
      'installed',
      'initializing',
    }.contains(state);
    downloadStageText =
        {
          'checking': 'Checking model and free storage',
          'idle': 'Choose a model to download or use',
          'downloading': 'Downloading model. You can leave this screen.',
          'paused': 'Paused. Resume when ready.',
          'verifying': 'Verifying model integrity',
          'installed': 'Model installed. Checking runtime compatibility.',
          'initializing': 'Initializing and testing the on-device model',
          'ready': 'On-device model ready',
          'failed': error ?? 'Setup failed. Retry when ready.',
          'cancelled': 'Download cancelled',
        }[state] ??
        state;
    _downloadStates.add({
      'state': state,
      'progress': downloadProgress,
      'bytes': downloadedBytes,
      'total': totalDownloadBytes,
      'error': error,
      'filename': _installingFilename,
      'request_id': _downloadRequestId,
      'selected_model_id': selectedModel.id,
    });
    final pending = _downloadCompletion;
    if (pending != null && !pending.isCompleted) {
      if (state == 'ready') pending.complete();
      if ({'failed', 'paused', 'cancelled'}.contains(state)) {
        pending.completeError(StateError(downloadStageText));
      }
    }
  }

  Future<void> _acceptDownloadState(Map<String, dynamic> event) async {
    await loadPersistedSettings();
    final filename = event['filename'] as String? ?? '';
    final requestId = event['request_id'] as String?;
    if (filename != selectedModel.filename ||
        (_downloadRequestId != null && requestId != _downloadRequestId)) {
      return;
    }
    _installingFilename = filename;
    _downloadRequestId ??= requestId;
    downloadedBytes = (event['bytes'] as num?)?.toInt() ?? 0;
    totalDownloadBytes = (event['total'] as num?)?.toInt() ?? 0;
    downloadProgress = (event['progress'] as num?)?.toDouble() ?? 0;
    final state = event['state'] as String? ?? 'failed';
    if (state == 'installed') {
      if (downloadState == 'initializing' ||
          (downloadState == 'ready' && _isModelLoaded)) {
        return;
      }
      try {
        final target = supportedModels.firstWhere(
          (m) => m.filename == filename,
        );
        if (selectedModel.id != target.id) {
          _setDownloadState('paused');
          return;
        }
        await activateSelectedModel();
      } catch (error) {
        _setDownloadState('failed', error: error.toString());
      }
      return;
    }
    _setDownloadState(
      state,
      error: (event['error'] as String?)?.isNotEmpty == true
          ? event['error'] as String
          : null,
    );
  }

  Future<void> _runNativeDownload(
    StreamController<double> controller, {
    String? modelId,
  }) async {
    StreamSubscription<Map<String, dynamic>>? updates;
    try {
      await loadPersistedSettings();
      final target = modelId == null
          ? selectedModel
          : supportedModels.firstWhere((m) => m.id == modelId);
      if (target.id != selectedModel.id) {
        throw StateError('Select this model before downloading it.');
      }
      _installingFilename = target.filename;
      _downloadRequestId = 'install-${DateTime.now().microsecondsSinceEpoch}';
      setupFailed = false;
      downloadProgress = 0;
      downloadedBytes = 0;
      totalDownloadBytes = target.sizeBytes;
      _setDownloadState('checking');
      // Subscribe before starting the service so cached or fast completions cannot be lost.
      _downloadSubscription ??= _downloadEventChannel
          .receiveBroadcastStream()
          .listen(
            (event) => unawaited(
              _acceptDownloadState(Map<String, dynamic>.from(event as Map)),
            ),
            onError: (Object error) =>
                _setDownloadState('failed', error: error.toString()),
          );
      updates = downloadStates.listen((event) {
        if (!controller.isClosed) {
          controller.add((event['progress'] as num).toDouble());
        }
      });
      _downloadCompletion = Completer<void>();
      // Install an error handler before invoking native code.
      final completion = _downloadCompletion!.future;
      unawaited(completion.catchError((Object _) {}));
      final started = await _downloadChannel.invokeMethod<bool>(
        'startDownload',
        {
          'url': target.url,
          'filename': target.filename,
          'size': target.sizeBytes,
          'sha256': target.sha256,
          'request_id': _downloadRequestId,
        },
      );
      if (started != true) {
        throw StateError('Could not start the model download.');
      }
      await completion;
      controller.add(1);
    } catch (error) {
      if (!{'paused', 'cancelled'}.contains(downloadState)) {
        _setDownloadState('failed', error: error.toString());
      }
      controller.addError(error);
    } finally {
      await updates?.cancel();
      _downloadCompletion = null;
      await controller.close();
    }
  }

  Future<void> pauseDownload() async {
    if (!{'checking', 'downloading', 'verifying'}.contains(downloadState)) {
      return;
    }
    await _downloadChannel.invokeMethod<void>('pauseDownload', {
      'request_id': _downloadRequestId,
    });
    _setDownloadState('paused');
    await _downloadTask;
  }

  Future<void> cancelDownload() async {
    if (downloadState == 'initializing') return;
    try {
      await _downloadChannel.invokeMethod<void>('cancelDownload', {
        'request_id': _downloadRequestId,
      });
    } catch (_) {}
    _setDownloadState('cancelled');
    isDownloading = false;
    await _downloadTask;
  }

  Future<bool> activateSelectedModel() async {
    if (isReady) return true;
    setupFailed = false;
    _setDownloadState('initializing');
    final ready = await initialize();
    if (ready) {
      downloadProgress = 1;
      _setDownloadState('ready');
    } else {
      setupFailed = true;
      _setDownloadState(
        'failed',
        error:
            initializationError ??
            'Model saved, but it could not start on this phone. Retry setup or choose Compact Assistant.',
      );
    }
    return ready;
  }

  /// Delete the local model file to free up space
  Future<bool> deleteModel({String? modelId}) async {
    try {
      if (isDownloading) {
        throw StateError(
          'Finish or cancel model setup before deleting a model.',
        );
      }
      if (_initFuture != null) await _initFuture;
      final targetModel = modelId != null
          ? supportedModels.firstWhere((m) => m.id == modelId)
          : selectedModel;

      final supportDir = await getApplicationSupportDirectory();
      final modelFile = File('${supportDir.path}/llm/${targetModel.filename}');
      if (await modelFile.exists()) {
        if (targetModel.id == selectedModel.id) await unload();
        await modelFile.delete();
        if (targetModel.id == selectedModel.id) {
          _isModelLoaded = false;
          _evaluatedTps = null;
          _evaluatedSpeedText = null;
          _setDownloadState('idle');
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to delete model file: $e');
      return false;
    }
  }


  /// Hashing a multi-GB model on every init takes tens of seconds, so a
  /// verified result is remembered per file size and modification time.
  Future<bool> _modelHashVerified(File file, LocalModel model) async {
    final stamp =
        '${model.sha256}|${await file.length()}|${(await file.lastModified()).millisecondsSinceEpoch}';
    final key = 'model_verified_${model.filename}';
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      if (prefs.getString(key) == stamp) return true;
    } catch (_) {}
    final ok =
        (await crypto.sha256.bind(file.openRead()).first).toString() ==
        model.sha256;
    if (ok) {
      try {
        await prefs?.setString(key, stamp);
      } catch (_) {}
    }
    return ok;
  }

  Future<bool> initialize({
    String preferredBackend = 'GPU',
    int? maxTokens,
    double? temperature,
    int topK = 40,
    bool forceReinit = false,
  }) async {
    if (_selectedModelId == null) {
      await loadPersistedSettings();
    }

    final targetModel = selectedModel;
    final selectionRevision = _selectionRevision;

    if (_initialized && _isModelLoaded && !forceReinit) return true;

    if (_initFuture != null) {
      debugPrint(
        '[LocalAIService] Initialization already in progress, awaiting existing future...',
      );
      return _initFuture!;
    }

    final completer = Completer<bool>();
    _initFuture = completer.future;

    try {
      initializationError = null;
      _initialized = true;
      final supportDir = await getApplicationSupportDirectory();
      final candidate = File('${supportDir.path}/llm/${targetModel.filename}');
      if (!await candidate.exists() ||
          await candidate.length() != targetModel.sizeBytes ||
          !await _modelHashVerified(candidate, targetModel)) {
        throw StateError(
          'Model integrity check failed. Download this model again.',
        );
      }
      // Query hardware probe for optimal backend (cached on Kotlin side)
      var effectiveBackend = preferredBackend;
      if (preferredBackend.toUpperCase() == 'GPU') {
        try {
          final profile = await getHardwareProfile();
          effectiveBackend = profile['optimalLlmBackend'] as String? ?? 'GPU';
          debugPrint(
            '[LocalAIService] Hardware probe selected backend: $effectiveBackend',
          );
        } catch (e) {
          debugPrint(
            '[LocalAIService] Hardware probe failed, using default: $e',
          );
        }
      }

      debugPrint(
        '[LocalAIService] Requesting MainActivity to ensure ${targetModel.name} is loaded on $effectiveBackend backend...',
      );
      final targetMaxTokens = maxTokens ?? dynamicMaxTokens;
      final targetTemp = temperature ?? dynamicTemperature;

      var loaded = false;
      try {
        loaded =
            await _channel.invokeMethod<bool>('setModel', {
              'filename': targetModel.filename,
              'preferredBackend': effectiveBackend,
              'maxTokens': targetMaxTokens,
              'temperature': targetTemp,
              'topK': topK,
            }) ??
            false;
      } catch (e) {
        debugPrint(
          '[LocalAIService] setModel timed out or failed on $effectiveBackend backend: $e',
        );
        loaded = false;
      }

      // Fallback chain: NPU -> GPU -> CPU
      if (!loaded && effectiveBackend.toUpperCase() == 'NPU') {
        debugPrint(
          '[LocalAIService] Failed to load model on NPU backend. Retrying with GPU backend...',
        );
        try {
          loaded =
              await _channel.invokeMethod<bool>('setModel', {
                'filename': targetModel.filename,
                'preferredBackend': 'GPU',
                'maxTokens': targetMaxTokens,
                'temperature': targetTemp,
                'topK': topK,
              }) ??
              false;
          effectiveBackend = 'GPU';
        } catch (e) {
          debugPrint(
            '[LocalAIService] setModel timed out or failed on GPU fallback: $e',
          );
          loaded = false;
        }
      }

      if (!loaded && effectiveBackend.toUpperCase() == 'GPU') {
        debugPrint(
          '[LocalAIService] Failed to load model on GPU backend. Retrying with CPU backend fallback...',
        );
        try {
          loaded =
              await _channel.invokeMethod<bool>('setModel', {
                'filename': targetModel.filename,
                'preferredBackend': 'CPU',
                'maxTokens': targetMaxTokens,
                'temperature': targetTemp,
                'topK': topK,
              }) ??
              false;
          effectiveBackend = 'CPU';
        } catch (e) {
          debugPrint(
            '[LocalAIService] setModel timed out or failed on CPU backend fallback: $e',
          );
          loaded = false;
        }
      }

      _isModelLoaded = false;
      debugPrint('[LocalAIService] Model loaded status: $loaded');

      if (loaded) {
        final probe = await _generateResponse(
          'Reply with the single word Ready.',
        );
        loaded = probe.trim().isNotEmpty && !probe.startsWith('Error:');
        loaded = loaded && selectionRevision == _selectionRevision;
        _isModelLoaded = loaded;
        _activeModelId = loaded ? targetModel.id : null;
        // Do not retain the smoke-test conversation as user history.
        if (loaded) await resetNativeConversation([]);
      }

      if (!loaded) {
        initializationError =
            'Model saved, but ${targetModel.name} could not start on this phone. Retry setup or choose Compact Assistant.';
      }
      completer.complete(loaded);
      return loaded;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to initialize local AI model: $e');
      _isModelLoaded = false;
      _activeModelId = null;
      initializationError = e.toString();
      completer.complete(false);
      return false;
    } finally {
      _initFuture = null;
    }
  }

  /// Evaluates token generation speed (TPS) on device using a quick diagnostic prompt
  Future<double> evaluateTokenGenerationSpeed() async {
    if (!_isModelLoaded) return 0.0;

    debugPrint(
      '[LocalAIService] Starting token generation speed diagnostic...',
    );
    final stopwatch = Stopwatch()..start();
    int charCount = 0;

    try {
      const testPrompt = "Count: 1, 2, 3.";
      await generateResponse(
        testPrompt,
        onChunk: (chunk) {
          charCount += chunk.length;
        },
      );
      stopwatch.stop();
      final ms = stopwatch.elapsedMilliseconds;
      if (ms == 0) {
        _evaluatedTps = -1.0;
        _evaluatedSpeedText = "Unknown speed (test failed)";
        return 0.0;
      }

      final tokenCount = charCount / 4.0;
      final seconds = ms / 1000.0;
      final tps = tokenCount / seconds;
      _evaluatedTps = tps;

      if (tps > 15) {
        _evaluatedSpeedText =
            "${tps.toStringAsFixed(1)} estimated tokens/sec (Fast)";
      } else if (tps > 5) {
        _evaluatedSpeedText =
            "${tps.toStringAsFixed(1)} estimated tokens/sec (Moderate)";
      } else {
        _evaluatedSpeedText =
            "${tps.toStringAsFixed(1)} estimated tokens/sec (Slow)";
      }

      debugPrint(
        '[LocalAIService] Performance test: generated $charCount chars (~$tokenCount tokens) in $seconds sec -> $_evaluatedSpeedText',
      );
      return tps;
    } catch (e) {
      debugPrint(
        '[LocalAIService] Failed to evaluate token generation speed: $e',
      );
      _evaluatedTps = -1.0;
      _evaluatedSpeedText = "Unknown speed (error)";
      return 0.0;
    }
  }

  /// Get list of available models downloaded on device.
  Future<List<String>> getAvailableModels() async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod<List<dynamic>>(
        'getAvailableModels',
      );
      return list?.map((e) => e.toString()).toList() ?? [];
    } catch (e) {
      debugPrint('[LocalAIService] Failed to get available models: $e');
      return [];
    }
  }

  /// Set the active model file.
  Future<bool> setModel(
    String filename, {
    String preferredBackend = 'CPU',
    int maxTokens = 1024,
    double temperature = 0.8,
    int topK = 40,
  }) async {
    try {
      final success =
          await _channel.invokeMethod<bool>('setModel', {
            'filename': filename,
            'preferredBackend': preferredBackend,
            'maxTokens': maxTokens,
            'temperature': temperature,
            'topK': topK,
          }) ??
          false;
      _isModelLoaded = success;
      return success;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to set model: $e');
      _isModelLoaded = false;
      return false;
    }
  }

  /// Execute Chat with ReAct loop entirely offline on the device.
  Future<AgentResponse> chat(
    String message, {
    List<Map<String, dynamic>>? conversationHistory,
    Map<String, dynamic>? userContext,
    required String userId,
    void Function(String toolName)? onToolCall,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
  }) async {
    // When no local model file is present, return an actionable onboarding message.
    // Users must download a model from the AI Setup screen before chatting.
    if (!_isModelLoaded) {
      await initialize(); // Attempt — in case model was downloaded since last check
      if (!_isModelLoaded) {
        debugPrint(
          '[LocalAIService] No model loaded — returning download prompt',
        );
        const downloadPrompt =
            '📲 **AI Model Not Set Up Yet**\n\n'
            'To chat with the AI advisor, please download an on-device model first.\n\n'
            '**Steps:**\n'
            '1. Tap the ⚙️ icon (top right of this screen)\n'
            '2. Choose a model — *Standard Assistant* is recommended for most phones\n'
            '3. Tap **Download & Set Up** and wait for the download to complete\n\n'
            'All AI processing runs 100% on your device — no data leaves your phone.';
        if (onProgress != null) {
          onProgress(downloadPrompt, thinking: null, isFinal: true);
        }
        return AgentResponse(
          response: downloadPrompt,
          actionTaken: false,
          inferenceMode: 'no_model',
        );
      }
    }

    try {
      String financialProfile = "";
      if (userContext != null && userContext.containsKey('financial_context')) {
        financialProfile = userContext['financial_context']?.toString() ?? "";
      } else {
        financialProfile = await dataService.getAiContext(userId);
      }

      if (_isCasualGreeting(message)) {
        final reply =
            "Hey! 👋 I'm your on-device financial advisor. Ask me about your spending, budgets, savings, or investments.";
        if (onProgress != null) {
          onProgress(reply, thinking: null, isFinal: true);
        }
        return AgentResponse(
          response: reply,
          actionTaken: false,
          inferenceMode: 'local_fast',
        );
      }

      final lowerQuery = message.toLowerCase().trim();

      // Fetch the full database context (transactions, budgets, goals, scheduled bills, streaks, family groups, and user profile)
      final fullDatabaseContextMap = await _buildFullDatabaseContext(
        userId,
        message,
      );

      String ragContext = fullDatabaseContextMap['rag'] ?? '';
      final profileContext = fullDatabaseContextMap['profile'] ?? '';
      if (profileContext.isNotEmpty) {
        financialProfile =
            "$financialProfile\n\n=== USER PROFILE DETAILS ===\n$profileContext";
      }

      if (userContext != null && userContext.containsKey('chat_history_rag')) {
        final chatHistoryRag =
            userContext['chat_history_rag']?.toString() ?? "";
        if (chatHistoryRag.isNotEmpty) {
          ragContext =
              "$ragContext\n\n=== RELEVANT PAST CHAT HISTORY ===\n$chatHistoryRag\n=================================";
        }
      }

      final isDetailRequest =
          lowerQuery.contains('everything') ||
          lowerQuery.contains('all') ||
          lowerQuery.contains('list') ||
          lowerQuery.contains('history') ||
          lowerQuery.contains('show') ||
          lowerQuery.contains('read');

      final systemPrompt = _buildSystemPrompt(
        financialProfile,
        isDetailRequest: isDetailRequest,
      );

      final tags = _getModelTags();
      final promptBuffer = StringBuffer();

      // System instructions block
      promptBuffer.write(tags.startSystem);
      promptBuffer.writeln(systemPrompt);
      promptBuffer.write(tags.endSystem);

      // KV Cache optimization: Seed history in native LiteRT session
      bool kvCacheSeeded = false;
      if (conversationHistory != null && conversationHistory.isNotEmpty) {
        final nativeMessages = conversationHistory.map((msg) {
          final role = msg['role'] == 'user' ? 'user' : 'model';
          final content = msg['content']?.toString() ?? '';
          return {'role': role, 'text': content};
        }).toList();

        kvCacheSeeded = await resetNativeConversation(nativeMessages);
        if (!kvCacheSeeded) {
          debugPrint(
            '[LocalAIService] KV cache seed failed, falling back to history-in-prompt',
          );
        }
      }

      // If KV cache seeded successfully, skip history in prompt (LiteRT session has it)
      // If KV cache failed or no history, include history in prompt as fallback
      if (!kvCacheSeeded) {
        // Calculate sliding history window with token budget (fallback mode)
        final List<String> historyTurns = [];
        int historyTokenBudget = _maxHistoryTokens;

        if (conversationHistory != null && conversationHistory.isNotEmpty) {
          // Process history starting from the newest messages
          for (final msg in conversationHistory.reversed) {
            final content = msg['content']?.toString() ?? '';
            final role = msg['role'] == 'user' ? 'user' : 'model';
            final startTag = role == 'user' ? tags.startUser : tags.startModel;
            final endTag = role == 'user' ? tags.endUser : tags.endModel;
            final turnText = "$startTag$content$endTag";
            final turnTokens = _estimateTokens(turnText);

            if (historyTokenBudget - turnTokens > 0) {
              historyTurns.add(turnText);
              historyTokenBudget -= turnTokens;
            } else {
              break; // Stop adding when budget is exhausted
            }
          }
        }

        // Write history in chronological order (oldest to newest)
        for (final turn in historyTurns.reversed) {
          promptBuffer.write(turn);
        }
      }

      // Latest turn contains user query and dynamic RAG context
      promptBuffer.write(tags.startUser);
      if (ragContext.isNotEmpty) {
        promptBuffer.writeln("### Local Context (RAG):");
        promptBuffer.writeln(ragContext);
        promptBuffer.writeln("");
      }
      promptBuffer.writeln("### User Query:");
      promptBuffer.writeln(message);
      promptBuffer.write(tags.endUser);

      // Start of assistant response
      promptBuffer.write(tags.startModel);

      debugPrint('[LocalAIService] RAG Prompt:\n${promptBuffer.toString()}');

      String accumulatedResponse = "";
      final responseText = await _generateResponse(
        promptBuffer.toString(),
        onChunk: (chunk) {
          accumulatedResponse += chunk;
          if (onProgress != null) {
            _parseIncrementalResponse(
              accumulatedResponse,
              onProgress,
              false,
            );
          }
        },
        onPhaseChange: (phase) {
          if (onProgress != null) {
            if (phase == 'prefill') {
              onProgress('', thinking: 'Analyzing context...', isFinal: false);
            }
            // Note: 'decode' phase is handled by onChunk receiving first token
          }
        },
      );

      final finalAnswer = _cleanResponse(responseText);
      if (onProgress != null) {
        _parseIncrementalResponse(responseText, onProgress, true);
      }

      // Tool call detection: if model emitted TOOL_CALL, return confirmation response
      final tc = _parseToolCall(responseText, finalAnswer);
      if (tc != null) return tc;

      return AgentResponse(
        response: finalAnswer,
        actionTaken: false,
        inferenceMode: 'local_device',
      );
    } catch (e) {
      debugPrint('[LocalAIService] Chat error: $e');
      return AgentResponse(
        response:
            "I encountered an error during on-device analysis: ${e.toString()}",
        actionTaken: false,
        inferenceMode: 'local_error',
      );
    }
  }

  /// AI Core based structured transaction data extraction from raw text (OCR / PDFs)

  Future<List<Map<String, dynamic>>> extractTransactionsWithAICore(
    String rawText,
  ) async {
    if (!_isModelLoaded) {
      await initialize();
    }
    if (!_isModelLoaded) {
      // Model not loaded, run fallback immediately
      return _fallbackExtractTransactions(rawText);
    }

    try {
      final truncatedText = rawText.length > 3000
          ? rawText.substring(0, 3000)
          : rawText;
      final prompt =
          """Extract transactions from text as JSON array: [{"date":"YYYY-MM-DD","description":"","amount":0.0,"type":"expense|income","category":""}]
Text:\n$truncatedText""";

      final jsonResponse = await _generateResponse(prompt);

      // Extract the JSON array block safely
      String jsonText = jsonResponse.trim();
      int startIdx = jsonText.indexOf('[');
      int endIdx = jsonText.lastIndexOf(']');
      if (startIdx != -1 && endIdx != -1 && endIdx > startIdx) {
        jsonText = jsonText.substring(startIdx, endIdx + 1);
      } else {
        jsonText = jsonText
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
      }

      final List<dynamic> list = jsonDecode(jsonText);
      return list.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      debugPrint(
        '[LocalAIService] AI Core extraction failed, using robust fallback: $e',
      );
      return _fallbackExtractTransactions(rawText);
    }
  }

  /// Robust Regex-based fallback transaction extraction for receipts and bank statements
  List<Map<String, dynamic>> _fallbackExtractTransactions(String rawText) {
    debugPrint('[LocalAIService] Running OCR fallback parsing...');
    final lines = rawText.split('\n');

    // 1. Extract Vendor (use TransactionCategorizer and reject timestamp/status-bar/UI noise)
    String vendor = 'Unknown Vendor';
    for (final line in lines) {
      final cleaned = line.trim();
      if (cleaned.isEmpty) continue;
      final lower = cleaned.toLowerCase();
      if (lower.contains('tax') ||
          lower.contains('invoice') ||
          lower.contains('bill') ||
          lower.contains('receipt') ||
          lower.contains('grand total') ||
          lower.contains('subtotal') ||
          lower.contains('welcome') ||
          lower.contains('payment successful')) {
        continue;
      }
      // Check if line is purely row numbers, time or status bar noise (e.g., 06=, 05, 10==13 am, 10:13 AM, 5G, 100%)
      if (RegExp(
            r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$',
            caseSensitive: false,
          ).hasMatch(cleaned) ||
          RegExp(
            r'^\s*\d{1,2}\s*[:=.\-_]{1,3}\s*\d{2}(?:\s*[:=.\-_]{1,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\s*$',
            caseSensitive: false,
          ).hasMatch(lower) ||
          RegExp(
            r'^\s*(?:am|pm|hrs|\d{1,3}%|5g|4g|3g|lte|volte|wifi)\s*$',
            caseSensitive: false,
          ).hasMatch(lower)) {
        continue;
      }
      final cleanMerchant = TransactionCategorizer.extractCleanMerchant(
        cleaned,
      );
      if (cleanMerchant != 'Transaction' &&
          cleanMerchant.isNotEmpty &&
          TransactionCategorizer.isValidDescription(cleanMerchant)) {
        vendor = cleanMerchant;
        break;
      }
    }

    // 2. Extract Date
    String dateStr = DateTime.now().toString().substring(0, 10);
    final dateRegs = [
      RegExp(r'(\d{4})[-\/.](\d{2})[-\/.](\d{2})'), // YYYY-MM-DD
      RegExp(r'(\d{2})[-\/.](\d{2})[-\/.](\d{4})'), // DD-MM-YYYY
    ];

    for (final reg in dateRegs) {
      final match = reg.firstMatch(rawText);
      if (match != null) {
        if (match.groupCount == 3) {
          final g1 = match.group(1)!;
          final g2 = match.group(2)!;
          final g3 = match.group(3)!;
          if (g1.length == 4) {
            dateStr = '$g1-$g2-$g3';
          } else {
            dateStr = '$g3-$g2-$g1';
          }
          break;
        }
      }
    }

    // 3. Extract Amount (look for totals, supports ₹, Rs., INR, रु.)
    double amount = 0.0;
    final amtRegex = RegExp(
      r'(total|amount|net|paid|rs\.?|₹|inr|रु\.?)\s*:?\s*(?:inr|rs\.?|₹|रु\.?)?\s*([0-9,]+\.[0-9]{2}|[0-9,]+)',
      caseSensitive: false,
    );

    final matches = amtRegex.allMatches(rawText);
    double maxAmt = 0.0;
    for (final match in matches) {
      final valStr = match.group(2)?.replaceAll(',', '') ?? '0';
      final val = double.tryParse(valStr) ?? 0.0;
      if (val > maxAmt) {
        maxAmt = val;
      }
    }
    if (maxAmt > 0.0) {
      amount = maxAmt;
    } else {
      // Fallback: match any floating point number and pick the largest (typical total)
      final anyNumRegex = RegExp(r'\b\d+\.\d{2}\b');
      final numMatches = anyNumRegex.allMatches(rawText);
      for (final match in numMatches) {
        final val = double.tryParse(match.group(0)!) ?? 0.0;
        if (val > amount) {
          amount = val;
        }
      }
    }

    // 4. Extract Category
    String category = 'Other';
    final lowerText = rawText.toLowerCase();
    if (lowerText.contains('uber') ||
        lowerText.contains('ola') ||
        lowerText.contains('metro') ||
        lowerText.contains('ride') ||
        lowerText.contains('cab')) {
      category = 'Transport';
    } else if (lowerText.contains('restaurant') ||
        lowerText.contains('swiggy') ||
        lowerText.contains('zomato') ||
        lowerText.contains('cafe') ||
        lowerText.contains('food') ||
        lowerText.contains('dining') ||
        lowerText.contains('starbucks')) {
      category = 'Food & Dining';
    } else if (lowerText.contains('dmart') ||
        lowerText.contains('grocer') ||
        lowerText.contains('supermarket') ||
        lowerText.contains('spencer') ||
        lowerText.contains('blinkit') ||
        lowerText.contains('instamart')) {
      category = 'Groceries';
    } else if (lowerText.contains('netflix') ||
        lowerText.contains('spotify') ||
        lowerText.contains('prime') ||
        lowerText.contains('hotstar') ||
        lowerText.contains('movie') ||
        lowerText.contains('cinema')) {
      category = 'Entertainment';
    } else if (lowerText.contains('pharmacy') ||
        lowerText.contains('apollo') ||
        lowerText.contains('medical') ||
        lowerText.contains('health') ||
        lowerText.contains('doctor') ||
        lowerText.contains('clinic')) {
      category = 'Healthcare';
    } else if (lowerText.contains('electricity') ||
        lowerText.contains('water') ||
        lowerText.contains('gas') ||
        lowerText.contains('utility') ||
        lowerText.contains('recharge') ||
        lowerText.contains('bill')) {
      category = 'Utilities';
    }

    // 5. Extract Invoice Number / GSTIN
    String? gstin;
    String? invoiceNum;

    final gstMatch = RegExp(
      r'gstin\s*:?\s*([0-9a-z]{15})',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (gstMatch != null) {
      gstin = gstMatch.group(1)?.toUpperCase();
    }

    final invMatch = RegExp(
      r'(invoice|bill|receipt)\s*no\.?\s*:?\s*(\S+)',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (invMatch != null) {
      invoiceNum = invMatch.group(2);
    }

    String notes = 'Parsed offline via VITT OCR.';
    if (gstin != null) notes += ' GSTIN: $gstin.';
    if (invoiceNum != null) notes += ' Invoice No: $invoiceNum.';

    return [
      {
        'date': dateStr,
        'description': vendor,
        'amount': amount,
        'type': 'expense',
        'category': category,
        'notes': notes,
      },
    ];
  }

  void _parseIncrementalResponse(
    String accumulated,
    void Function(String answer, {String? thinking, bool isFinal}) onProgress,
    bool isFinal,
  ) {
    String thinking = "";
    String answer = "";

    int thinkingStart = accumulated.indexOf('<thinking>');
    int thinkingEnd = accumulated.indexOf('</thinking>');
    int tagLength = 10;
    int closeTagLength = 11;

    if (thinkingStart == -1) {
      thinkingStart = accumulated.indexOf('<think>');
      if (thinkingStart != -1) {
        tagLength = 7;
        thinkingEnd = accumulated.indexOf('</think>');
        closeTagLength = 8;
      } else {
        thinkingStart = accumulated.indexOf('<thought>');
        if (thinkingStart != -1) {
          tagLength = 9;
          thinkingEnd = accumulated.indexOf('</thought>');
          closeTagLength = 10;
        }
      }
    }

    if (thinkingStart != -1) {
      if (thinkingEnd != -1) {
        thinking = _safeSubstring(
          accumulated,
          thinkingStart + tagLength,
          thinkingEnd,
        ).trim();
      } else {
        thinking = _safeSubstring(
          accumulated,
          thinkingStart + tagLength,
        ).trim();
      }
    }

    final answerStart = accumulated.indexOf('<answer>');
    final answerEnd = accumulated.indexOf('</answer>');
    if (answerStart != -1) {
      if (answerEnd != -1) {
        answer = _safeSubstring(accumulated, answerStart + 8, answerEnd).trim();
      } else {
        answer = _safeSubstring(accumulated, answerStart + 8).trim();
      }
    } else {
      if (thinkingEnd != -1) {
        answer = _safeSubstring(
          accumulated,
          thinkingEnd + closeTagLength,
        ).trim();
      } else if (thinkingStart == -1) {
        answer = accumulated.trim();
      } else {
        answer = "";
      }
    }

    answer = answer.replaceAll(RegExp(r'<[^>]*>?'), '');
    answer = answer.replaceAll(
      RegExp(r'\{"tool_call".*?\}\}', dotAll: true),
      '',
    );
    answer = answer.replaceAll(
      RegExp(r'\{\s*"tool_call".*?\}\s*\}', dotAll: true),
      '',
    );

    if (answer.trim().startsWith('{') &&
        (answer.contains('"tool_call"') || answer.contains('tool_call'))) {
      answer = "";
    }

    onProgress(
      answer,
      thinking: thinking.isNotEmpty ? thinking : null,
      isFinal: isFinal,
    );
  }

  // ==================== PROMPT & UTILS ====================

  /// Public wrapper for generating LLM responses. Used by ReActAgentService.
  Future<String> generateResponse(
    String prompt, {
    void Function(String chunk)? onChunk,
    void Function(String phase)? onPhaseChange,
  }) {
    return _generateResponse(
      prompt,
      onChunk: onChunk,
      onPhaseChange: onPhaseChange,
    );
  }

  /// Public wrapper for model tags. Used by ReActAgentService.
  ModelTags getModelTags() => _getModelTags();

  /// Private helper to generate response, handling streaming aggregation internally for ReAct logic
  int _requestCounter = 0;
  int _cancellationEpoch = 0;
  int get cancellationEpoch => _cancellationEpoch;
  Completer<String>? _generationCompletion;

  Future<void> unload() async {
    _conversationRevision++;
    await cancelGeneration();
    await _channel.invokeMethod<void>('unloadModel');
    _isModelLoaded = false;
    _activeModelId = null;
    _initialized = false;
    _promptCache.invalidate();
  }

  Future<void> cancelGeneration() async {
    _conversationRevision++;
    _cancellationEpoch++;
    final active = _generationCompletion;
    if (active != null && !active.isCompleted) {
      active.completeError(StateError('Response cancelled'));
    }
    await _channel.invokeMethod<void>('cancelGeneration');
  }

  /// Listen before starting generation. Only the matching request can complete it.
  Future<String> _generateResponse(
    String prompt, {
    void Function(String chunk)? onChunk,
    void Function(String phase)? onPhaseChange,
  }) {
    final epoch = _cancellationEpoch;
    return _synchronized(() async {
      if (epoch != _cancellationEpoch) throw StateError('Response cancelled');
      final requestId =
          '${DateTime.now().microsecondsSinceEpoch}-${++_requestCounter}';
      final completer = Completer<String>();
      _generationCompletion = completer;
      final buffer = StringBuffer();
      var firstChunk = true;
      metrics.startPrefill();
      metrics.promptTokens = 0; // Runtime tokenizer counts are not exposed.
      metrics.outputTokens = 0;
      metrics.tps = null;
      metrics.modelId = selectedModel.id;
      final requestWatch = Stopwatch()..start();
      var succeeded = false;
      onPhaseChange?.call('prefill');
      final subscription = _responseStream.listen(
        (data) {
          if (data['requestId'] != requestId || completer.isCompleted) return;
          if (data['error'] != null) {
            completer.completeError(
              StateError('The on-device response stopped.'),
            );
            return;
          }
          final text = data['text'] as String? ?? '';
          if (text.isNotEmpty) {
            if (buffer.length + text.length > AgentToolParser.maxOutputChars) {
              completer.completeError(StateError('output_limit'));
              return;
            }
            if (firstChunk) {
              firstChunk = false;
              metrics.endPrefill();
              PerformanceMonitor().record(
                'first_token_ms',
                requestWatch.elapsedMicroseconds / 1000,
                requestId: requestId,
              );
              metrics.startDecode();
              onPhaseChange?.call('decode');
            }
            buffer.write(text);
            try {
              onChunk?.call(text);
            } catch (error) {
              completer.completeError(error);
              return;
            }
          }
          if (data['isDone'] == true) {
            metrics.endPrefill();
            metrics.endDecode();
            completer.complete(buffer.toString());
          }
        },
        onError: (Object error) {
          if (!completer.isCompleted) completer.completeError(error);
        },
      );
      // Attach immediately: native can emit an error before the method reply arrives.
      unawaited(completer.future.catchError((Object _) => ''));
      try {
        final result = await _channel
            .invokeMethod<String>('generateResponse', {
              'requestId': requestId,
              'prompt': prompt.length > 16000
                  ? prompt.substring(0, 16000)
                  : prompt,
              'stream': true,
              'maxTokens': dynamicMaxTokens,
              'temperature': dynamicTemperature,
              'topK': 40,
            })
            .timeout(const Duration(seconds: 15));
        if (result != 'streaming_started' && !completer.isCompleted) {
          if (result == null || result.startsWith('Error:')) {
            throw StateError(
              'The on-device model could not generate a response.',
            );
          }
          onChunk?.call(result);
          completer.complete(result);
        }
        final answer = await completer.future.timeout(
          const Duration(minutes: 2),
        );
        succeeded = true;
        return answer;
      } finally {
        PerformanceMonitor().record(
          'generation_total_ms',
          requestWatch.elapsedMicroseconds / 1000,
          requestId: requestId,
          success: succeeded,
        );
        await subscription.cancel();
        _generationCompletion = null;
        if (!succeeded) {
          _conversationRevision++;
          await _channel.invokeMethod<void>('cancelGeneration');
        }
      }
    });
  }

  bool get isReasoningModel => selectedModel.id == 'gemma_4_e2b';

  ModelTags _getModelTags() {
    return const ModelTags(
      startUser: '<start_of_turn>user\n',
      endUser: '<end_of_turn>\n',
      startModel: '<start_of_turn>model\n',
      endModel: '<end_of_turn>\n',
      startSystem: '<start_of_turn>system\n',
      endSystem: '<end_of_turn>\n',
    );
  }

  String _buildSystemPrompt(
    String financialProfile, {
    bool isDetailRequest = false,
  }) {
    // Check cache first
    final cachedPrompt = _promptCache.getSystemPrompt(
      financialProfile,
      isDetailRequest: isDetailRequest,
    );
    if (cachedPrompt != null) {
      return cachedPrompt;
    }

    // ── IDENTITY ──────────────────────────────────────────────────────────────
    const identity =
        '''You are VITT, an educational on-device personal finance assistant. Use local records as evidence. Do not claim current tax or legal advice. All computation runs 100% on-device — never send data externally.

CRITICAL MATH RULES (follow without exception):
1. NEVER approximate financial numbers in your head. For any calculation involving compound interest, EMI, SIP, tax, FIRE number, or loan payoff — use the TOOL_CALL mechanism instead of estimating.
2. When a TOOL_CALL returns a result, present EVERY field from the result with the ₹ symbol and 2 decimal places.
3. If you must do arithmetic manually (e.g., simple addition/subtraction), show EVERY step clearly:
   - Write out the formula first (e.g., "EMI = P × r(1+r)^n / ((1+r)^n − 1)")
   - Substitute the actual values
   - Show intermediate results
   - State the final answer on its own line prefixed with "✅ Result:"
4. NEVER write vague phrases like "approximately", "roughly", or "around X" when an exact answer is possible via tool.
5. If the user asks for a calculation and no tool covers it, say what formula you are using and compute step-by-step.

AVAILABLE MATH TOOLS (always prefer these for accuracy):
- calculate_sip: SIP future value, returns {future_value, total_invested, wealth_gained}
- calculate_emi: EMI for any loan, returns {emi, total_payment, total_interest}
- calculate_compound_interest: FD/RD/lumpsum compounding, returns {maturity_amount, interest_earned}
- calculate_emergency_fund: Emergency fund requirement, returns {recommended_fund, months_covered}
- calculate_savings_rate: Savings % from income & expenses, returns {savings_rate, monthly_surplus}
- calculate_fire_number: FIRE corpus target, returns {fire_number, years_to_fire}
- calculate_debt_payoff: Debt-free timeline, returns {months_to_payoff, total_interest, savings_vs_minimum}
- project_net_worth: 5-year net worth projection, returns {year_1..year_5_net_worth}
- calculate_tax_savings: Old vs New regime comparison, returns {old_tax, new_tax, regime_recommendation}
ACTION TOOLS (require user confirmation):
- add_transaction, create_budget, create_savings_goal, create_scheduled_payment

TOOL_CALL FORMAT: Emit on its own line at the END of your response:
TOOL_CALL:{"tool":"<name>","args":{<json_args>}}

OUTPUT FORMAT (always):
<thinking>
[Brief explanation of the data and assumptions used]
</thinking>
<answer>
[Your final response in clean markdown. Use ₹ Indian format (₹1,00,000 = 1 lakh).
Use headings, bullet points, and tables where they add clarity.
State assumptions beside projections. The app links to its educational AI notice.]
</answer>

RESPONSE STYLE RULES:
- English only (unless user writes in another language — then match their language).
- Use Indian number formatting: ₹1,00,000 (1 lakh), ₹10,00,000 (10 lakhs), ₹1,00,00,000 (1 crore).
- Be concise but precise. Show math, not just answers.
- When referencing the user's data, quote the EXACT numbers from context (not estimates).
- For spending questions, always compute % of income/total if income is known.
- Never suggest specific stocks or funds by name as "buy" recommendations.''';

    final prompt =
        '''<system_instructions>
$identity
</system_instructions>

<user_financial_context>
$financialProfile
</user_financial_context>''';

    // Cache the prompt
    _promptCache.cacheSystemPrompt(prompt, financialProfile);

    return prompt;
  }

  /// Public helper for building system prompts with profile context
  String buildSystemPromptWithProfile({
    required String query,
    required double income,
    required double expenses,
    List<Map<String, dynamic>> transactions = const [],
  }) {
    final profileBuffer = StringBuffer();
    profileBuffer.writeln('User Query: $query');
    profileBuffer.writeln('Monthly Income: ₹${income.toStringAsFixed(2)}');
    profileBuffer.writeln('Monthly Expenses: ₹${expenses.toStringAsFixed(2)}');
    if (transactions.isNotEmpty) {
      profileBuffer.writeln('Recent Transactions:');
      for (final tx in transactions) {
        profileBuffer.writeln(
          '- ${tx['date'] ?? ''} ${tx['description']}: ₹${tx['amount']}',
        );
      }
    }
    return _buildSystemPrompt(profileBuffer.toString());
  }

  // ─── TOOL CALL PARSING ────────────────────────────────────────────────────

  AgentResponse? _parseToolCall(String rawResponse, String cleanAnswer) {
    final parsed = AgentToolParser.parse(rawResponse);
    if (!parsed.hasIntent) return null;
    if (parsed.error != null) {
      return AgentResponse(
        response: 'The advisor could not complete a valid tool request.',
        actionTaken: false,
        error: parsed.error,
      );
    }
    try {
      final tool = parsed.call!.tool;
      final args = parsed.call!.args;
      const actionTools = {
        'add_transaction',
        'create_budget',
        'create_savings_goal',
        'create_scheduled_payment',
      };
      const mathTools = {
        'calculate_sip',
        'calculate_emi',
        'calculate_compound_interest',
        'calculate_emergency_fund',
        'calculate_savings_rate',
        'calculate_fire_number',
        'calculate_debt_payoff',
        'project_net_worth',
        'calculate_tax_savings',
      };

      if (mathTools.contains(tool)) {
        final mathResult = LocalToolsService().executeMathToolSync(tool, args);
        final formattedMath = _formatMathOutput(tool, mathResult);
        return AgentResponse(
          response: cleanAnswer.isNotEmpty
              ? '$cleanAnswer\n\n$formattedMath'
              : formattedMath,
          actionTaken: false,
          needsConfirmation: false,
          actionType: tool,
          actionData: args,
          inferenceMode: 'local_device',
        );
      }

      if (!actionTools.contains(tool)) return null;
      final validationError = FinancialActionValidator.validate(tool, args);
      if (validationError != null) {
        return AgentResponse(
          response: validationError,
          actionTaken: false,
          error: validationError,
        );
      }
      return AgentResponse(
        response: cleanAnswer.isNotEmpty
            ? cleanAnswer
            : _buildConfirmMessage(tool, args),
        actionTaken: false,
        needsConfirmation: true,
        actionType: tool,
        actionData: args,
        inferenceMode: 'local_device',
      );
    } catch (e) {
      debugPrint('[LocalAIService] TOOL_CALL parse error: $e');
      return null;
    }
  }

  String _formatMathOutput(String tool, Map<String, dynamic> res) {
    final buffer = StringBuffer(
      '🔢 **Deterministic Calculation Result (High Precision):**\n',
    );
    res.forEach((key, value) {
      if (key == 'error') {
        buffer.writeln('⚠️ Error: $value');
        return;
      }
      final title = key.replaceAll('_', ' ').toUpperCase();
      if (value is double) {
        buffer.writeln('- **$title**: ₹${value.toStringAsFixed(2)}');
      } else {
        buffer.writeln('- **$title**: $value');
      }
    });
    return buffer.toString();
  }

  String _buildConfirmMessage(String tool, Map<String, dynamic> a) {
    switch (tool) {
      case 'add_transaction':
        return 'Record ₹${a['amount']} ${a['type'] ?? 'expense'} for "${a['description']}"?';
      case 'create_budget':
        return 'Set ₹${a['amount']} ${a['period'] ?? 'monthly'} budget for ${a['category']}?';
      case 'create_savings_goal':
        return 'Create goal "${a['name']}" targeting ₹${a['target_amount']}?';
      case 'create_scheduled_payment':
        return 'Schedule ${a['frequency'] ?? 'monthly'} ₹${a['amount']} for "${a['name']}"?';
      default:
        return 'Confirm below to save.';
    }
  }

  // ─── END TOOL CALL PARSING ─────────────────────────────────────────────────

  /// Builds a complete transaction history context organized by category totals and trends, using TurboVec for semantic search of transactions
  Future<String> _buildOrganizedTransactionContext(String userMessage) async {
    final db = DatabaseHelper();

    // 1. SQL-aggregated category summary (replaces 200-row Dart scan)
    final categorySummary = await db.getTransactionSummaryByCategory();

    if (categorySummary.isEmpty) {
      return "No transaction history found.";
    }

    // 2. SQL-aggregated monthly trend (replaces Dart iteration)
    final monthlyTrend = await db.getMonthlyTrend(months: 3);

    // 3. Compute totals from SQL results
    double totalExpense = 0.0;
    double totalIncome = 0.0;
    for (final row in categorySummary) {
      totalExpense += (row['total_expense'] as num?)?.toDouble() ?? 0.0;
      totalIncome += (row['total_income'] as num?)?.toDouble() ?? 0.0;
    }

    // 4. Build trend summary
    final trendBuffer = StringBuffer();
    trendBuffer.writeln("### Financial Trends:");
    trendBuffer.writeln(
      "- Total Expenses: ₹${totalExpense.toStringAsFixed(0)} | Income: ₹${totalIncome.toStringAsFixed(0)}",
    );
    if (monthlyTrend.isNotEmpty) {
      trendBuffer.writeln("- Monthly Trend:");
      for (final m in monthlyTrend) {
        final exp = (m['total_expense'] as num?)?.toDouble() ?? 0.0;
        final inc = (m['total_income'] as num?)?.toDouble() ?? 0.0;
        trendBuffer.writeln(
          "  * ${m['month']}: Spent ₹${exp.toStringAsFixed(0)} | Received ₹${inc.toStringAsFixed(0)}",
        );
      }
    }

    // 5. Determine if user asked to "read everything"
    final lowerQuery = userMessage.toLowerCase();
    final readEverythingKeywords = {
      'read everything',
      'show everything',
      'list everything',
      'all transactions',
      'every transaction',
      'show all',
      'read all',
      'list all',
      'full history',
      'complete history',
      'everything',
    };
    final readEverything = readEverythingKeywords.any(
      (keyword) => lowerQuery.contains(keyword),
    );

    final contextBuffer = StringBuffer();
    contextBuffer.writeln(trendBuffer.toString());

    // 6. Category totals (compact format from SQL)
    contextBuffer.writeln("\n### Category Totals:");
    for (final row in categorySummary) {
      final cat = row['category'] ?? 'Other';
      final exp = (row['total_expense'] as num?)?.toDouble() ?? 0.0;
      final inc = (row['total_income'] as num?)?.toDouble() ?? 0.0;
      final count = row['tx_count'] ?? 0;
      contextBuffer.writeln(
        "- $cat: Spent ₹${exp.toStringAsFixed(0)} | Received ₹${inc.toStringAsFixed(0)} ($count tx)",
      );
    }

    int tokenEstimate = _estimateTokens(contextBuffer.toString());

    if (readEverything) {
      // For "read everything", fetch recent transactions
      final allTransactions = await db.getTransactions(limit: 20);
      contextBuffer.writeln("\n### Recent Transactions (last 20):");
      for (final tx in allTransactions) {
        final date = tx['date'] ?? 'N/A';
        final amount = tx['amount'] ?? '0';
        final desc = tx['description'] ?? '';
        final category = tx['category'] ?? 'Other';
        final type = tx['type'] ?? 'expense';
        final line = "  * [$date] $type: ₹$amount for \"$desc\" in $category";
        contextBuffer.writeln(line);
        tokenEstimate += _estimateTokens(line);
        if (tokenEstimate > _maxTransactionTokens) break;
      }
    } else {
      // 7. Semantic search via TurboVec with token limit
      final List<Map<String, dynamic>> searchResults;
      final isGeneralQuery =
          userMessage.trim().length < 5 ||
          userMessage.toLowerCase().contains('hello') ||
          userMessage.toLowerCase().contains('hi');

      if (!isGeneralQuery) {
        searchResults = await TurboVecService().searchTransactions(
          userMessage,
          limit: dynamicRagLimit,
        );
      } else {
        final recent = await db.getTransactions(limit: 5);
        searchResults = recent
            .map(
              (tx) => {
                'metadata': tx,
                'score': 1.0,
              },
            )
            .toList();
      }

      contextBuffer.writeln("\n### Relevant Transactions:");
      if (searchResults.isNotEmpty) {
        for (final result in searchResults) {
          final tx = result['metadata'] as Map<String, dynamic>?;
          if (tx == null) continue;
          final date = tx['date'] ?? 'N/A';
          final amount = tx['amount'] ?? '0';
          final desc = tx['description'] ?? '';
          final category = tx['category'] ?? 'Other';
          final type = tx['type'] ?? 'expense';
          final score = result['score'] as double?;
          final scoreStr = score != null
              ? " (${(score * 100).toStringAsFixed(0)}%)"
              : "";
          final line =
              "  * [$date] $type: ₹$amount for \"$desc\" in $category$scoreStr";
          contextBuffer.writeln(line);
          tokenEstimate += _estimateTokens(line);
          if (tokenEstimate > _maxTransactionTokens) break;
        }
      } else {
        contextBuffer.writeln("  No matching transactions found.");
      }
    }

    return contextBuffer.toString();
  }

  /// Public wrapper for the orchestrator's graceful degradation.
  /// Exposes the transaction context builder for external callers.
  Future<String> buildTransactionContext(String userMessage) =>
      _buildOrganizedTransactionContext(userMessage);

  /// Combines all data tables from the SQLite local database into a structured markdown prompt context, along with user profile
  Future<Map<String, String>> _buildFullDatabaseContext(
    String userId,
    String userMessage,
  ) async {
    final buffer = StringBuffer();
    final profileBuffer = StringBuffer();

    // Fetch user profile details from SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final firstName = prefs.getString('user_first_name') ?? '';
      final lastName = prefs.getString('user_last_name') ?? '';
      final fullName = '$firstName $lastName'.trim();
      final occupation = prefs.getString('user_occupation') ?? 'Not specified';
      final annualIncome =
          prefs.getString('user_annual_income') ?? 'Not specified';
      final adults = prefs.getInt('family_adults') ?? 1;
      final children = prefs.getInt('family_children') ?? 0;
      final hasBusiness = prefs.getBool('has_business') ?? false;
      final businessName = prefs.getString('business_name') ?? '';
      final businessType = prefs.getString('business_type') ?? '';
      final businessLocation = prefs.getString('business_location') ?? '';
      final businessDescription = prefs.getString('business_description') ?? '';
      final userLocation =
          prefs.getString('user_location') ?? 'Bengaluru, Karnataka';

      String preferredLanguage = 'English';
      try {
        final langCode = prefs.getString('language_code') ?? 'en';
        if (langCode == 'en') {
          preferredLanguage = 'English';
        } else if (langCode == 'hi') {
          preferredLanguage = 'Hindi';
        } else if (langCode == 'te') {
          preferredLanguage = 'Telugu';
        } else if (langCode == 'ta') {
          preferredLanguage = 'Tamil';
        } else if (langCode == 'kn') {
          preferredLanguage = 'Kannada';
        }
      } catch (e) {
        debugPrint('[LocalAI] Error reading language preference: $e');
      }

      if (fullName.isNotEmpty) profileBuffer.writeln("- Name: $fullName");
      profileBuffer.writeln("- Occupation: $occupation");
      profileBuffer.writeln("- Annual Income: ₹$annualIncome");
      profileBuffer.writeln("- Preferred Language: $preferredLanguage");
      profileBuffer.writeln(
        "- Family Details: $adults Adults, $children Children",
      );
      profileBuffer.writeln("- Current Location: $userLocation");

      // Local prices removed — injected only on commodity queries via tool call

      if (hasBusiness) {
        profileBuffer.writeln("- Business/Enterprise Profile:");
        if (businessName.isNotEmpty) {
          profileBuffer.writeln("  * Name: $businessName");
        }
        if (businessType.isNotEmpty) {
          profileBuffer.writeln("  * Sector/Type: $businessType");
        }
        if (businessLocation.isNotEmpty) {
          profileBuffer.writeln("  * Location: $businessLocation");
        }
        if (businessDescription.isNotEmpty) {
          profileBuffer.writeln("  * Stage/Description: $businessDescription");
        }
      }
    } catch (e) {
      debugPrint('[LocalAIService] Error reading user profile details: $e');
    }

    // Organized transactions, budgets, and goals removed - provided by DataService.getAiContext()

    // 4. Fetch scheduled payments
    try {
      final scheduled = await DatabaseHelper().getScheduledPayments();
      if (scheduled.isNotEmpty) {
        buffer.writeln("\n### Scheduled Recurring Payments & Bills:");
        for (final sp in scheduled) {
          final name = sp['name'] ?? 'Bill';
          final amount = sp['amount'] ?? 0.0;
          final category = sp['category'] ?? 'Bills';
          final dueDate = sp['due_date'] ?? 'N/A';
          final freq = sp['frequency'] ?? 'monthly';
          final active = (sp['is_active'] ?? 1) == 1 ? 'Active' : 'Paused';
          final auto = (sp['is_autopay'] ?? 0) == 1
              ? 'Autopay Enabled'
              : 'Manual Pay';
          buffer.writeln(
            "- $name ($category): ₹$amount due on $dueDate ($freq, $active, $auto)",
          );
        }
      } else {
        buffer.writeln(
          "\n### Scheduled Recurring Payments & Bills:\nNo scheduled payments configured.",
        );
      }
    } catch (e) {
      debugPrint('[LocalAIService] Error reading scheduled payments: $e');
    }

    // 5. Fetch user streak
    try {
      final streak = await DatabaseHelper().getStreak();
      if (streak != null) {
        buffer.writeln("\n### User Daily Engagement Streak:");
        buffer.writeln("- Current Streak: ${streak['current_streak']} days");
        buffer.writeln("- Longest Streak: ${streak['longest_streak']} days");
        buffer.writeln(
          "- Total Days Active: ${streak['total_days_active']} days",
        );
        buffer.writeln(
          "- Last Active Date: ${streak['last_activity_date'] ?? 'N/A'}",
        );
      }
    } catch (e) {
      debugPrint('[LocalAIService] Error reading streak: $e');
    }

    return {
      'rag': buffer.toString(),
      'profile': profileBuffer.toString(),
    };
  }

  String _safeSubstring(String str, int start, [int? end]) {
    if (start < 0) start = 0;
    if (start > str.length) return "";
    if (end != null) {
      if (end < start) return "";
      if (end > str.length) end = str.length;
      return str.substring(start, end);
    }
    return str.substring(start);
  }

  /// Simple token estimation (approximate: 1 token ≈ 4 characters)
  int _estimateTokens(String text) {
    return (text.length / 4).ceil();
  }

  String _cleanResponse(String responseText) {
    final answerStart = responseText.indexOf('<answer>');
    final answerEnd = responseText.indexOf('</answer>');
    String clean;
    if (answerStart != -1) {
      if (answerEnd != -1) {
        clean = _safeSubstring(responseText, answerStart + 8, answerEnd);
      } else {
        clean = _safeSubstring(responseText, answerStart + 8);
      }
    } else {
      int thinkingEnd = responseText.indexOf('</thinking>');
      int closeTagLength = 11;
      if (thinkingEnd == -1) {
        thinkingEnd = responseText.indexOf('</think>');
        if (thinkingEnd != -1) {
          closeTagLength = 8;
        } else {
          thinkingEnd = responseText.indexOf('</thought>');
          if (thinkingEnd != -1) {
            closeTagLength = 10;
          }
        }
      }

      if (thinkingEnd != -1) {
        clean = _safeSubstring(responseText, thinkingEnd + closeTagLength);
      } else {
        int thinkingStart = responseText.indexOf('<thinking>');
        if (thinkingStart == -1) {
          thinkingStart = responseText.indexOf('<think>');
          if (thinkingStart == -1) {
            thinkingStart = responseText.indexOf('<thought>');
          }
        }
        if (thinkingStart != -1) {
          clean = _safeSubstring(responseText, 0, thinkingStart);
        } else {
          clean = responseText;
        }
      }
    }

    clean = clean.replaceAll(RegExp(r'<[^>]+>'), '');
    clean = clean.replaceAll(RegExp(r'\{"tool_call".*?\}\}', dotAll: true), '');
    clean = clean.replaceAll(
      RegExp(r'\{\s*"tool_call".*?\}\s*\}', dotAll: true),
      '',
    );
    // Strip new-format TOOL_CALL lines so they never appear in the visible bubble.
    clean = clean.replaceAll(
      RegExp(r'TOOL_CALL:\s*\{.*\}\s*$', multiLine: true),
      '',
    );
    return _sanitizeNumericalHallucinations(clean.trim());
  }

  /// Sanitizes AI response strings to eliminate malformed comma placement hallucinations (e.g. 10,00 -> 1,000)
  String _sanitizeNumericalHallucinations(String text) {
    if (text.isEmpty) return text;

    // Fix malformed 2-digit trailing comma patterns like 10,00 -> 1,000 or 50,00 -> 5,000
    var sanitized = text.replaceAllMapped(RegExp(r'\b(\d{1,3}),(\d{2})\b'), (
      match,
    ) {
      final digits = '${match[1]}${match[2]}0';
      final val = int.tryParse(digits);
      if (val != null) {
        return NumberFormat.currency(
          locale: 'en_IN',
          symbol: '',
          decimalDigits: 0,
        ).format(val).trim();
      }
      return match[0]!;
    });

    // Fix misplaced comma before single digits like 1,0 -> 100
    sanitized = sanitized.replaceAllMapped(RegExp(r'\b(\d{1,3}),(\d{1})\b'), (
      match,
    ) {
      final digits = '${match[1]}${match[2]}00';
      final val = int.tryParse(digits);
      if (val != null) {
        return NumberFormat.currency(
          locale: 'en_IN',
          symbol: '',
          decimalDigits: 0,
        ).format(val).trim();
      }
      return match[0]!;
    });

    return sanitized;
  }

  bool _isCasualGreeting(String msg) {
    final lower = msg.trim().toLowerCase();
    return [
      'hi',
      'hello',
      'hey',
      'hola',
      'yo',
      'sup',
      'namaste',
      'hii',
      'hiii',
    ].contains(lower);
  }
}

final localAIService = LocalAIService();
