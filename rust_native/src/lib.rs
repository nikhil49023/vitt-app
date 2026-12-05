use turbovec::IdMapIndex;
use std::ffi::CStr;
use std::os::raw::c_char;
use std::sync::{Arc, Mutex, OnceLock};
use libc::c_void;
use fnv::FnvHasher;
use std::hash::{Hash, Hasher};

// Thread-safe wrapper for the raw pointer
struct IndexPtr(*mut c_void);
unsafe impl Send for IndexPtr {}
unsafe impl Sync for IndexPtr {}

// ==================== Thread-safe Global State ====================

// Lazy index storage - use OnceLock for thread-safe initialization
static LAZY_INDEX: OnceLock<Arc<Mutex<Option<IndexPtr>>>> = OnceLock::new();

fn get_lazy_index() -> Arc<Mutex<Option<IndexPtr>>> {
    LAZY_INDEX.get_or_init(|| Arc::new(Mutex::new(None))).clone()
}

// Helper to handle mutex poisoning gracefully
fn lock_mutex<T>(mutex: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    match mutex.lock() {
        Ok(guard) => guard,
        Err(poisoned) => {
            eprintln!("Mutex poisoned, recovering: {:?}", poisoned);
            poisoned.into_inner()
        }
    }
}

// ==================== ONNX Runtime State (feature-gated) ====================

#[cfg(feature = "embedding-gemma")]
static ONNX_SESSION: OnceLock<Mutex<Option<ort::session::Session>>> = OnceLock::new();

static MODEL_PATH_STATE: OnceLock<Mutex<Option<String>>> = OnceLock::new();

// ==================== TurboVec FFI Functions ====================

#[no_mangle]
pub extern "C" fn turbovec_create_index(dim: usize, bit_width: usize) -> *mut c_void {
    let index = IdMapIndex::new(dim, bit_width).unwrap_or_else(|e| {
        eprintln!("Failed to create index: {}", e);
        panic!("Failed to create index: {}", e);
    });
    Box::into_raw(Box::new(index)) as *mut c_void
}

#[no_mangle]
pub extern "C" fn turbovec_create_lazy_index(bit_width: usize) -> *mut c_void {
    let arc = get_lazy_index();
    let mut guard = lock_mutex(&arc);
    
    if let Some(index_ptr) = guard.as_ref() {
        // Return existing index
        return index_ptr.0;
    }
    
    let index = IdMapIndex::new_lazy(bit_width).unwrap_or_else(|e| {
        eprintln!("Failed to create lazy index: {}", e);
        panic!("Failed to create lazy index: {}", e);
    });
    let ptr = Box::into_raw(Box::new(index)) as *mut c_void;
    *guard = Some(IndexPtr(ptr));
    ptr
}

#[no_mangle]
pub extern "C" fn turbovec_free_lazy_index() {
    let arc = get_lazy_index();
    let mut guard = lock_mutex(&arc);
    if let Some(index_ptr) = guard.take() {
        if !index_ptr.0.is_null() {
            unsafe {
                let _ = Box::from_raw(index_ptr.0 as *mut IdMapIndex);
            }
        }
    }
}

