import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

// FFI function signatures (must be top-level, not inside a class)
typedef _InitializeNative = Int32 Function(Pointer<Utf8> modelPath);
typedef _InitializeDart = int Function(Pointer<Utf8> modelPath);

typedef _EmbedNative = Pointer<Float> Function(Pointer<Utf8> text, Int32 dim);
typedef _EmbedDart = Pointer<Float> Function(Pointer<Utf8> text, int dim);

typedef _FreeEmbeddingNative = Void Function(Pointer<Float> embedding);
typedef _FreeEmbeddingDart = void Function(Pointer<Float> embedding);

typedef _GetDimensionNative = Int32 Function();
typedef _GetDimensionDart = int Function();

typedef _IsModelLoadedNative = Int32 Function();
typedef _IsModelLoadedDart = int Function();

/// EmbeddingGemma FFI Service for on-device text embeddings
/// Uses Google's EmbeddingGemma model (308M params, <200MB RAM)
/// 
/// Two inference paths:
/// 1. ONNX Runtime (when embedding-gemma feature enabled and model available)
/// 2. Hash-based fallback (deterministic, always works, lower quality)
class EmbeddingGemmaService {
  static final EmbeddingGemmaService _instance = EmbeddingGemmaService._internal();
  factory EmbeddingGemmaService() => _instance;
  EmbeddingGemmaService._internal();

  bool _initialized = false;
  bool _modelLoaded = false;
  DynamicLibrary? _lib;
  
  // Embedding dimensions (can use 128, 256, 512, or 768)
  static const int defaultDimension = 256;
  
  // Model download URL (EmbeddingGemma ONNX export)
  static const String _modelUrl = 'https://huggingface.co/google/embedding-gemma/resolve/main/embedding_gemma.onnx';
  static const String _modelName = 'embedding_gemma.onnx';

  /// Initialize the EmbeddingGemma model
  Future<bool> initialize({String? modelPath}) async {
    if (_initialized) return true;
    
    try {
      // Load native library
      _lib = _loadLibrary();
      if (_lib == null) {
        debugPrint('[EmbeddingGemma] Failed to load native library');
        return false;
      }
      
      // Initialize model
      final initFn = _lib!.lookupFunction<_InitializeNative, _InitializeDart>(
        'embedding_gemma_initialize',
      );
      
      final path = modelPath ?? await _getModelPath();
      final pathPtr = path.toNativeUtf8();
      
      final result = initFn(pathPtr);
      calloc.free(pathPtr);
      
      if (result != 0) {
        debugPrint('[EmbeddingGemma] Model initialization failed with code: $result');
        return false;
      }
      
      _initialized = true;
      
      // Check if real ONNX model is loaded
      try {
        final isLoadedFn = _lib!.lookupFunction<_IsModelLoadedNative, _IsModelLoadedDart>(
          'embedding_gemma_is_model_loaded',
        );
        _modelLoaded = isLoadedFn() == 1;
      } catch (e) {
        debugPrint('[EmbeddingGemma] FFI model load check failed: $e');
        _modelLoaded = false;
      }
      
      if (_modelLoaded) {
        debugPrint('[EmbeddingGemma] Real ONNX model loaded successfully');
      } else {
        debugPrint('[EmbeddingGemma] Using hash-based embedding fallback (deterministic, non-zero)');
      }
      
      return true;
    } catch (e) {
      debugPrint('[EmbeddingGemma] Initialization error: $e');
      return false;
    }
  }

  /// Get embedding for text
  Future<List<double>> getEmbedding(String text, {int dimension = defaultDimension}) async {
    if (!_initialized) {
      final success = await initialize();
      if (!success) {
        throw Exception('EmbeddingGemma not initialized');
      }
    }
    
    try {
      final embedFn = _lib!.lookupFunction<_EmbedNative, _EmbedDart>(
        'embedding_gemma_embed',
      );
      
      final textPtr = text.toNativeUtf8();
      final resultPtr = embedFn(textPtr, dimension);
      calloc.free(textPtr);
      
      if (resultPtr.address == 0) {
        throw Exception('Embedding returned null pointer');
      }
      
      // Convert pointer to list
      final embedding = _pointerToList(resultPtr, dimension);
      
      // Free the embedding pointer
      final freeFn = _lib!.lookupFunction<_FreeEmbeddingNative, _FreeEmbeddingDart>(
        'embedding_gemma_free_embedding',
      );
      freeFn(resultPtr);
      
      return embedding;
    } catch (e) {
      debugPrint('[EmbeddingGemma] Embedding error: $e');
      rethrow;
    }
  }

