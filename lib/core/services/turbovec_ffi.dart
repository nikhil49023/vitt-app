import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

  // FFI function signatures
  typedef _CreateIndexNative = Pointer<Void> Function(Uint32 dim, Uint32 bitWidth);
  typedef _CreateIndexDart = Pointer<Void> Function(int dim, int bitWidth);
  
  typedef _CreateLazyIndexNative = Pointer<Void> Function(Uint32 bitWidth);
  typedef _CreateLazyIndexDart = Pointer<Void> Function(int bitWidth);

typedef _AddVectorsNative = Int32 Function(
  Pointer<Void> index,
  Pointer<Float> vectors,
  Uint32 count,
  Uint32 dim,
);
typedef _AddVectorsDart = int Function(
  Pointer<Void> index,
  Pointer<Float> vectors,
  int count,
  int dim,
);

typedef _AddWithIdsNative = Int32 Function(
  Pointer<Void> index,
  Pointer<Float> vectors,
  Pointer<Uint64> ids,
  Uint32 count,
  Uint32 dim,
);
typedef _AddWithIdsDart = int Function(
  Pointer<Void> index,
  Pointer<Float> vectors,
  Pointer<Uint64> ids,
  int count,
  int dim,
);

typedef _SearchNative = Int32 Function(
  Pointer<Void> index,
  Pointer<Float> query,
  Uint32 dim,
  Uint32 k,
  Pointer<Uint64> outIds,
  Pointer<Float> outScores,
);
typedef _SearchDart = int Function(
  Pointer<Void> index,
  Pointer<Float> query,
  int dim,
  int k,
  Pointer<Uint64> outIds,
  Pointer<Float> outScores,
);

typedef _SaveNative = Int32 Function(Pointer<Void> index, Pointer<Utf8> path);
typedef _SaveDart = int Function(Pointer<Void> index, Pointer<Utf8> path);

typedef _LoadNative = Pointer<Void> Function(Pointer<Utf8> path);
typedef _LoadDart = Pointer<Void> Function(Pointer<Utf8> path);

typedef _FreeIndexNative = Void Function(Pointer<Void> index);
typedef _FreeIndexDart = void Function(Pointer<Void> index);

typedef _GetDimNative = Uint32 Function(Pointer<Void> index);
typedef _GetDimDart = int Function(Pointer<Void> index);

typedef _GetLenNative = Uint64 Function(Pointer<Void> index);
typedef _GetLenDart = int Function(Pointer<Void> index);

/// TurboVec FFI bindings for Rust native library
/// Provides SIMD-optimized vector search with quantization
class TurboVecFFI {
  static final TurboVecFFI _instance = TurboVecFFI._internal();
  factory TurboVecFFI() => _instance;
  TurboVecFFI._internal();

  bool _initialized = false;
  DynamicLibrary? _lib;

  /// Initialize the TurboVec FFI
  Future<bool> initialize() async {
    if (_initialized) return true;
    
    try {
      _lib = _loadLibrary();
      if (_lib == null) {
        debugPrint('[TurboVecFFI] Failed to load native library');
        return false;
      }
      
      _initialized = true;
      debugPrint('[TurboVecFFI] Initialized successfully');
      return true;
    } catch (e) {
      debugPrint('[TurboVecFFI] Initialization error: $e');
      return false;
    }
  }

  /// Create a new index with known dimension
  Pointer<Void> createIndex(int dim, int bitWidth) {
    _ensureInitialized();
    
    final createFn = _lib!.lookupFunction<_CreateIndexNative, _CreateIndexDart>(
      'turbovec_create_index',
    );
    
    return createFn(dim, bitWidth);
  }

  /// Create a lazy index (dimension inferred on first add)
  Pointer<Void> createLazyIndex(int bitWidth) {
    _ensureInitialized();
    
    final createLazyFn = _lib!.lookupFunction<_CreateLazyIndexNative, _CreateLazyIndexDart>(
      'turbovec_create_lazy_index',
    );
    
    return createLazyFn(bitWidth);
  }

  /// Add vectors to index
  int addVectors(Pointer<Void> index, List<List<double>> vectors) {
    _ensureInitialized();
    
    final dim = vectors.first.length;
    final count = vectors.length;
    
    // Write directly to Float32 pointer (no intermediate Float64List)
    final vectorsPtr = calloc<Float>(count * dim);
    for (var i = 0; i < count; i++) {
      for (var j = 0; j < dim; j++) {
        vectorsPtr[i * dim + j] = vectors[i][j];
      }
    }
    
    final addFn = _lib!.lookupFunction<_AddVectorsNative, _AddVectorsDart>(
      'turbovec_add_vectors',
    );
    
    final result = addFn(index, vectorsPtr, count, dim);
    calloc.free(vectorsPtr);
    
    return result;
  }