#[no_mangle]
pub extern "C" fn turbovec_add_vectors(
    index_ptr: *mut c_void,
    vectors: *const f32,
    count: usize,
    dim: usize,
) -> i32 {
    if index_ptr.is_null() { return -1; }
    let index = unsafe { &mut *(index_ptr as *mut IdMapIndex) };
    
    let vecs_slice = unsafe { std::slice::from_raw_parts(vectors, count * dim) };
    
    // Generate sequential IDs for the vectors
    let ids: Vec<u64> = (0..count as u64).collect();
    
    match index.add_with_ids_2d(vecs_slice, dim, &ids) {
        Ok(_) => 0,
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn turbovec_add_with_ids(
    index_ptr: *mut c_void,
    vectors: *const f32,
    ids: *const u64,
    count: usize,
    dim: usize,
) -> i32 {
    if index_ptr.is_null() { return -1; }
    let index = unsafe { &mut *(index_ptr as *mut IdMapIndex) };
    
    let vecs_slice = unsafe { std::slice::from_raw_parts(vectors, count * dim) };
    let ids_slice = unsafe { std::slice::from_raw_parts(ids, count) };
    
    match index.add_with_ids_2d(vecs_slice, dim, ids_slice) {
        Ok(_) => 0,
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn turbovec_search(
    index_ptr: *mut c_void,
    query: *const f32,
    dim: usize,
    k: usize,
    out_ids: *mut u64,
    out_scores: *mut f32,
) -> i32 {
    if index_ptr.is_null() { return -1; }
    let index = unsafe { &*(index_ptr as *mut IdMapIndex) };
    
    let query_slice = unsafe { std::slice::from_raw_parts(query, dim) };
    
    let (scores, ids) = index.search(query_slice, k);
    
    let result_count = scores.len().min(k);
    unsafe {
        std::ptr::copy_nonoverlapping(ids.as_ptr(), out_ids, result_count);
        std::ptr::copy_nonoverlapping(scores.as_ptr(), out_scores, result_count);
    }
    
    result_count as i32
}

#[no_mangle]
pub extern "C" fn turbovec_save(index_ptr: *mut c_void, path: *const c_char) -> i32 {
    if index_ptr.is_null() { return -1; }
    let index = unsafe { &*(index_ptr as *mut IdMapIndex) };
    
    let c_str = unsafe { CStr::from_ptr(path) };
    let path_str = match c_str.to_str() {
        Ok(s) => s,
        Err(_) => return -2,
    };
    
    match index.write(path_str) {
        Ok(_) => 0,
        Err(_) => -3,
    }
}

#[no_mangle]
pub extern "C" fn turbovec_load(path: *const c_char) -> *mut c_void {
    let c_str = unsafe { CStr::from_ptr(path) };
    let path_str = match c_str.to_str() {
        Ok(s) => s,
        Err(_) => return std::ptr::null_mut(),
    };
    
    match IdMapIndex::load(path_str) {
        Ok(index) => Box::into_raw(Box::new(index)) as *mut c_void,
        Err(_) => std::ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "C" fn turbovec_free_index(index_ptr: *mut c_void) {
    if !index_ptr.is_null() {
        unsafe {
            let _ = Box::from_raw(index_ptr as *mut IdMapIndex);
        }
    }
}

#[no_mangle]
pub extern "C" fn turbovec_get_dim(index_ptr: *mut c_void) -> usize {
    if index_ptr.is_null() { return 0; }
    let index = unsafe { &*(index_ptr as *mut IdMapIndex) };
    index.dim()
}

#[no_mangle]
pub extern "C" fn turbovec_get_len(index_ptr: *mut c_void) -> usize {
    if index_ptr.is_null() { return 0; }
    let index = unsafe { &*(index_ptr as *mut IdMapIndex) };
    index.len()
}

// ==================== EmbeddingGemma FFI Functions ====================

/// Simple tokenizer for EmbeddingGemma.
/// Splits text into tokens using whitespace and punctuation boundaries,
/// then maps each token to a deterministic hash-based ID within the vocab range.
fn tokenize_simple(text: &str, max_len: usize) -> Vec<i64> {
    const VOCAB_SIZE: i64 = 256_000;
    const CLS_TOKEN: i64 = 2;
    const SEP_TOKEN: i64 = 3;
    const PAD_TOKEN: i64 = 0;
    
    let mut tokens = vec![CLS_TOKEN];
    
    for word in text.split_whitespace() {
        let sub_tokens: Vec<&str> = word.split(|c: char| c.is_ascii_punctuation() || c == '।')
            .filter(|s| !s.is_empty())
            .collect();
        
        for sub in sub_tokens {
            let mut hasher = FnvHasher::default();
            sub.as_bytes().hash(&mut hasher);
            let hash = hasher.finish();
            let id = ((hash >> 32) as i64).abs() % (VOCAB_SIZE - 1000) + 1000;
            tokens.push(id);
            
            if tokens.len() >= max_len - 1 {
                break;
            }
        }
        
        if tokens.len() >= max_len - 1 {
            break;
        }
    }
    
    tokens.push(SEP_TOKEN);
    
    while tokens.len() < max_len {
        tokens.push(PAD_TOKEN);
    }
    
    tokens
}

/// Deterministic hash-based embedding (fallback when ONNX model is not available).
/// Produces consistent, non-zero vectors that capture text content through n-gram hashing.
fn hash_embedding(text: &str, dim: usize) -> Vec<f32> {
    let mut embedding = vec![0.0f32; dim];
    
    let bytes = text.as_bytes();
    let len = bytes.len();
    
    for i in 0..len {
        let idx = (bytes[i] as usize) % dim;
        embedding[idx] += 1.0;
        
        if i + 1 < len {
            let mut hasher = FnvHasher::default();
            [bytes[i], bytes[i + 1]].hash(&mut hasher);
            let hash = hasher.finish();
            let idx = (hash as usize) % dim;
            embedding[idx] += 1.0;
        }
        
        if i + 2 < len {
            let mut hasher = FnvHasher::default();
            [bytes[i], bytes[i + 1], bytes[i + 2]].hash(&mut hasher);
            let hash = hasher.finish();
            let idx = (hash as usize) % dim;
            embedding[idx] += 0.5;
        }
    }
    
    for word in text.split_whitespace() {
        let mut hasher = FnvHasher::default();
        word.as_bytes().hash(&mut hasher);
        let hash = hasher.finish();
        let idx = (hash as usize) % dim;
        embedding[idx] += 2.0;
    }
    
    let norm: f32 = embedding.iter().map(|x| x * x).sum::<f32>().sqrt();
    if norm > 0.0 {
        for x in embedding.iter_mut() {
            *x /= norm;
        }
    }
    
    embedding
}

/// ONNX Runtime inference (when feature is enabled)
#[cfg(feature = "embedding-gemma")]
fn onnx_embed(text: &str, dim: usize) -> Option<Vec<f32>> {
    let session_lock = ONNX_SESSION.get()?;
    let mut session_guard = session_lock.lock().ok()?;
    let session = session_guard.as_mut()?;
    
    let max_len = 128;
    let tokens = tokenize_simple(text, max_len);
    let mask: Vec<i64> = tokens.iter().map(|&t| if t != 0 { 1i64 } else { 0i64 }).collect();
    
    let input_tensor = ort::value::Tensor::from_array(([1usize, 128], tokens.into_boxed_slice())).ok()?;
    let mask_tensor = ort::value::Tensor::from_array(([1usize, 128], mask.clone().into_boxed_slice())).ok()?;
    
    let outputs = session.run(ort::inputs![
        "input_ids" => input_tensor,
        "attention_mask" => mask_tensor,
    ]).ok()?;
    
    let (shape, data) = outputs[0].try_extract_tensor::<f32>().ok()?;
    let seq_len = shape[1] as usize;
    let hidden_dim = shape[2] as usize;
    
    let mut pooled = vec![0.0f32; hidden_dim];
    let mut count = 0i32;
    for i in 0..seq_len {
        if mask[i] == 1 {
            for j in 0..hidden_dim {
                pooled[j] += data[i * hidden_dim + j];
            }
            count += 1;
        }
    }
    if count > 0 {
        for x in pooled.iter_mut() {
            *x /= count as f32;
        }
    }
    
    if hidden_dim == dim {
        Some(pooled)
    } else if hidden_dim > dim {
        Some(pooled[..dim].to_vec())
    } else {
        let mut result = pooled;
        result.resize(dim, 0.0);
        Some(result)
    }
}

#[cfg(not(feature = "embedding-gemma"))]
fn onnx_embed(_text: &str, _dim: usize) -> Option<Vec<f32>> {
    None
}

#[no_mangle]
pub extern "C" fn embedding_gemma_initialize(model_path: *const c_char) -> i32 {
    let c_str = unsafe { CStr::from_ptr(model_path) };
    let path_str = match c_str.to_str() {
        Ok(s) => s,
        Err(_) => return -2,
    };
    
    println!("EmbeddingGemma: Initialize called with path: {}", path_str);
    
    #[cfg(feature = "embedding-gemma")]
    {
        let model_file = format!("{}/embedding_gemma.onnx", path_str);
        if std::path::Path::new(&model_file).exists() {
            match ort::session::Session::builder()
                .and_then(|mut b| b.commit_from_file(&model_file))
            {
                Ok(session) => {
                    let _ = ONNX_SESSION.set(Mutex::new(Some(session)));
                    let _ = MODEL_PATH_STATE.set(Mutex::new(Some(path_str.to_string())));
                    println!("EmbeddingGemma: ONNX model loaded from {}", model_file);
                    return 0;
                }
                Err(e) => {
                    eprintln!("EmbeddingGemma: Failed to load ONNX model: {}", e);
                }
            }
        } else {
            println!("EmbeddingGemma: ONNX model not found at {}, using hash-based fallback", model_file);
        }
    }
    
    #[cfg(not(feature = "embedding-gemma"))]
    {
        println!("EmbeddingGemma: ONNX feature not enabled, using hash-based fallback");
    }
    
    let _ = MODEL_PATH_STATE.set(Mutex::new(Some(path_str.to_string())));
    0
}

#[no_mangle]
pub extern "C" fn embedding_gemma_embed(text: *const c_char, dim: i32) -> *mut f32 {
    let c_str = unsafe { CStr::from_ptr(text) };
    let text_str = match c_str.to_str() {
        Ok(s) => s,
        Err(_) => {
            let embedding = vec![0.0f32; dim as usize];
            let boxed = embedding.into_boxed_slice();
            return Box::into_raw(boxed) as *mut f32;
        }
    };
    
    let dim = dim as usize;
    
    if let Some(embedding) = onnx_embed(text_str, dim) {
        let boxed = embedding.into_boxed_slice();
        return Box::into_raw(boxed) as *mut f32;
    }
    
    let embedding = hash_embedding(text_str, dim);
    let boxed = embedding.into_boxed_slice();
    Box::into_raw(boxed) as *mut f32
}

#[no_mangle]
pub extern "C" fn embedding_gemma_free_embedding(embedding: *mut f32) {
    if !embedding.is_null() {
        unsafe {
            let _ = Box::from_raw(embedding);
        }
    }
}

#[no_mangle]
pub extern "C" fn embedding_gemma_get_dimension() -> i32 {
    256
}

#[no_mangle]
pub extern "C" fn embedding_gemma_dispose() {
    #[cfg(feature = "embedding-gemma")]
    {
        if let Some(lock) = ONNX_SESSION.get() {
            if let Ok(mut guard) = lock.lock() {
                *guard = None;
            }
        }
    }
    println!("EmbeddingGemma: Disposed");
}

#[no_mangle]
pub extern "C" fn embedding_gemma_is_model_loaded() -> i32 {
    #[cfg(feature = "embedding-gemma")]
    {
        if let Some(lock) = ONNX_SESSION.get() {
            if let Ok(guard) = lock.lock() {
                return if guard.is_some() { 1 } else { 0 };
            }
        }
        0
    }
    #[cfg(not(feature = "embedding-gemma"))]
    {
        0
    }
}
