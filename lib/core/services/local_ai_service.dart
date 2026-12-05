import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_agent_service.dart';
import 'data_service.dart';
import 'database_helper.dart';
import 'turbovec_service.dart';
import 'local_tools_service.dart';
import 'smallm_companion_engine.dart';
import 'transaction_categorizer.dart';

/// Configuration for a local AI model.
class LocalModel {
  final String id;
  final String name;
  final String filename;
  final String url;
  final int sizeBytes;
  final String description;
  final int minRamMb;
  final int minStorageMb;

  const LocalModel({
    required this.id,
    required this.name,
    required this.filename,
    required this.url,
    required this.sizeBytes,
    required this.description,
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
    if (_decodeStopwatch.elapsedMilliseconds > 0) {
      tps = (outputTokens * 1000.0) / _decodeStopwatch.elapsedMilliseconds;
    }
  }
  
  double get prefillTimeMs => _prefillStopwatch.elapsedMilliseconds.toDouble();
  double get decodeTimeMs => _decodeStopwatch.elapsedMilliseconds.toDouble();
  double get totalTimeMs => prefillTimeMs + decodeTimeMs;
  
  void log() {
    debugPrint('[Performance] Model: $modelId | Backend: $backend');
    debugPrint('[Performance] Prompt: $promptTokens tokens | Output: $outputTokens tokens');
    debugPrint('[Performance] Prefill: ${prefillTimeMs.toStringAsFixed(0)}ms | Decode: ${decodeTimeMs.toStringAsFixed(0)}ms | Total: ${totalTimeMs.toStringAsFixed(0)}ms');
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
  
  String? getSystemPrompt(String financialProfile, {bool isDetailRequest = false}) {
    if (_systemPrompt == null || 
        _lastSystemPromptTime == null ||
        DateTime.now().difference(_lastSystemPromptTime!) > _systemPromptCacheDuration ||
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
        DateTime.now().difference(_lastDatabaseContextTime!) > _databaseContextCacheDuration) {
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
  LocalAIService._internal();
  static final LocalAIService _instance = LocalAIService._internal();
  factory LocalAIService() => _instance;

  static const _channel = MethodChannel('com.vitt/aicore');
  static const _streamChannel = EventChannel('com.vitt/aicore_stream');
  static const _hardwareChannel = MethodChannel('com.vitt/hardware_profile');
  static const _downloadChannel = MethodChannel('com.vitt/model_download');
  static const _downloadEventChannel = EventChannel('com.vitt/download_progress');
  
  Stream<Map<dynamic, dynamic>> get _downloadProgressStream => 
      _downloadEventChannel.receiveBroadcastStream().cast<Map<dynamic, dynamic>>();

  static const String _prefSelectedModel = 'selected_local_model_id';
  
  // Prompt cache for system prompt and database context
  final _PromptCache _promptCache = _PromptCache();

  final List<LocalModel> supportedModels = [
    const LocalModel(
      id: 'gemma_4_e2b',
      name: 'Standard Assistant (Recommended)',
      filename: 'gemma-4-E2B-it.litertlm',
      url: 'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/gemma-4-E2B-it.litertlm',
      sizeBytes: 2588147712,
      description: 'Balanced speed & detail. Works reliably on most smartphones (6GB+ RAM).',
      minRamMb: 5500,
      minStorageMb: 4000,
    ),
    const LocalModel(
      id: 'qwen3_4b',
      name: 'Advanced Assistant',
      filename: 'qwen3-4b-instruct.litertlm',
      url: 'https://huggingface.co/litert-community/qwen3-4b-instruct-litert-lm/resolve/main/qwen3-4b-instruct.litertlm',
      sizeBytes: 2791728640,
      description: 'Deep financial reasoning & complex analysis. Recommended for high-performance phones (8GB+ RAM).',
      minRamMb: 7500,
      minStorageMb: 6000,
    ),
    const LocalModel(
      id: 'smollm2_360m',
      name: 'Compact Assistant',
      filename: 'smollm2-360m-instruct.litertlm',
      url: 'https://huggingface.co/litert-community/SmolLM2-360M-Instruct-litert-lm/resolve/main/SmolLM2-360M-Instruct.litertlm',
      sizeBytes: 362807296,
      description: 'Ultra-lightweight & fast. Uses minimal storage and battery. Great for everyday queries.',
      minRamMb: 2500,
      minStorageMb: 500,
    ),
  ];

  LocalModel get selectedModel {
    final id = _selectedModelId;
    return supportedModels.firstWhere((m) => m.id == id, orElse: () => supportedModels.first);
  }

  String? _selectedModelId;
  bool _initialized = false;
  bool _isModelLoaded = false;
  Future<bool>? _initFuture;
  
  bool get isModelLoaded => _isModelLoaded;

  /// Hardware profile from Android NNAPI/OpenGL probe. Cached on Kotlin side.
  Future<Map<String, dynamic>> getHardwareProfile() async {
    try {
      final result = await _hardwareChannel.invokeMethod<Map<dynamic, dynamic>>('getHardwareProfile');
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

  // Token speed settings
  double? _evaluatedTps;
  double get evaluatedTps => _evaluatedTps ?? 12.0; // default to 12.0 TPS if not evaluated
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
  // Structured budget: System(150) + SQL(150) + RAG(300) + History(400) + Query(100) = 1100
  static const int _maxTransactionTokens = 300;  // RAG semantic results
  static const int _maxHistoryTokens = 400;       // Sliding window history
  static const int maxSqlSummaryTokens = 150;    // SQL aggregate context
  static const int maxSystemPromptTokens = 150;  // Fixed system prompt

  // === Adaptive Model Switching: TPS hysteresis ===
  final List<double> _tpsHistory = [];
  static const int _tpsWindowSize = 3;
  static const double _tpsSwitchThreshold = 6.0;
  bool _modelSwitchSuggested = false;

  void recordTps(double currentTps) {
    _tpsHistory.add(currentTps);
    if (_tpsHistory.length > _tpsWindowSize) _tpsHistory.removeAt(0);
  }

  double get rollingAverageTps =>
    _tpsHistory.isEmpty ? 12.0 : _tpsHistory.reduce((a, b) => a + b) / _tpsHistory.length;

  /// Check if model switch should be suggested based on rolling TPS
  bool get shouldSuggestModelSwitch => !_modelSwitchSuggested && rollingAverageTps < _tpsSwitchThreshold;

  void markSwitchSuggested() => _modelSwitchSuggested = true;
  void resetSwitchSuggestion() => _modelSwitchSuggested = false;


  // Internal stream for aggregating responses
  Stream<Map<dynamic, dynamic>> get _responseStream => _streamChannel.receiveBroadcastStream().cast<Map<dynamic, dynamic>>();

  /// Load persisted model selection
  Future<void> loadPersistedSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _selectedModelId = prefs.getString(_prefSelectedModel);
  }

  /// Change the selected model and persist it
  Future<void> selectModel(String modelId) async {
    if (!supportedModels.any((m) => m.id == modelId)) return;
    _selectedModelId = modelId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSelectedModel, modelId);
    _isModelLoaded = false; // Need to re-init
    _initFuture = null; // Clear pending init future so initialize() actually runs
    resetSwitchSuggestion(); // Reset hysteresis on manual switch
  }

  /// Seed the native LiteRT conversation with historical messages for KV cache reuse
  Future<bool> resetNativeConversation(List<Map<String, String>> messages) async {
    try {
      final result = await _channel.invokeMethod<bool>('resetConversation', {
        'messages': messages,
      });
      debugPrint('[LocalAIService] resetNativeConversation: seeded ${messages.length} messages');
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
      if (await modelFile.exists() && await modelFile.length() >= targetModel.sizeBytes * 0.9) {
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
    _runNativeDownload(controller, modelId: modelId);
    return controller.stream;
  }

  Future<void> _runNativeDownload(StreamController<double> controller, {String? modelId}) async {
    if (isDownloading) {
      controller.close();
      return;
    }
    isDownloading = true;
    downloadProgress = 0.0;
    downloadError = null;

    final targetModel = modelId != null
        ? supportedModels.firstWhere((m) => m.id == modelId)
        : selectedModel;

    try {
      final supportDir = await getApplicationSupportDirectory();
      final llmDir = Directory('${supportDir.path}/llm');
      if (!await llmDir.exists()) {
        await llmDir.create(recursive: true);
      }

      final destinationFile = File('${llmDir.path}/${targetModel.filename}');
      if (await destinationFile.exists()) {
        final len = await destinationFile.length();
        if (len >= targetModel.sizeBytes * 0.9) {
          isDownloading = false;
          downloadProgress = 1.0;
          controller.add(1.0);
          controller.close();
          return;
        }
      }

      // Resolve the actual download URL (handle HuggingFace redirects)
      const String hfToken = '';
      String resolvedUrl = targetModel.url;
      
      if (hfToken.isNotEmpty) {
        try {
          final headResponse = await http.head(
            Uri.parse(targetModel.url),
            headers: {'Authorization': 'Bearer $hfToken'},
          ).timeout(const Duration(seconds: 10));
          
          if (headResponse.statusCode == 301 || headResponse.statusCode == 302 || headResponse.statusCode == 307) {
            final redirectUrl = headResponse.headers['location'];
            if (redirectUrl != null) {
              resolvedUrl = redirectUrl;
            }
          }
        } catch (e) {
          debugPrint('[LocalAIService] URL resolution failed, using original: $e');
        }
      }

      debugPrint('[LocalAIService] Starting native download for ${targetModel.name}...');
      debugPrint('[LocalAIService] Download URL: $resolvedUrl');

      // Start native foreground service download
      await _downloadChannel.invokeMethod('startDownload', {
        'url': resolvedUrl,
        'filename': targetModel.filename,
        'size': targetModel.sizeBytes,
      });

      // Listen for download progress broadcasts
      await for (final event in _downloadProgressStream) {
        final progress = event['progress'] as double?;
        final filename = event['filename'] as String?;
        
        if (filename == targetModel.filename && progress != null) {
          downloadProgress = progress;
          controller.add(progress);
          
          if (progress >= 1.0) {
            break;
          }
        }
      }

      isDownloading = false;
      downloadProgress = 1.0;
      controller.add(1.0);
      controller.close();

      // Reload and test the model
      await initialize(forceReinit: true);
      await evaluateTokenGenerationSpeed();
    } catch (e) {
      isDownloading = false;
      downloadError = e.toString();
      debugPrint('[LocalAIService] Native download failed: $e');
      controller.addError(e);
      controller.close();
    }
  }

  /// Delete the local model file to free up space
  Future<bool> deleteModel({String? modelId}) async {
    try {
      final targetModel = modelId != null 
          ? supportedModels.firstWhere((m) => m.id == modelId)
          : selectedModel;

      final supportDir = await getApplicationSupportDirectory();
      final modelFile = File('${supportDir.path}/llm/${targetModel.filename}');
      if (await modelFile.exists()) {
        await modelFile.delete();
        if (targetModel.id == selectedModel.id) {
          _isModelLoaded = false;
          _evaluatedTps = null;
          _evaluatedSpeedText = null;
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to delete model file: $e');
      return false;
    }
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

    try {
      final supportDir = await getApplicationSupportDirectory();
      final modelFile = File('${supportDir.path}/llm/${targetModel.filename}');
      if (await modelFile.exists()) {
        final len = await modelFile.length();
        if (len < targetModel.sizeBytes * 0.8) {
          debugPrint('[LocalAIService] Incomplete model file detected ($len bytes). Deleting...');
          await modelFile.delete();
        }
      }
    } catch (e) {
      debugPrint('[LocalAIService] Error checking/deleting corrupt model file: $e');
    }

    if (_initialized && _isModelLoaded && !forceReinit) return true;

    if (_initFuture != null && !forceReinit) {
      debugPrint('[LocalAIService] Initialization already in progress, awaiting existing future...');
      return _initFuture!;
    }

    final completer = Completer<bool>();
    _initFuture = completer.future;

    try {
      _initialized = true;
      // Query hardware probe for optimal backend (cached on Kotlin side)
      var effectiveBackend = preferredBackend;
      if (preferredBackend.toUpperCase() == 'GPU') {
        try {
          final profile = await getHardwareProfile();
          effectiveBackend = profile['optimalLlmBackend'] as String? ?? 'GPU';
          debugPrint('[LocalAIService] Hardware probe selected backend: $effectiveBackend');
        } catch (e) {
          debugPrint('[LocalAIService] Hardware probe failed, using default: $e');
        }
      }

      debugPrint('[LocalAIService] Requesting MainActivity to ensure ${targetModel.name} is loaded on $effectiveBackend backend...');
      final targetMaxTokens = maxTokens ?? dynamicMaxTokens;
      final targetTemp = temperature ?? dynamicTemperature;
      
      var loaded = false;
      try {
        loaded = await _channel.invokeMethod<bool>('setModel', {
          'filename': targetModel.filename,
          'preferredBackend': effectiveBackend,
          'maxTokens': targetMaxTokens,
          'temperature': targetTemp,
          'topK': topK,
        }).timeout(const Duration(seconds: 30)) ?? false;
      } catch (e) {
        debugPrint('[LocalAIService] setModel timed out or failed on $effectiveBackend backend: $e');
        loaded = false;
      }
      
      // Fallback chain: NPU -> GPU -> CPU
      if (!loaded && effectiveBackend.toUpperCase() == 'NPU') {
        debugPrint('[LocalAIService] Failed to load model on NPU backend. Retrying with GPU backend...');
        try {
          loaded = await _channel.invokeMethod<bool>('setModel', {
            'filename': targetModel.filename,
            'preferredBackend': 'GPU',
            'maxTokens': targetMaxTokens,
            'temperature': targetTemp,
            'topK': topK,
          }).timeout(const Duration(seconds: 30)) ?? false;
          effectiveBackend = 'GPU';
        } catch (e) {
          debugPrint('[LocalAIService] setModel timed out or failed on GPU fallback: $e');
          loaded = false;
        }
      }

      if (!loaded && effectiveBackend.toUpperCase() == 'GPU') {
        debugPrint('[LocalAIService] Failed to load model on GPU backend. Retrying with CPU backend fallback...');
        try {
          loaded = await _channel.invokeMethod<bool>('setModel', {
            'filename': targetModel.filename,
            'preferredBackend': 'CPU',
            'maxTokens': targetMaxTokens,
            'temperature': targetTemp,
            'topK': topK,
          }).timeout(const Duration(seconds: 30)) ?? false;
          effectiveBackend = 'CPU';
        } catch (e) {
          debugPrint('[LocalAIService] setModel timed out or failed on CPU backend fallback: $e');
          loaded = false;
        }
      }
      
      _isModelLoaded = loaded;
      debugPrint('[LocalAIService] Model loaded status: $loaded');
      
      if (loaded && _evaluatedTps == null) {
        unawaited(evaluateTokenGenerationSpeed());
      }
      
      completer.complete(loaded);
      return loaded;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to initialize local AI model: $e');
      _isModelLoaded = false;
      completer.complete(false);
      return false;
    } finally {
      _initFuture = null;
    }
  }

  /// Evaluates token generation speed (TPS) on device using a quick diagnostic prompt
  Future<double> evaluateTokenGenerationSpeed() async {
    if (!_isModelLoaded) return 0.0;
    
    debugPrint('[LocalAIService] Starting token generation speed diagnostic...');
    final stopwatch = Stopwatch()..start();
    int charCount = 0;
    
    try {
      const testPrompt = "Count: 1, 2, 3.";
      await _generateResponse(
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
        _evaluatedSpeedText = "${tps.toStringAsFixed(1)} tokens/sec (Fast)";
      } else if (tps > 5) {
        _evaluatedSpeedText = "${tps.toStringAsFixed(1)} tokens/sec (Moderate)";
      } else {
        _evaluatedSpeedText = "${tps.toStringAsFixed(1)} tokens/sec (Slow)";
      }
      
      debugPrint('[LocalAIService] Performance test: generated $charCount chars (~$tokenCount tokens) in $seconds sec -> $_evaluatedSpeedText');
      return tps;
    } catch (e) {
      debugPrint('[LocalAIService] Failed to evaluate token generation speed: $e');
      _evaluatedTps = -1.0;
      _evaluatedSpeedText = "Unknown speed (error)";
      return 0.0;
    }
  }

  /// Get list of available models downloaded on device.
  Future<List<String>> getAvailableModels() async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod<List<dynamic>>('getAvailableModels');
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
      final success = await _channel.invokeMethod<bool>('setModel', {
        'filename': filename,
        'preferredBackend': preferredBackend,
        'maxTokens': maxTokens,
        'temperature': temperature,
        'topK': topK,
      }) ?? false;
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
    // Double Engine: Try to initialize heavy model, fall back to Smallm Standard Engine on failure
    if (!_isModelLoaded) {
      await initialize(); // Attempt — but don't block if heavy model absent
      if (!_isModelLoaded) {
        debugPrint('[LocalAIService] Heavy model not loaded — routing to Smallm Standard Engine');
        return await _runSmallmStandardEngine(
          message,
          conversationHistory: conversationHistory,
          userContext: userContext,
          userId: userId,
          onProgress: onProgress,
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
        final reply = "Hey! 👋 I'm your on-device financial advisor. Ask me about your spending, budgets, savings, or investments.";
        if (onProgress != null) {
          onProgress(reply, thinking: null, isFinal: true);
        }
        return AgentResponse(
          response: reply,
          actionTaken: false,
          inferenceMode: 'local_fast'
        );
      }

      final lowerQuery = message.toLowerCase().trim();

      // Fetch the full database context (transactions, budgets, goals, scheduled bills, streaks, family groups, and user profile)
      final fullDatabaseContextMap = await _buildFullDatabaseContext(userId, message);

      String ragContext = fullDatabaseContextMap['rag'] ?? '';
      final profileContext = fullDatabaseContextMap['profile'] ?? '';
      if (profileContext.isNotEmpty) {
        financialProfile = "$financialProfile\n\n=== USER PROFILE DETAILS ===\n$profileContext";
      }

      if (userContext != null && userContext.containsKey('chat_history_rag')) {
        final chatHistoryRag = userContext['chat_history_rag']?.toString() ?? "";
        if (chatHistoryRag.isNotEmpty) {
          ragContext = "$ragContext\n\n=== RELEVANT PAST CHAT HISTORY ===\n$chatHistoryRag\n=================================";
        }
      }

      final isDetailRequest = lowerQuery.contains('everything') || 
                              lowerQuery.contains('all') || 
                              lowerQuery.contains('list') || 
                              lowerQuery.contains('history') ||
                              lowerQuery.contains('show') ||
                              lowerQuery.contains('read');

      final systemPrompt = _buildSystemPrompt(financialProfile, isDetailRequest: isDetailRequest);
      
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
          debugPrint('[LocalAIService] KV cache seed failed, falling back to history-in-prompt');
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
        inferenceMode: 'local_device'
      );
    } catch (e) {
      debugPrint('[LocalAIService] Chat error: $e');
      return AgentResponse(
        response: "I encountered an error during on-device analysis: ${e.toString()}",
        actionTaken: false,
        inferenceMode: 'local_error'
      );
    }
  }

  /// Smallm Standard Engine — Fully functional AI Companion without LLM model files.
  /// Uses deterministic intent parsing, ReAct financial calculators, SQLite analytics, and RAG context.
  Future<AgentResponse> _runSmallmStandardEngine(
    String message, {
    List<Map<String, dynamic>>? conversationHistory,
    Map<String, dynamic>? userContext,
    required String userId,
    void Function(String answer, {String? thinking, bool isFinal})? onProgress,
  }) async {
    return await smallmCompanionEngine.processQuery(
      message,
      conversationHistory: conversationHistory,
      userContext: userContext,
      userId: userId,
      onProgress: onProgress,
    );
  }

  /// AI Core based structured transaction data extraction from raw text (OCR / PDFs)

  Future<List<Map<String, dynamic>>> extractTransactionsWithAICore(String rawText) async {
    if (!_isModelLoaded) {
      await initialize();
    }
    if (!_isModelLoaded) {
      // Model not loaded, run fallback immediately
      return _fallbackExtractTransactions(rawText);
    }

    try {
      final truncatedText = rawText.length > 3000 ? rawText.substring(0, 3000) : rawText;
      final prompt = """Extract transactions from text as JSON array: [{"date":"YYYY-MM-DD","description":"","amount":0.0,"type":"expense|income","category":""}]
Text:\n$truncatedText""";

      final jsonResponse = await _generateResponse(prompt);
      
      // Extract the JSON array block safely
      String jsonText = jsonResponse.trim();
      int startIdx = jsonText.indexOf('[');
      int endIdx = jsonText.lastIndexOf(']');
      if (startIdx != -1 && endIdx != -1 && endIdx > startIdx) {
        jsonText = jsonText.substring(startIdx, endIdx + 1);
      } else {
        jsonText = jsonText.replaceAll('```json', '').replaceAll('```', '').trim();
      }

      final List<dynamic> list = jsonDecode(jsonText);
      return list.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      debugPrint('[LocalAIService] AI Core extraction failed, using robust fallback: $e');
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
      if (lower.contains('tax') || lower.contains('invoice') || lower.contains('bill') ||
          lower.contains('receipt') || lower.contains('grand total') || lower.contains('subtotal') ||
          lower.contains('welcome') || lower.contains('payment successful')) {
        continue;
      }
      // Check if line is purely row numbers, time or status bar noise (e.g., 06=, 05, 10==13 am, 10:13 AM, 5G, 100%)
      if (RegExp(r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$', caseSensitive: false).hasMatch(cleaned) ||
          RegExp(r'^\s*\d{1,2}\s*[:=.\-_]{1,3}\s*\d{2}(?:\s*[:=.\-_]{1,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\s*$', caseSensitive: false).hasMatch(lower) ||
          RegExp(r'^\s*(?:am|pm|hrs|\d{1,3}%|5g|4g|3g|lte|volte|wifi)\s*$', caseSensitive: false).hasMatch(lower)) {
        continue;
      }
      final cleanMerchant = TransactionCategorizer.extractCleanMerchant(cleaned);
      if (cleanMerchant != 'Transaction' && cleanMerchant.isNotEmpty && TransactionCategorizer.isValidDescription(cleanMerchant)) {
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
      caseSensitive: false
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
    if (lowerText.contains('uber') || lowerText.contains('ola') || lowerText.contains('metro') || lowerText.contains('ride') || lowerText.contains('cab')) {
      category = 'Transport';
    } else if (lowerText.contains('restaurant') || lowerText.contains('swiggy') || lowerText.contains('zomato') || lowerText.contains('cafe') || lowerText.contains('food') || lowerText.contains('dining') || lowerText.contains('starbucks')) {
      category = 'Food & Dining';
    } else if (lowerText.contains('dmart') || lowerText.contains('grocer') || lowerText.contains('supermarket') || lowerText.contains('spencer') || lowerText.contains('blinkit') || lowerText.contains('instamart')) {
      category = 'Groceries';
    } else if (lowerText.contains('netflix') || lowerText.contains('spotify') || lowerText.contains('prime') || lowerText.contains('hotstar') || lowerText.contains('movie') || lowerText.contains('cinema')) {
      category = 'Entertainment';
    } else if (lowerText.contains('pharmacy') || lowerText.contains('apollo') || lowerText.contains('medical') || lowerText.contains('health') || lowerText.contains('doctor') || lowerText.contains('clinic')) {
      category = 'Healthcare';
    } else if (lowerText.contains('electricity') || lowerText.contains('water') || lowerText.contains('gas') || lowerText.contains('utility') || lowerText.contains('recharge') || lowerText.contains('bill')) {
      category = 'Utilities';
    }

    // 5. Extract Invoice Number / GSTIN
    String? gstin;
    String? invoiceNum;
    
    final gstMatch = RegExp(r'gstin\s*:?\s*([0-9a-z]{15})', caseSensitive: false).firstMatch(rawText);
    if (gstMatch != null) {
      gstin = gstMatch.group(1)?.toUpperCase();
    }
    
    final invMatch = RegExp(r'(invoice|bill|receipt)\s*no\.?\s*:?\s*(\S+)', caseSensitive: false).firstMatch(rawText);
    if (invMatch != null) {
      invoiceNum = invMatch.group(2);
    }

    String notes = 'Parsed offline via VITT OCR.';
    if (gstin != null) notes += ' GSTIN: $gstin.';
    if (invoiceNum != null) notes += ' Invoice No: $invoiceNum.';

    return [{
      'date': dateStr,
      'description': vendor,
      'amount': amount,
      'type': 'expense',
      'category': category,
      'notes': notes,
    }];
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
        thinking = _safeSubstring(accumulated, thinkingStart + tagLength, thinkingEnd).trim();
      } else {
        thinking = _safeSubstring(accumulated, thinkingStart + tagLength).trim();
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
        answer = _safeSubstring(accumulated, thinkingEnd + closeTagLength).trim();
      } else if (thinkingStart == -1) {
        answer = accumulated.trim();
      } else {
        answer = "";
      }
    }

    answer = answer.replaceAll(RegExp(r'<[^>]*>?'), '');
    answer = answer.replaceAll(RegExp(r'\{"tool_call".*?\}\}', dotAll: true), '');
    answer = answer.replaceAll(RegExp(r'\{\s*"tool_call".*?\}\s*\}', dotAll: true), '');

    if (answer.trim().startsWith('{') && (answer.contains('"tool_call"') || answer.contains('tool_call'))) {
      answer = "";
    }

    onProgress(answer, thinking: thinking.isNotEmpty ? thinking : null, isFinal: isFinal);
  }

  // ==================== PROMPT & UTILS ====================

  /// Public wrapper for generating LLM responses. Used by ReActAgentService.
  Future<String> generateResponse(String prompt, {void Function(String chunk)? onChunk, void Function(String phase)? onPhaseChange}) {
    return _generateResponse(prompt, onChunk: onChunk, onPhaseChange: onPhaseChange);
  }

  /// Public wrapper for model tags. Used by ReActAgentService.
  ModelTags getModelTags() => _getModelTags();

  /// Private helper to generate response, handling streaming aggregation internally for ReAct logic
  Future<String> _generateResponse(String prompt, {void Function(String chunk)? onChunk, void Function(String phase)? onPhaseChange}) {
    return _synchronized(() async {
      try {
        // Start performance tracking
        metrics.startPrefill();
        metrics.promptTokens = _estimateTokens(prompt);
        metrics.modelId = selectedModel.id;
        
        // Notify UI of prefill phase
        if (onPhaseChange != null) {
          onPhaseChange('prefill');
        }
        
        final result = await _channel.invokeMethod<String>('generateResponse', {
          'prompt': prompt,
          'stream': true,
          'maxTokens': dynamicMaxTokens,
          'temperature': dynamicTemperature,
          'topK': 40,
        });

        if (result != 'streaming_started') {
          if (onChunk != null && result != null) {
            onChunk(result);
          }
          metrics.endPrefill();
          metrics.outputTokens = _estimateTokens(result ?? '');
          metrics.startDecode();
          metrics.endDecode();
          metrics.log();
          return result ?? '';
        }

        final buffer = StringBuffer();
        final completer = Completer<String>();
        int charCount = 0;

        late StreamSubscription subscription;
        subscription = _responseStream.listen(
          (data) {
            final text = data['text'] as String? ?? '';
            final isDone = data['isDone'] as bool? ?? false;
            
            // First token received - switch from prefill to decode tracking
            if (charCount == 0 && text.isNotEmpty) {
              metrics.endPrefill();
              metrics.startDecode();
              // Notify UI of decode phase (first token received)
              if (onPhaseChange != null) {
                onPhaseChange('decode');
              }
            }
            
            if (text.isNotEmpty) {
              buffer.write(text);
              charCount += text.length;
              if (onChunk != null) {
                onChunk(text);
              }
            }

            if (isDone) {
              subscription.cancel();
              metrics.endDecode();
              metrics.outputTokens = (charCount / 4.0).ceil(); // Approximate tokens
              
              // Record TPS for adaptive model switching hysteresis
              final reportedTps = data['tps'] as double?;
              if (reportedTps != null && reportedTps > 0) {
                recordTps(reportedTps);
              } else if (metrics.tps != null && metrics.tps! > 0) {
                recordTps(metrics.tps!);
              }
              
              metrics.log();
              completer.complete(buffer.toString());
            }
          },
          onError: (e) {
            subscription.cancel();
            completer.completeError(e);
          },
          cancelOnError: true,
        );

        return completer.future;
      } catch (e) {
        debugPrint('[LocalAIService] _generateResponse error: $e');
        return "";
      }
    });
  }

  bool get isReasoningModel => true;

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

  String _buildSystemPrompt(String financialProfile, {bool isDetailRequest = false}) {
    // Check cache first
    final cachedPrompt = _promptCache.getSystemPrompt(financialProfile, isDetailRequest: isDetailRequest);
    if (cachedPrompt != null) {
      return cachedPrompt;
    }
    
    final prompt = """<system_instructions>
VITT AI: On-device financial advisor for India.
Rules: Answer using real data from context. Show arithmetic. Use ₹ Indian format. English only.
Structure: <thinking> brief reasoning </thinking> <answer> markdown response </answer>
Write tools: TOOL_CALL:{"tool":"<name>","args":{<json>}}
</system_instructions>

<user_financial_context>
$financialProfile
</user_financial_context>""";
    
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
        profileBuffer.writeln('- ${tx['date'] ?? ''} ${tx['description']}: ₹${tx['amount']}');
      }
    }
    return _buildSystemPrompt(profileBuffer.toString());
  }


  // ─── TOOL CALL PARSING ────────────────────────────────────────────────────

  AgentResponse? _parseToolCall(String rawResponse, String cleanAnswer) {
    final match = RegExp(
      r'TOOL_CALL:\s*(\{.+\})\s*$',
      multiLine: true,
    ).firstMatch(rawResponse.trim());
    if (match == null) return null;
    try {
      final j = jsonDecode(match.group(1)!) as Map<String, dynamic>;
      final tool = j['tool'] as String?;
      final args = j['args'] as Map<String, dynamic>?;
      if (tool == null || args == null) return null;
      const actionTools = {'add_transaction','create_budget','create_savings_goal','create_scheduled_payment'};
      const mathTools = {
        'calculate_sip','calculate_emi','calculate_compound_interest',
        'calculate_emergency_fund','calculate_savings_rate','calculate_fire_number',
        'calculate_debt_payoff','project_net_worth','calculate_tax_savings'
      };

      if (mathTools.contains(tool)) {
        debugPrint('[LocalAIService] Executing deterministic math tool for quantized model: $tool $args');
        final mathResult = LocalToolsService().executeMathToolSync(tool, args);
        final formattedMath = _formatMathOutput(tool, mathResult);
        return AgentResponse(
          response: cleanAnswer.isNotEmpty ? '$cleanAnswer\n\n$formattedMath' : formattedMath,
          actionTaken: true,
          needsConfirmation: false,
          actionType: tool,
          actionData: args,
          inferenceMode: 'local_device',
        );
      }

      if (!actionTools.contains(tool)) return null;
      debugPrint('[LocalAIService] TOOL_CALL: $tool $args');
      return AgentResponse(
        response: cleanAnswer.isNotEmpty ? cleanAnswer : _buildConfirmMessage(tool, args),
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
    final buffer = StringBuffer('🔢 **Deterministic Calculation Result (High Precision):**\n');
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
      case 'add_transaction':      return 'Record ₹${a['amount']} ${a['type'] ?? 'expense'} for "${a['description']}"?';
      case 'create_budget':        return 'Set ₹${a['amount']} ${a['period'] ?? 'monthly'} budget for ${a['category']}?';
      case 'create_savings_goal':  return 'Create goal "${a['name']}" targeting ₹${a['target_amount']}?';
      case 'create_scheduled_payment': return 'Schedule ${a['frequency'] ?? 'monthly'} ₹${a['amount']} for "${a['name']}"?';
      default: return 'Confirm below to save.';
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
    trendBuffer.writeln("- Total Expenses: ₹${totalExpense.toStringAsFixed(0)} | Income: ₹${totalIncome.toStringAsFixed(0)}");
    if (monthlyTrend.isNotEmpty) {
      trendBuffer.writeln("- Monthly Trend:");
      for (final m in monthlyTrend) {
        final exp = (m['total_expense'] as num?)?.toDouble() ?? 0.0;
        final inc = (m['total_income'] as num?)?.toDouble() ?? 0.0;
        trendBuffer.writeln("  * ${m['month']}: Spent ₹${exp.toStringAsFixed(0)} | Received ₹${inc.toStringAsFixed(0)}");
      }
    }

    // 5. Determine if user asked to "read everything"
    final lowerQuery = userMessage.toLowerCase();
    final readEverythingKeywords = {
      'read everything', 'show everything', 'list everything', 'all transactions',
      'every transaction', 'show all', 'read all', 'list all', 'full history',
      'complete history', 'everything'
    };
    final readEverything = readEverythingKeywords.any((keyword) => lowerQuery.contains(keyword));

    final contextBuffer = StringBuffer();
    contextBuffer.writeln(trendBuffer.toString());

    // 6. Category totals (compact format from SQL)
    contextBuffer.writeln("\n### Category Totals:");
    for (final row in categorySummary) {
      final cat = row['category'] ?? 'Other';
      final exp = (row['total_expense'] as num?)?.toDouble() ?? 0.0;
      final inc = (row['total_income'] as num?)?.toDouble() ?? 0.0;
      final count = row['tx_count'] ?? 0;
      contextBuffer.writeln("- $cat: Spent ₹${exp.toStringAsFixed(0)} | Received ₹${inc.toStringAsFixed(0)} ($count tx)");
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
      final isGeneralQuery = userMessage.trim().length < 5 ||
                            userMessage.toLowerCase().contains('hello') ||
                            userMessage.toLowerCase().contains('hi');

      if (!isGeneralQuery) {
        searchResults = await TurboVecService().searchTransactions(userMessage, limit: dynamicRagLimit);
      } else {
        final recent = await db.getTransactions(limit: 5);
        searchResults = recent.map((tx) => {
          'metadata': tx,
          'score': 1.0,
        }).toList();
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
          final scoreStr = score != null ? " (${(score * 100).toStringAsFixed(0)}%)" : "";
          final line = "  * [$date] $type: ₹$amount for \"$desc\" in $category$scoreStr";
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
  Future<Map<String, String>> _buildFullDatabaseContext(String userId, String userMessage) async {
    final buffer = StringBuffer();
    final profileBuffer = StringBuffer();

    // Fetch user profile details from SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final firstName = prefs.getString('user_first_name') ?? '';
      final lastName = prefs.getString('user_last_name') ?? '';
      final fullName = '$firstName $lastName'.trim();
      final occupation = prefs.getString('user_occupation') ?? 'Not specified';
      final annualIncome = prefs.getString('user_annual_income') ?? 'Not specified';
      final adults = prefs.getInt('family_adults') ?? 1;
      final children = prefs.getInt('family_children') ?? 0;
      final hasBusiness = prefs.getBool('has_business') ?? false;
      final businessName = prefs.getString('business_name') ?? '';
      final businessType = prefs.getString('business_type') ?? '';
      final businessLocation = prefs.getString('business_location') ?? '';
      final businessDescription = prefs.getString('business_description') ?? '';
      final userLocation = prefs.getString('user_location') ?? 'Bengaluru, Karnataka';
      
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
      profileBuffer.writeln("- Family Details: $adults Adults, $children Children");
      profileBuffer.writeln("- Current Location: $userLocation");
      
      // Local prices removed — injected only on commodity queries via tool call

      if (hasBusiness) {
        profileBuffer.writeln("- Business/Enterprise Profile:");
        if (businessName.isNotEmpty) profileBuffer.writeln("  * Name: $businessName");
        if (businessType.isNotEmpty) profileBuffer.writeln("  * Sector/Type: $businessType");
        if (businessLocation.isNotEmpty) profileBuffer.writeln("  * Location: $businessLocation");
        if (businessDescription.isNotEmpty) profileBuffer.writeln("  * Stage/Description: $businessDescription");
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
          final auto = (sp['is_autopay'] ?? 0) == 1 ? 'Autopay Enabled' : 'Manual Pay';
          buffer.writeln("- $name ($category): ₹$amount due on $dueDate ($freq, $active, $auto)");
        }
      } else {
        buffer.writeln("\n### Scheduled Recurring Payments & Bills:\nNo scheduled payments configured.");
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
        buffer.writeln("- Total Days Active: ${streak['total_days_active']} days");
        buffer.writeln("- Last Active Date: ${streak['last_activity_date'] ?? 'N/A'}");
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
    clean = clean.replaceAll(RegExp(r'\{\s*"tool_call".*?\}\s*\}', dotAll: true), '');
    // Strip new-format TOOL_CALL lines so they never appear in the visible bubble.
    clean = clean.replaceAll(RegExp(r'TOOL_CALL:\s*\{.*\}\s*$', multiLine: true), '');
    return _sanitizeNumericalHallucinations(clean.trim());
  }

  /// Sanitizes AI response strings to eliminate malformed comma placement hallucinations (e.g. 10,00 -> 1,000)
  String _sanitizeNumericalHallucinations(String text) {
    if (text.isEmpty) return text;
    
    // Fix malformed 2-digit trailing comma patterns like 10,00 -> 1,000 or 50,00 -> 5,000
    var sanitized = text.replaceAllMapped(RegExp(r'\b(\d{1,3}),(\d{2})\b'), (match) {
      final digits = '${match[1]}${match[2]}0';
      final val = int.tryParse(digits);
      if (val != null) {
        return NumberFormat.currency(locale: 'en_IN', symbol: '', decimalDigits: 0).format(val).trim();
      }
      return match[0]!;
    });
    
    // Fix misplaced comma before single digits like 1,0 -> 100
    sanitized = sanitized.replaceAllMapped(RegExp(r'\b(\d{1,3}),(\d{1})\b'), (match) {
      final digits = '${match[1]}${match[2]}00';
      final val = int.tryParse(digits);
      if (val != null) {
        return NumberFormat.currency(locale: 'en_IN', symbol: '', decimalDigits: 0).format(val).trim();
      }
      return match[0]!;
    });

    return sanitized;
  }

  bool _isCasualGreeting(String msg) {
    final lower = msg.trim().toLowerCase();
    return ['hi', 'hello', 'hey', 'hola', 'yo', 'sup', 'namaste', 'hii', 'hiii'].contains(lower);
  }
}

final localAIService = LocalAIService();
