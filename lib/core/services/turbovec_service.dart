import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'embedding_gemma_service.dart';
import 'turbovec_ffi.dart';
import 'embedding_cache.dart';
import 'database_helper.dart';

/// TurboVecService: High-Performance, offline-first Local Vector Database (RAG)
/// Uses EmbeddingGemma for local embeddings and TurboVec Rust for SIMD-optimized search
class TurboVecService {
  static final TurboVecService _instance = TurboVecService._internal();
  factory TurboVecService() => _instance;
  TurboVecService._internal();

  bool _initialized = false;
  final List<Map<String, dynamic>> _indexData = [];
  File? _indexFile;
  
  // Services
  final EmbeddingGemmaService _embeddingService = EmbeddingGemmaService();
  final TurboVecFFI _ffi = TurboVecFFI();
  final EmbeddingCache _cache = EmbeddingCache();
  
  // Rust index pointer
  Pointer<Void>? _rustIndex;
  
  // Configuration
  static const int _embeddingDimension = 256; // Using 256 dims for good balance
  static const int _bitWidth = 4; // int4 quantization
  static const String _indexFileName = 'vitt_turbovec.tvim';

  /// Initialize the vector index
  Future<void> initialize() async {
    if (_initialized) return;
    
    try {
      debugPrint('[TurboVec] Initializing with EmbeddingGemma + Rust FFI...');
      
      // Initialize services
      await _embeddingService.initialize();
      await _ffi.initialize();
      await _cache.initialize();
      
      // Set up index file
      final dir = await getApplicationDocumentsDirectory();
      _indexFile = File('${dir.path}/$_indexFileName');
      
      // Try to load existing index
      bool loadedSuccessfully = false;
      
      if (await _indexFile!.exists()) {
        try {
          // Try loading Rust index from disk
          final loadedIndex = _ffi.load(_indexFile!.path);
          if (loadedIndex != null && loadedIndex.address != 0) {
            _rustIndex = loadedIndex;
            debugPrint('[TurboVec] Loaded Rust index from disk');
            loadedSuccessfully = true;
            
            // Load metadata into memory
            await _loadMetadata();
          }
        } catch (e) {
          debugPrint('[TurboVec] Failed to load Rust index: $e');
          try {
            await _indexFile!.delete();
          } catch (e) {
            debugPrint('[TurboVec] Error deleting corrupted index: $e');
          }
        }
      }
      
      if (!loadedSuccessfully) {
        // Create new Rust index
        _rustIndex = _ffi.createIndex(_embeddingDimension, _bitWidth);
        debugPrint('[TurboVec] Created new Rust index');
        
        // Build the index for the first time by loading existing transactions
        await reindexAllTransactions();
      }
      
      _initialized = true;
      debugPrint('[TurboVec] Initialized successfully with ${_indexData.length} transactions');
    } catch (e) {
      debugPrint('[TurboVec] Error initializing index: $e');
      _initialized = true; // Set to true to avoid infinite loops, fallback to memory
    }
  }