  /// Add vectors with IDs to index
  int addWithIds(Pointer<Void> index, List<List<double>> vectors, List<int> ids) {
    _ensureInitialized();
    
    final dim = vectors.first.length;
    final count = vectors.length;
    
    // Write directly to Float32 pointer (no intermediate Float64List)
    final vectorsPtr = calloc<Float>(count * dim);
    for (var i = 0; i < count; i++) {
      for (var j = 0; j < dim; j++) {
        vectorsPtr[i * dim + j] = vectors[i][j];
      }
    }
    
    final idsPtr = _listToPointer64(ids);
    
    final addFn = _lib!.lookupFunction<_AddWithIdsNative, _AddWithIdsDart>(
      'turbovec_add_with_ids',
    );
    
    final result = addFn(index, vectorsPtr, idsPtr, count, dim);
    calloc.free(vectorsPtr);
    calloc.free(idsPtr);
    
    return result;
  }

  /// Search for similar vectors
  SearchResults search(Pointer<Void> index, List<double> query, int k) {
    _ensureInitialized();
    
    final dim = query.length;
    // Write directly to Float32 pointer
    final queryPtr = calloc<Float>(dim);
    for (var i = 0; i < dim; i++) {
      queryPtr[i] = query[i];
    }
    final outIds = calloc<Uint64>(k);
    final outScores = calloc<Float>(k);
    
    final searchFn = _lib!.lookupFunction<_SearchNative, _SearchDart>(
      'turbovec_search',
    );
    
    final count = searchFn(index, queryPtr, dim, k, outIds, outScores);
    
    final results = SearchResults();
    for (var i = 0; i < count; i++) {
      results.ids.add(outIds[i]);
      results.scores.add(outScores[i]);
    }
    
    calloc.free(queryPtr);
    calloc.free(outIds);
    calloc.free(outScores);
    
    return results;
  }

  /// Save index to disk
  bool save(Pointer<Void> index, String path) {
    _ensureInitialized();
    
    final pathPtr = path.toNativeUtf8();
    
    final saveFn = _lib!.lookupFunction<_SaveNative, _SaveDart>(
      'turbovec_save',
    );
    
    final result = saveFn(index, pathPtr);
    calloc.free(pathPtr);
    
    return result == 0;
  }

  /// Load index from disk
  Pointer<Void>? load(String path) {
    _ensureInitialized();
    
    final pathPtr = path.toNativeUtf8();
    
    final loadFn = _lib!.lookupFunction<_LoadNative, _LoadDart>(
      'turbovec_load',
    );
    
    final result = loadFn(pathPtr);
    calloc.free(pathPtr);
    
    return result.address != 0 ? result : null;
  }

  /// Free index resources
  void freeIndex(Pointer<Void> index) {
    if (index.address == 0) return;
    
    try {
      final freeFn = _lib!.lookupFunction<_FreeIndexNative, _FreeIndexDart>(
        'turbovec_free_index',
      );
      freeFn(index);
    } catch (e) {
      debugPrint('[TurboVecFFI] Free index error: $e');
    }
  }

  /// Free lazy index resources
  void freeLazyIndex() {
    try {
      final freeFn = _lib!.lookupFunction<Void Function(), void Function()>(
        'turbovec_free_lazy_index',
      );
      freeFn();
    } catch (e) {
      debugPrint('[TurboVecFFI] Free lazy index error: $e');
    }
  }

  /// Get index dimension
  int getDim(Pointer<Void> index) {
    _ensureInitialized();
    
    final getDimFn = _lib!.lookupFunction<_GetDimNative, _GetDimDart>(
      'turbovec_get_dim',
    );
    
    return getDimFn(index);
  }

  /// Get index length (number of vectors)
  int getLen(Pointer<Void> index) {
    _ensureInitialized();
    
    final getLenFn = _lib!.lookupFunction<_GetLenNative, _GetLenDart>(
      'turbovec_get_len',
    );
    
    return getLenFn(index);
  }

  /// Load native library based on platform
  DynamicLibrary? _loadLibrary() {
    try {
      if (Platform.isAndroid) {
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
      debugPrint('[TurboVecFFI] Failed to load library: $e');
    }
    return null;
  }

  /// Ensure initialized
  void _ensureInitialized() {
    if (!_initialized) {
      throw Exception('TurboVecFFI not initialized. Call initialize() first.');
    }
  }

  /// Convert `List<int>` to native pointer
  Pointer<Uint64> _listToPointer64(List<int> list) {
    final ptr = calloc<Uint64>(list.length);
    for (var i = 0; i < list.length; i++) {
      ptr[i] = list[i];
    }
    return ptr;
  }

  /// Dispose resources
  void dispose() {
    _initialized = false;
    _lib = null;
  }
}

/// Search results container
class SearchResults {
  final List<int> ids = [];
  final List<double> scores = [];
  
  @override
  String toString() => 'SearchResults(ids: $ids, scores: $scores)';
}