  /// Get embeddings for multiple texts (batch processing)
  Future<List<List<double>>> getBatchEmbeddings(
    List<String> texts, {
    int dimension = defaultDimension,
  }) async {
    final results = <List<double>>[];
    
    // Process in batches of 10 for memory efficiency
    const batchSize = 10;
    for (var i = 0; i < texts.length; i += batchSize) {
      final end = (i + batchSize).clamp(0, texts.length);
      final batch = texts.sublist(i, end);
      
      for (final text in batch) {
        final embedding = await getEmbedding(text, dimension: dimension);
        results.add(embedding);
      }
    }
    
    return results;
  }

  /// Download the ONNX model if not already present
  Future<bool> downloadModel({Function(double)? onProgress}) async {
    try {
      final dir = await _getModelPath();
      final modelFile = File('$dir/$_modelName');
      
      // Check if model already exists
      if (await modelFile.exists()) {
        debugPrint('[EmbeddingGemma] Model already exists at ${modelFile.path}');
        return true;
      }
      
      // Create directory if needed
      await Directory(dir).create(recursive: true);
      
      debugPrint('[EmbeddingGemma] Downloading model from $_modelUrl');
      
      // Download with progress
      final request = http.Request('GET', Uri.parse(_modelUrl));
      final response = await http.Client().send(request);
      
      if (response.statusCode != 200) {
        debugPrint('[EmbeddingGemma] Download failed with status: ${response.statusCode}');
        return false;
      }
      
      final contentLength = response.contentLength ?? 0;
      var receivedBytes = 0;
      
      final sink = modelFile.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (onProgress != null && contentLength > 0) {
          onProgress(receivedBytes / contentLength);
        }
      }
      await sink.close();
      
      debugPrint('[EmbeddingGemma] Model downloaded successfully (${receivedBytes / 1024 / 1024} MB)');
      
      // Reinitialize with new model
      _initialized = false;
      return await initialize();
    } catch (e) {
      debugPrint('[EmbeddingGemma] Download error: $e');
      return false;
    }
  }

  /// Check if the real ONNX model is loaded (vs hash-based fallback)
  bool get isRealModelLoaded => _modelLoaded;

  /// Get the embedding dimension
  int getDimension() {
    if (!_initialized) return defaultDimension;
    
    try {
      final getDimFn = _lib!.lookupFunction<_GetDimensionNative, _GetDimensionDart>(
        'embedding_gemma_get_dimension',
      );
      return getDimFn();
    } catch (e) {
      return defaultDimension;
    }
  }

  /// Check if model is initialized
  bool get isInitialized => _initialized;

  /// Load native library based on platform
  DynamicLibrary? _loadLibrary() {
    try {
      if (Platform.isAndroid) {
        // EmbeddingGemma functions are in the turbovec_bridge library
        return DynamicLibrary.open('libturbovec_bridge.so');
      } else if (Platform.isIOS) {
        return DynamicLibrary.process();
      } else if (Platform.isLinux) {
        return DynamicLibrary.open('libturbovec_bridge.so');
      } else if (Platform.isMacOS) {
        return DynamicLibrary.open('libturbovec_bridge.dylib');
      } else if (Platform.isWindows) {
        return DynamicLibrary.open('turbovec_bridge.dll');
      }
    } catch (e) {
      debugPrint('[EmbeddingGemma] Failed to load library: $e');
    }
    return null;
  }

  /// Get model path
  Future<String> _getModelPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/models/embedding_gemma';
  }

  /// Convert pointer to list
  List<double> _pointerToList(Pointer<Float> ptr, int length) {
    final list = List<double>.filled(length, 0.0);
    for (var i = 0; i < length; i++) {
      list[i] = ptr[i];
    }
    return list;
  }

  /// Dispose resources
  void dispose() {
    if (_initialized && _lib != null) {
      try {
        final disposeFn = _lib!.lookupFunction<
          Void Function(),
          void Function()
        >('embedding_gemma_dispose');
        disposeFn();
      } catch (e) {
        debugPrint('[EmbeddingGemma] Dispose error: $e');
      }
      _initialized = false;
      _modelLoaded = false;
    }
  }
}