  /// Rebuild the entire vector index from all local SQLite transactions
  Future<void> reindexAllTransactions() async {
    try {
      debugPrint('[TurboVec] Reindexing all transactions...');
      
      // Fetch up to 10k transactions to stay within reasonable limits
      final txs = await DatabaseHelper().getTransactions(limit: 10000);
      
      _indexData.clear();
      
      // Process in batches for memory efficiency
      const batchSize = 50;
      for (var i = 0; i < txs.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, txs.length);
        final batch = txs.sublist(i, end);
        
        final batchVectors = <List<double>>[];
        final batchIds = <int>[];
        
        for (final tx in batch) {
          final id = tx['id'] as int?;
          if (id == null) continue;
          
          final text = _buildTransactionText(tx);
          
          // Check cache first
          List<double>? vector = await _cache.getEmbedding(text, dimension: _embeddingDimension);
          
          if (vector == null) {
            // Generate embedding using EmbeddingGemma
            vector = await _embeddingService.getEmbedding(text, dimension: _embeddingDimension);
            
            // Cache the embedding
            await _cache.cacheEmbedding(text, vector, dimension: _embeddingDimension);
          }
          
          // Truncate to target dimension if needed
          if (vector.length > _embeddingDimension) {
            vector = vector.sublist(0, _embeddingDimension);
          }
          
          batchVectors.add(vector);
          batchIds.add(id);
          
          _indexData.add({
            'id': id,
            'embedding': vector,
            'text': text,
            'metadata': tx,
          });
        }
        
        // Add batch to Rust index
        if (batchVectors.isNotEmpty) {
          _ffi.addWithIds(_rustIndex!, batchVectors, batchIds);
        }
      }
      
      // Save index to disk
      await _saveIndex();
      
      debugPrint('[TurboVec] Reindexed ${_indexData.length} transactions successfully.');
    } catch (e) {
      debugPrint('[TurboVec] Error during reindexing: $e');
    }
  }

  /// Add or update a transaction in the vector index
  Future<void> indexTransaction(Map<String, dynamic> tx) async {
    if (!_initialized) await initialize();
    
    try {
      final id = tx['id'] as int?;
      if (id == null) return;
      
      // Remove existing index item for this transaction id if it exists
      _indexData.removeWhere((item) => item['id'] == id);

      final text = _buildTransactionText(tx);
      
      // Check cache first
      List<double>? vector = await _cache.getEmbedding(text, dimension: _embeddingDimension);
      
      if (vector == null) {
        // Generate embedding using EmbeddingGemma
        vector = await _embeddingService.getEmbedding(text, dimension: _embeddingDimension);
        
        // Cache the embedding
        await _cache.cacheEmbedding(text, vector, dimension: _embeddingDimension);
      }
      
      // Truncate to target dimension if needed
      if (vector.length > _embeddingDimension) {
        vector = vector.sublist(0, _embeddingDimension);
      }
      
      // Add to Rust index
      _ffi.addWithIds(_rustIndex!, [vector], [id]);
      
      _indexData.add({
        'id': id,
        'embedding': vector,
        'text': text,
        'metadata': tx,
      });
      
      await _saveIndex();
      debugPrint('[TurboVec] Indexed transaction $id: "$text"');
    } catch (e) {
      debugPrint('[TurboVec] Error indexing single transaction: $e');
    }
  }

  /// Query the vector database using semantic similarity (top K results)
  Future<List<Map<String, dynamic>>> searchTransactions(String query, {int limit = 10}) async {
    if (!_initialized) await initialize();
    if (_indexData.isEmpty) {
      return [];
    }

    try {
      // Get query embedding using EmbeddingGemma
      var queryVector = await _embeddingService.getEmbedding(query, dimension: _embeddingDimension);
      
      // Truncate to target dimension if needed
      if (queryVector.length > _embeddingDimension) {
        queryVector = queryVector.sublist(0, _embeddingDimension);
      }
      
      // Search using Rust FFI (SIMD-optimized)
      final searchResults = _ffi.search(_rustIndex!, queryVector, limit);
      
      // Convert to expected format
      final results = <Map<String, dynamic>>[];
      
      for (var i = 0; i < searchResults.ids.length; i++) {
        final id = searchResults.ids[i];
        final score = searchResults.scores[i];
        
        // Find transaction in metadata
        final txData = _indexData.firstWhere(
          (item) => item['id'] == id,
          orElse: () => {},
        );
        
        if (txData.isNotEmpty) {
          results.add({
            'id': id,
            'score': score,
            'text': txData['text'],
            'metadata': txData['metadata'],
          });
        }
      }
      
      return results;
    } catch (e) {
      debugPrint('[TurboVec] Error searching transactions: $e');
      return [];
    }
  }

  /// Format a transaction into a descriptive text representation for embedding
  String _buildTransactionText(Map<String, dynamic> tx) {
    final amount = tx['amount']?.toString() ?? '0';
    final desc = tx['description']?.toString() ?? '';
    final category = tx['category']?.toString() ?? 'Other';
    final date = tx['date']?.toString() ?? '';
    final type = tx['type']?.toString() ?? 'expense';
    final merchant = tx['merchant']?.toString() ?? '';
    
    final typeStr = type.toLowerCase() == 'income' ? 'Received' : 'Spent';
    final merchantPart = merchant.isNotEmpty && merchant != desc ? ' at $merchant' : '';
    
    return '$typeStr ₹$amount on $category for "$desc"$merchantPart on $date';
  }

  /// Persist the current vector index to storage
  Future<void> _saveIndex() async {
    if (_indexFile == null || _rustIndex == null) return;
    
    try {
      // Save Rust index to disk
      final success = _ffi.save(_rustIndex!, _indexFile!.path);
      
      if (success) {
        debugPrint('[TurboVec] Saved Rust index to disk');
        
        // Save metadata as JSON (for compatibility)
        final metadataFile = File('${_indexFile!.parent.path}/vitt_turbovec_metadata.json');
        final metadata = _indexData.map((item) => {
          'id': item['id'],
          'text': item['text'],
          'metadata': item['metadata'],
        }).toList();
        
        await metadataFile.writeAsString(jsonEncode({'vectors': metadata}));
        debugPrint('[TurboVec] Saved metadata to disk');
      } else {
        debugPrint('[TurboVec] Failed to save Rust index');
      }
    } catch (e) {
      debugPrint('[TurboVec] Error saving index to disk: $e');
    }
  }

  /// Load metadata from disk
  Future<void> _loadMetadata() async {
    try {
      final metadataFile = File('${_indexFile!.parent.path}/vitt_turbovec_metadata.json');
      
      if (await metadataFile.exists()) {
        final content = await metadataFile.readAsString();
        final json = jsonDecode(content);
        
        if (json is Map && json.containsKey('vectors')) {
          final list = json['vectors'] as List;
          _indexData.clear();
          
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              _indexData.add(item);
            }
          }
          
          debugPrint('[TurboVec] Loaded ${_indexData.length} metadata entries');
        }
      }
    } catch (e) {
      debugPrint('[TurboVec] Error loading metadata: $e');
    }
  }

  /// Calculate Cosine Similarity between two vectors (fallback if Rust not available)
  double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length) return 0.0;
    double dotProduct = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < a.length; i++) {
      dotProduct += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA == 0.0 || normB == 0.0) return 0.0;
    return dotProduct / (math.sqrt(normA) * math.sqrt(normB));
  }

  /// Get cache statistics
  Future<CacheStats> getCacheStats() async {
    return await _cache.getStats();
  }

  /// Clear old cache entries
  Future<void> clearOldCacheEntries({int daysOld = 30}) async {
    await _cache.clearOldEntries(daysOld: daysOld);
  }

  /// Dispose resources
  void dispose() {
    if (_rustIndex != null) {
      _ffi.freeIndex(_rustIndex!);
      _rustIndex = null;
    }
    _ffi.dispose();
    _embeddingService.dispose();
    _cache.dispose();
    _initialized = false;
  }
}
