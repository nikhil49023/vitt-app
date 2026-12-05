package com.vit.companion

import android.content.Context
import android.content.SharedPreferences
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.provider.Settings
import android.util.Log
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.app.ActivityManager
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.collect
import com.google.ai.edge.litertlm.*
import java.io.File
import kotlin.math.pow

@kotlin.OptIn(com.google.ai.edge.litertlm.ExperimentalApi::class)
class MainActivity: FlutterFragmentActivity() {

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (!BuildConfig.DEBUG) window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onResume() {
        super.onResume()
        // Ensure Notification Listener is bound and active
        TransactionNotificationListener.checkAndRebind(applicationContext)
    }

    private fun isDeviceRooted(): Boolean {
        val rootPaths = arrayOf("/system/app/Superuser.apk", "/sbin/su", "/system/bin/su",
            "/system/xbin/su", "/data/local/xbin/su", "/data/local/bin/su",
            "/system/sd/xbin/su", "/system/bin/failsafe/su", "/data/local/su",
            "/su/bin/su")
        return rootPaths.any { File(it).exists() } ||
            try { Runtime.getRuntime().exec(arrayOf("/system/xbin/which", "su")); true } catch (e: Exception) { false }
    }

    private val NOTIF_CHANNEL = "vitt/notification_listener"
    private val NOTIF_EVENT_CHANNEL = "vitt/notification_events"
    private val AICORE_CHANNEL = "com.vitt/aicore"
    private val AICORE_STREAM_CHANNEL = "com.vitt/aicore_stream"
    private val TAG = "VittMainActivity"
    
    private val CONTACT_PICKER_REQUEST = 4099
    private var contactResult: MethodChannel.Result? = null
    
    // Coroutine scope for LiteRT-LM lifecycle management
    private val mainScope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var engine: Engine? = null
    private var conversation: Conversation? = null
    
    // Generation parameters from Dart side
    private var generationMaxTokens: Int = 1024
    private var generationTemperature: Double = 0.7
    private var generationTopK: Int = 40
    
    // Token batching for reduced IPC overhead (tuned for faster streaming)
    private val tokenBatch = mutableListOf<String>()
    private val batchFlushRunnable = Runnable { flushTokenBatch() }
    private val batchFlushDelayMs = 16L // Dart coalesces updates to actual display frames
    
    // UI Handler for posting to main thread
    private val mainHandler = Handler(Looper.getMainLooper())
    
    // Stream sink for token-by-token updates
    private var streamSink: EventChannel.EventSink? = null
    
    // Download progress sink
    private var downloadProgressSink: EventChannel.EventSink? = null
    
    // Performance metrics
    private var inferenceStartTime: Long = 0
    private var tokenCount: Int = 0
    private var generationJob: Job? = null
    private var generationRequestId: String = ""
    private var loadingModel = false
    private var pendingStops = 0
    
    // Broadcast receiver for download progress
    private val downloadReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: android.content.Intent?) {
            mainHandler.post {
                downloadProgressSink?.success(ModelDownloadService.snapshot(this@MainActivity))
            }
        }
    }

    private var destroyed = false
    private val inferenceDispatcher = java.util.concurrent.Executors.newSingleThreadExecutor {
        runnable -> Thread(runnable, "vitt-inference")
    }.asCoroutineDispatcher()

    private fun <T> inboxOperation(result: MethodChannel.Result, code: String, work: () -> T) {
        NotificationInboxWorker.submit(work) { outcome ->
            if (!destroyed) outcome.fold({ result.success(it) }, { result.error(code, "Encrypted inbox retained for retry", null) })
        }
    }

    private fun flushTokenBatch() {
        val requestId = generationRequestId
        val batchText = synchronized(tokenBatch) {
            if (tokenBatch.isEmpty()) return
            val text = tokenBatch.joinToString("")
            tokenBatch.clear()
            text
        }
        mainHandler.post {
            if (!destroyed && generationRequestId == requestId) streamSink?.success(mapOf(
                "text" to batchText, "requestId" to requestId, "isDone" to false
            ))
        }
    }

    // ==================== Hardware Probe ====================

    data class HardwareProfile(
        val hasNpu: Boolean,
        val hasGpu: Boolean,
        val totalRamGb: Double,
        val cpuCores: Int,
        val optimalLlmBackend: String,
        val optimalEmbedBackend: String
    )

    private fun getPrefs(): SharedPreferences =
        applicationContext.getSharedPreferences("vitt_hardware_probe", Context.MODE_PRIVATE)

    @Suppress("DEPRECATION")
    private fun probeHardwareProfileSync(): HardwareProfile {
        val prefs = getPrefs()
        val cached = prefs.getString("optimal_llm_backend", null)
        if (cached != null) {
            val adjustedLlm = if (cached == "NPU") "GPU" else cached
            return HardwareProfile(
                hasNpu = prefs.getBoolean("has_npu", false),
                hasGpu = prefs.getBoolean("has_gpu", false),
                totalRamGb = prefs.getFloat("total_ram_gb", 4.0f).toDouble(),
                cpuCores = prefs.getInt("cpu_cores", 4),
                optimalLlmBackend = adjustedLlm,
                optimalEmbedBackend = prefs.getString("optimal_embed_backend", "CPU") ?: "CPU"
            )
        }

        val actManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo().also { actManager.getMemoryInfo(it) }
        val totalRamGb = memInfo.totalMem.toDouble() / (1024.0.pow(3))
        val cpuCores = Runtime.getRuntime().availableProcessors()

        // NPU probe via NNAPI device capability (Android Q+)
        val hasNpu = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

        // GPU probe — check OpenGL ES 3.1+ availability
        val hasGpu = try {
            val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val config = am.deviceConfigurationInfo
            config.reqGlEsVersion >= 0x30001
        } catch (e: Exception) {
            Log.w(TAG, "GPU detection failed: ${e.message}")
            false
        }

        // Decision logic
        // GPU is mature, highly stable, and extremely fast for edge LLM execution via LiteRT-LM.
        // NPU support is experimental and often blocks/hangs during initialization on non-Tensor/non-Pixel devices.
        val optimalLlm = when {
            hasGpu -> "GPU"
            else -> "CPU"
        }
        val optimalEmbed = "CPU"

        Log.d(TAG, "Hardware profile: NPU=$hasNpu GPU=$hasGpu RAM=${String.format("%.1f", totalRamGb)}GB Cores=$cpuCores → LLM=$optimalLlm Embed=$optimalEmbed")

        // Cache result
        prefs.edit().apply {
            putBoolean("has_npu", hasNpu)
            putBoolean("has_gpu", hasGpu)
            putFloat("total_ram_gb", totalRamGb.toFloat())
            putInt("cpu_cores", cpuCores)
            putString("optimal_llm_backend", optimalLlm)
            putString("optimal_embed_backend", optimalEmbed)
            apply()
        }

        return HardwareProfile(hasNpu, hasGpu, totalRamGb, cpuCores, optimalLlm, optimalEmbed)
    }

    private fun getModelFile(filename: String): File {
        val appLlmDir = File(applicationContext.filesDir, "llm")
        val appFile = File(appLlmDir, filename)
        if (appFile.exists()) return appFile
        
        val appFileDirect = File(applicationContext.filesDir, filename)
        if (appFileDirect.exists()) return appFileDirect

        val debugLlmDir = File("/data/local/tmp/llm/")
        val debugFile = File(debugLlmDir, filename)
        if (debugFile.exists()) return debugFile
        
        if (!appLlmDir.exists()) appLlmDir.mkdirs()
        return appFile
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vitt/privacy").setMethodCallHandler { call, result ->
            val prefs = getSharedPreferences("vitt_privacy", Context.MODE_PRIVATE)
            when (call.method) {
                "setOcrConsent" -> {
                    val allowed = call.argument<Boolean>("allowed") == true
                    if (prefs.edit().putBoolean("ocr_diagnostics", allowed).commit()) result.success(null)
                    else result.error("CONSENT_STORAGE", "Could not save OCR preference", null)
                }
                "initializeOcr" -> {
                    if (!prefs.getBoolean("ocr_diagnostics", false)) result.error("CONSENT_REQUIRED", "OCR diagnostics consent is required", null)
                    else {
                        com.google.mlkit.common.MlKit.initialize(applicationContext)
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        
        // Register broadcast receiver for download progress
        val filter = android.content.IntentFilter().apply {
            addAction(ModelDownloadService.BROADCAST_DOWNLOAD_PROGRESS)
            addAction(ModelDownloadService.BROADCAST_DOWNLOAD_COMPLETE)
            addAction(ModelDownloadService.BROADCAST_DOWNLOAD_ERROR)
        }
        androidx.core.content.ContextCompat.registerReceiver(
            this, downloadReceiver, filter, androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED
        )
        
        // ─── Download Progress Stream ────────────────────────────────
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/download_progress").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    downloadProgressSink = events
                    events?.success(ModelDownloadService.snapshot(this@MainActivity))
                }
                override fun onCancel(arguments: Any?) {
                    downloadProgressSink = null
                }
            }
        )
        
        // ─── AICore Stream Channel (LiteRT-LM Flow) ──────────────────
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AICORE_STREAM_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    streamSink = events
                }
                override fun onCancel(arguments: Any?) {
                    streamSink = null
                }
            }
        )

        // ─── Hardware Profile Channel ────────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/hardware_profile").setMethodCallHandler { call, result ->
            when (call.method) {
                "getHardwareProfile" -> {
                    mainScope.launch {
                        try {
                            val profile = withContext(Dispatchers.IO) { probeHardwareProfileSync() }
                            result.success(mapOf(
                                "hasNpu" to profile.hasNpu,
                                "hasGpu" to profile.hasGpu,
                                "totalRamGb" to profile.totalRamGb,
                                "cpuCores" to profile.cpuCores,
                                "optimalLlmBackend" to profile.optimalLlmBackend,
                                "optimalEmbedBackend" to profile.optimalEmbedBackend
                            ))
                        } catch (e: Exception) {
                            Log.e(TAG, "Hardware probe failed: ${e.message}")
                            result.success(mapOf(
                                "hasNpu" to false,
                                "hasGpu" to false,
                                "optimalLlmBackend" to "CPU",
                                "optimalEmbedBackend" to "CPU",
                                "error" to e.message
                            ))
                        }
                    }
                }
                "clearHardwareProbeCache" -> {
                    getPrefs().edit().clear().apply()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // ─── Model Download Channel ────────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/model_download").setMethodCallHandler { call, result ->
            when (call.method) {
                "startDownload" -> {
                    val url = call.argument<String>("url") ?: ""
                    val filename = call.argument<String>("filename") ?: ""
                    // StandardMessageCodec uses Integer below 2^31 and Long above it.
                    val size = call.argument<Number>("size")?.toLong() ?: 0L
                    
                    if (url.isEmpty() || filename.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    
                    val intent = Intent(this, ModelDownloadService::class.java).apply {
                        action = ModelDownloadService.ACTION_START_DOWNLOAD
                        putExtra(ModelDownloadService.EXTRA_MODEL_URL, url)
                        putExtra(ModelDownloadService.EXTRA_MODEL_FILENAME, filename)
                        putExtra(ModelDownloadService.EXTRA_MODEL_SIZE, size)
                        putExtra(ModelDownloadService.EXTRA_MODEL_SHA256, call.argument<String>("sha256"))
                        putExtra(ModelDownloadService.EXTRA_REQUEST_ID, call.argument<String>("request_id"))
                    }
                    try {
                        startService(intent)
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("DOWNLOAD_START", "Could not start the download. Keep VITT open and try again.", null)
                    }
                }
                "getState" -> result.success(ModelDownloadService.snapshot(this))
                "cancelDownload", "pauseDownload" -> {
                    val intent = Intent(this, ModelDownloadService::class.java).apply {
                        action = if (call.method == "pauseDownload") ModelDownloadService.ACTION_PAUSE_DOWNLOAD else ModelDownloadService.ACTION_CANCEL_DOWNLOAD
                        putExtra(ModelDownloadService.EXTRA_REQUEST_ID, call.argument<String>("request_id"))
                    }
                    startService(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // ─── AICore Native Channel (LiteRT-LM) ──────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AICORE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPackageName" -> result.success(applicationContext.packageName)
                "getBenchmarkSample" -> {
                    if (applicationContext.packageName != "com.vit.companion.benchmark") {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                    mainScope.launch {
                        val sample = withContext(Dispatchers.IO) {
                            val memory = android.os.Debug.MemoryInfo()
                            android.os.Debug.getMemoryInfo(memory)
                            val rss = File("/proc/self/status").useLines { lines ->
                                lines.firstOrNull { it.startsWith("VmRSS:") }?.split(Regex("\\s+"))?.getOrNull(1)?.toLongOrNull()
                            }
                            val power = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                            mapOf("pss_kb" to memory.totalPss, "rss_kb" to rss,
                                "cpu_ms" to android.os.Process.getElapsedCpuTime(),
                                "thermal_status" to if (Build.VERSION.SDK_INT >= 29) power.currentThermalStatus else null,
                                "page_size" to android.system.Os.sysconf(android.system.OsConstants._SC_PAGESIZE),
                                "manufacturer" to Build.MANUFACTURER, "model" to Build.MODEL,
                                "android_api" to Build.VERSION.SDK_INT)
                        }
                        result.success(sample)
                    }
                }
                "getAvailableModels" -> {
                    try {
                        val models = mutableListOf<String>()
                        val locations = listOf(
                            File(applicationContext.filesDir, "llm"),
                            applicationContext.filesDir,
                            File("/data/local/tmp/llm/")
                        )
                        
                        locations.forEach { dir ->
                            if (dir?.exists() == true && dir.isDirectory) {
                                dir.listFiles()?.forEach { file ->
                                    if (file.isFile && (file.name.endsWith(".task") || file.name.endsWith(".litertlm") || file.name.endsWith(".bin"))) {
                                        if (!models.contains(file.name)) models.add(file.name)
                                    }
                                }
                            }
                        }
                        result.success(models)
                    } catch (e: Exception) {
                        Log.e(TAG, "AICore: getAvailableModels failed: ${e.message}")
                        result.success(emptyList<String>())
                    }
                }
                "setModel" -> {
                    if (loadingModel || pendingStops > 0 || generationJob?.isActive == true) {
                        result.error("AI_BUSY", "Another model operation is running", null)
                        return@setMethodCallHandler
                    }
                    loadingModel = true
                    val filename = call.argument<String>("filename") ?: ""
                    var backendStr = call.argument<String>("preferredBackend") ?: "GPU"
                    val maxTokens = call.argument<Int>("maxTokens") ?: 1024
                    val temperature = call.argument<Double>("temperature") ?: 0.7
                    val topK = call.argument<Int>("topK") ?: 40
                    
                    // If caller requested 'GPU' (default), use hardware probe to pick optimal backend
                    if (backendStr.uppercase() == "GPU") {
                        val profile = probeHardwareProfileSync()
                        backendStr = profile.optimalLlmBackend
                        Log.d(TAG, "AICore: Hardware probe selected backend: $backendStr")
                    }
                    
                    // Store generation parameters for use in generateResponse
                    generationMaxTokens = maxTokens
                    generationTemperature = temperature
                    generationTopK = topK
                    
                    mainScope.launch {
                        try {
                            val loaded = withContext(inferenceDispatcher) {
                            val modelFile = getModelFile(filename)
                            if (modelFile.exists()) {
                                // Close existing resources
                                conversation?.close()
                                engine?.close()
                                engine = null
                                conversation = null
                                
                                // Check speculative decoding capability dynamically
                                var supportsSpeculativeDecoding = false
                                try {
                                    Capabilities(modelFile.absolutePath).use {
                                        supportsSpeculativeDecoding = it.hasSpeculativeDecodingSupport()
                                    }
                                } catch (e: Exception) {
                                    supportsSpeculativeDecoding = filename.lowercase().contains("gemma")
                                }
                                ExperimentalFlags.enableSpeculativeDecoding = supportsSpeculativeDecoding
                                
                                // Select execution backend. GPU/NPU delegates offload matrix computations.
                                // NPU mode utilizes NNAPI/NPU drivers where available for extreme efficiency.
                                val selectedBackend = when (backendStr.uppercase()) {
                                    "GPU" -> Backend.GPU()
                                    "NPU" -> Backend.NPU(nativeLibraryDir = applicationContext.applicationInfo.nativeLibraryDir)
                                    else -> Backend.CPU()
                                }
                                
                                // EngineConfig stores CacheDir for system prompt and KV cache reuse.
                                // LiteRT-LM runtime automatically enables Multi-Token Prediction (MTP)
                                // if the drafter metadata is packaged within the model file (e.g. gemma-4-E2B-it.litertlm).
                                val engineConfig = EngineConfig(
                                    modelPath = modelFile.absolutePath,
                                    backend = selectedBackend,
                                    cacheDir = applicationContext.cacheDir.path
                                )
                                
                                try {
                                    val newEngine = Engine(engineConfig)
                                    try { newEngine.initialize() } catch (error: Exception) { newEngine.close(); throw error }
                                    engine = newEngine
                                    // Apply generation parameters immediately so first-turn inference
                                    // honours temperature/topK without requiring a resetConversation call.
                                    conversation = engine?.createConversation(
                                        ConversationConfig(
                                            samplerConfig = SamplerConfig(
                                                topK = generationTopK,
                                                topP = 0.95,
                                                temperature = generationTemperature
                                            )
                                        )
                                    )
                                } catch (e: Exception) {
                                    // Backend rollback: if GPU/NPU fails, fall back to CPU
                                    if (selectedBackend !is Backend.CPU) {
                                        Log.w(TAG, "AICore: ${backendStr} init failed: ${e.message}. Rolling back to CPU...")
                                        val fallbackConfig = EngineConfig(
                                            modelPath = modelFile.absolutePath,
                                            backend = Backend.CPU(),
                                            cacheDir = applicationContext.cacheDir.path
                                        )
                                        val fallbackEngine = Engine(fallbackConfig)
                                        try { fallbackEngine.initialize() } catch (error: Exception) { fallbackEngine.close(); throw error }
                                        engine = fallbackEngine
                                        conversation = engine?.createConversation(
                                            ConversationConfig(
                                                samplerConfig = SamplerConfig(
                                                    topK = generationTopK,
                                                    topP = 0.95,
                                                    temperature = generationTemperature
                                                )
                                            )
                                        )
                                        Log.d(TAG, "AICore: CPU fallback successful")
                                    } else {
                                        throw e
                                    }
                                }
                                
                                Log.d(TAG, "AICore: LiteRT-LM initialized on $backendStr from ${modelFile.absolutePath} with maxTokens=$maxTokens, temp=$temperature, topK=$topK")
                                true
                            } else {
                                Log.e(TAG, "AICore setModel failed: File does not exist")
                                false
                            }
                            }
                            result.success(loaded)
                        } catch (e: Exception) {
                            Log.e(TAG, "AICore setModel failed")
                            withContext(NonCancellable + inferenceDispatcher) {
                                conversation?.close()
                                engine?.close()
                                engine = null
                                conversation = null
                            }
                            result.success(false)
                        } finally {
                            loadingModel = false
                        }
                    }
                }
                "ensureModelAvailable" -> result.success(engine != null && conversation != null)
                "checkDeviceHardwareSupport" -> {
                    try {
                        val actManager = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                        val memInfo = android.app.ActivityManager.MemoryInfo()
                        actManager.getMemoryInfo(memInfo)
                        val totalMemoryGb = memInfo.totalMem.toDouble() / (1024 * 1024 * 1024)
                        val availableMemoryGb = memInfo.availMem.toDouble() / (1024 * 1024 * 1024)
                        val cpuCores = Runtime.getRuntime().availableProcessors()
                        // Device must have at least 2 CPU cores and at least 2GB of total RAM to support on-device AI model execution.
                        val isSupported = totalMemoryGb >= 2.0 && cpuCores >= 2

                        // NPU detection via NNAPI device capability (Android Q+)
                        val hasNpu = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

                        // GPU detection via OpenGL ES 3.1+
                        @Suppress("DEPRECATION")
                        val hasGpu = try {
                            val config = actManager.deviceConfigurationInfo
                            config.reqGlEsVersion >= 0x30001
                        } catch (e: Exception) { false }

                        // Use cached probe result if available, otherwise default
                        val cachedLlmBackend = getPrefs().getString("optimal_llm_backend", null) ?: "CPU"

                        val hardwareInfo = mapOf(
                            "totalRamGb" to totalMemoryGb,
                            "availableRamGb" to availableMemoryGb,
                            "availableStorageBytes" to android.os.StatFs(filesDir.absolutePath).availableBytes,
                            "cpuCores" to cpuCores,
                            "isSupported" to isSupported,
                            "hasNpu" to hasNpu,
                            "hasGpu" to hasGpu,
                            "optimalLlmBackend" to cachedLlmBackend
                        )
                        result.success(hardwareInfo)
                    } catch (e: Exception) {
                        Log.e(TAG, "AICore checkDeviceHardwareSupport failed: ${e.message}")
                        result.success(mapOf("isSupported" to false, "error" to e.message))
                    }
                }
                "resetConversation" -> {
                    if (generationJob?.isActive == true || loadingModel || pendingStops > 0) {
                        result.error("AI_BUSY", "Another model operation is running", null)
                        return@setMethodCallHandler
                    }
                    val messagesList = call.argument<List<Map<String, Any>>>("messages") ?: emptyList()
                    loadingModel = true
                    mainScope.launch {
                        try {
                            val reset = withContext(inferenceDispatcher) {
                                conversation?.close()
                                conversation = null
                                val activeEngine = engine ?: return@withContext false
                                val initialMessages = messagesList.filter { it["role"] != "system" }.map { msg ->
                                    val text = msg["text"] as? String ?: ""
                                    if (msg["role"] == "user") Message.user(text) else Message.model(text)
                                }
                                val instruction = messagesList.filter { it["role"] == "system" }
                                    .joinToString("\n") { it["text"] as? String ?: "" }
                                conversation = activeEngine.createConversation(ConversationConfig(
                                    systemInstruction = if (instruction.isEmpty()) null else Contents.of(instruction),
                                    samplerConfig = SamplerConfig(topK = generationTopK, topP = 0.95, temperature = generationTemperature),
                                    initialMessages = initialMessages,
                                    maxOutputToken = generationMaxTokens.coerceIn(1, 1024)
                                ))
                                true
                            }
                            result.success(reset)
                        } catch (e: Exception) {
                            result.success(false)
                        } finally { loadingModel = false }
                    }
                }
                "unloadModel" -> {
                    pendingStops++
                    mainScope.launch {
                        try {
                        generationJob?.cancelAndJoin()
                        synchronized(tokenBatch) { tokenBatch.clear() }
                        withContext(inferenceDispatcher) {
                            conversation?.close()
                            conversation = null
                            engine?.close()
                            engine = null
                        }
                        generationRequestId = ""
                        if (!destroyed) result.success(true)
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            if (!destroyed) result.error("MODEL_UNLOAD_FAILED", "Model cleanup failed", null)
                        } finally { pendingStops-- }
                    }
                }
                "cancelGeneration" -> {
                    pendingStops++
                    mainScope.launch {
                        try {
                        generationJob?.cancelAndJoin()
                        generationRequestId = ""
                        mainHandler.removeCallbacks(batchFlushRunnable)
                        synchronized(tokenBatch) { tokenBatch.clear() }
                        // Cancelled native turns must not remain in the next conversation.
                        withContext(inferenceDispatcher) { conversation?.close(); conversation = null }
                        if (!destroyed) result.success(true)
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            if (!destroyed) result.error("MODEL_CANCEL_FAILED", "Conversation cleanup failed", null)
                        } finally { pendingStops-- }
                    }
                }
                "generateResponse" -> {
                    if (generationJob?.isActive == true || loadingModel || pendingStops > 0) {
                        result.error("AI_BUSY", "Another model operation is running", null)
                        return@setMethodCallHandler
                    }
                    val requestId = call.argument<String>("requestId") ?: ""
                    generationRequestId = requestId
                    synchronized(tokenBatch) { tokenBatch.clear() }

                    val prompt = (call.argument<String>("prompt") ?: "").take(16000)
                    val isStreaming = call.argument<Boolean>("stream") ?: false
                    val maxTokens = call.argument<Int>("maxTokens") ?: 1024
                    val temperature = call.argument<Double>("temperature") ?: 0.7
                    val topK = call.argument<Int>("topK") ?: 40
                    
                    generationJob = mainScope.launch {
                        var replied = false
                        try {
                            val currentEngine = engine
                            if (currentEngine == null) {
                                result.success("Error: Model not loaded.")
                                return@launch
                            }
                            
                            // Reuse existing conversation to preserve KV cache across turns.
                            // Dart calls resetConversation to seed history; generateResponse only sends new turn.
                            val activeConv = withContext(inferenceDispatcher) { conversation ?: currentEngine.createConversation() }
                            conversation = activeConv
                            
                            // Start performance tracking
                            inferenceStartTime = System.currentTimeMillis()
                            tokenCount = 0
                            
                            if (isStreaming) {
                                result.success("streaming_started")
                                replied = true
                                // Offload heavy model inference / token collection to background IO thread
                                withContext(inferenceDispatcher) {
                                    try {
                                        activeConv.sendMessageAsync(prompt, maxOutputToken = maxTokens.coerceIn(1, 1024)).collect { msg ->
                                            val token = msg.toString()
                                            tokenCount++
                                            
                                            // Batch tokens for reduced IPC overhead (flush more frequently for snappier UI)
                                            synchronized(tokenBatch) {
                                                tokenBatch.add(token)
                                                if (tokenBatch.size >= 3 || tokenCount % 5 == 0) {
                                                    mainHandler.removeCallbacks(batchFlushRunnable)
                                                    mainHandler.post(batchFlushRunnable)
                                                }
                                            }
                                        }
                                        
                                        // Flush any remaining tokens
                                        synchronized(tokenBatch) {
                                            mainHandler.removeCallbacks(batchFlushRunnable)
                                            flushTokenBatch()
                                        }
                                        
                                        // Send completion signal with performance metrics
                                        val elapsedMs = System.currentTimeMillis() - inferenceStartTime

                                        
                                        mainHandler.post {
                                            if (!destroyed && generationRequestId == requestId) streamSink?.success(mapOf(
                                                "text" to "",
                                                "isDone" to true,
                                                "requestId" to requestId,
                                                "chunkCount" to tokenCount,
                                                "elapsedMs" to elapsedMs
                                            ))
                                        }
                                    } catch (e: CancellationException) {
                                        throw e
                                    } catch (e: Exception) {
                                        synchronized(tokenBatch) { tokenBatch.clear() }
                                        Log.e(TAG, "AICore streaming failed")
                                        mainHandler.post { 
                                            if (generationRequestId == requestId && !destroyed) streamSink?.success(mapOf("requestId" to requestId, "error" to "generation_failed", "isDone" to true))
                                        }
                                    }
                                }
                            } else {
                                Log.d(TAG, "AICore: generating synchronous response...")
                                val response: String = withContext(inferenceDispatcher) {
                                    try {
                                        val startTime = System.currentTimeMillis()
                                        val response = activeConv.sendMessage(prompt, maxOutputToken = maxTokens.coerceIn(1, 1024)).toString()
                                        val elapsedMs = System.currentTimeMillis() - startTime
                                        Log.d(TAG, "AICore: Sync generation completed in ${elapsedMs}ms")
                                        response
                                    } catch (e: Exception) {
                                        Log.e(TAG, "AICore sync generation failed: ${e.message}")
                                        "Error: ${e.message}"
                                    }
                                }
                                result.success(response)
                            }
                        } catch (e: Exception) {
                            Log.e(TAG, "AICore generation failed: ${e.message}")
                            if (!replied && !destroyed) result.success("Error: Response stopped.")
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }


        // ─── Notification Listener method channel ───────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIF_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isListenerEnabled" -> {
                    val enabled = TransactionNotificationListener.isListenerEnabled(applicationContext)
                    result.success(enabled)
                }
                "openListenerSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to open listener settings: ${e.message}")
                        result.success(false)
                    }
                }
                "rebindListener" -> {
                    try {
                        TransactionNotificationListener.checkAndRebind(applicationContext)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "rebindListener failed: ${e.message}")
                        result.success(false)
                    }
                }
                "getBufferedNotifications" -> inboxOperation(result, "INBOX_UNAVAILABLE") {
                    EncryptedNotificationInbox.peek(applicationContext)
                }
                "acknowledgeNotification" -> {
                    val id = call.argument<String>("event_id")
                    if (id.isNullOrEmpty()) result.error("INBOX_ACK_FAILED", "Missing event ID", null)
                    else inboxOperation(result, "INBOX_ACK_FAILED") {
                        EncryptedNotificationInbox.acknowledge(applicationContext, id)
                        true
                    }
                }
                "getCaptureStatus" -> inboxOperation(result, "INBOX_UNAVAILABLE") {
                    TransactionNotificationListener.status(applicationContext)
                }
                "setCaptureConsent" -> {
                    val allowed = call.argument<Boolean>("allowed") == true
                    if (!allowed) NotificationInboxWorker.invalidateCapture()
                    inboxOperation(result, "CONSENT_ERROR") {
                        TransactionNotificationListener.setCaptureAllowed(applicationContext, allowed)
                        true
                    }
                }
                "setCaptureSource" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    val enabled = call.argument<Boolean>("enabled") == true
                    if (!enabled) NotificationInboxWorker.invalidateCapture()
                    inboxOperation(result, "SOURCE_ERROR") {
                        TransactionNotificationListener.setSourceEnabled(applicationContext, pkg, enabled)
                        true
                    }
                }
                "clearInboxForDeletion" -> {
                    NotificationInboxWorker.invalidateCapture()
                    inboxOperation(result, "INBOX_DELETE_FAILED") {
                        TransactionNotificationListener.setCaptureAllowed(applicationContext, false)
                        EncryptedNotificationInbox.clear(applicationContext)
                        true
                    }
                }
                else -> result.notImplemented()
            }
        }

        // ─── Notification event stream ──────────────────────────────────
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIF_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    TransactionNotificationListener.eventSink = events
                    Log.d(TAG, "Notification event stream opened")
                    // Queue behind capture/ack/deletion; replay never removes records.
                    val epoch = NotificationInboxWorker.captureEpoch()
                    NotificationInboxWorker.submit({ EncryptedNotificationInbox.peek(applicationContext) }) { outcome ->
                        if (!destroyed && TransactionNotificationListener.eventSink === events &&
                            NotificationInboxWorker.isCurrent(epoch) && TransactionNotificationListener.captureAllowed(applicationContext)) {
                            outcome.getOrNull()?.forEach { payload -> events?.success(payload) }
                        }
                        if (outcome.isFailure) Log.e(TAG, "Encrypted inbox replay failed; retained for retry")
                    }

                }
                override fun onCancel(arguments: Any?) {
                    TransactionNotificationListener.eventSink = null
                    Log.d(TAG, "Notification event stream closed")
                }
            }
        )

        // ─── PDF Renderer Method Channel ──────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/pdf_renderer").setMethodCallHandler { call, result ->
            when (call.method) {
                "renderPdfToImages" -> {
                    val pdfPath = call.argument<String>("pdfPath") ?: ""
                    if (pdfPath.isEmpty()) {
                        result.success(emptyList<String>())
                        return@setMethodCallHandler
                    }
                    mainScope.launch {
                        val paths = withContext(Dispatchers.IO) {
                            renderPdfToImages(pdfPath)
                        }
                        result.success(paths)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // ─── Contact Picker Method Channel ──────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/contact_picker").setMethodCallHandler { call, result ->
            when (call.method) {
                "pickContact" -> {
                    try {
                        contactResult = result
                        val intent = Intent(Intent.ACTION_PICK, android.provider.ContactsContract.CommonDataKinds.Phone.CONTENT_URI)
                        startActivityForResult(intent, CONTACT_PICKER_REQUEST)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to launch contact picker: ${e.message}")
                        result.success(null)
                        contactResult = null
                    }
                }
                else -> result.notImplemented()
            }
        }

        // ─── App Widget Method Channel ──────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vitt/app_widget").setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val spentToday = call.argument<String>("spentToday") ?: "₹ 0"
                    val safeBudget = call.argument<String>("safeBudget") ?: "₹ --"
                    try {
                        VittAppWidgetProvider.updateAllWidgets(applicationContext, spentToday, safeBudget)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Error updating app widget: ${e.message}")
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }


    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == CONTACT_PICKER_REQUEST) {
            if (resultCode == android.app.Activity.RESULT_OK && data != null && data.data != null) {
                try {
                    val contactUri = data.data!!
                    val cursor = contentResolver.query(
                        contactUri,
                        arrayOf(
                            android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                            android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER
                        ),
                        null, null, null
                    )
                    if (cursor != null && cursor.moveToFirst()) {
                        val nameIndex = cursor.getColumnIndex(android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                        val numberIndex = cursor.getColumnIndex(android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER)
                        val name = if (nameIndex >= 0) cursor.getString(nameIndex) ?: "" else ""
                        val phone = if (numberIndex >= 0) cursor.getString(numberIndex) ?: "" else ""
                        cursor.close()
                        contactResult?.success(mapOf("name" to name, "phone" to phone))
                    } else {
                        cursor?.close()
                        contactResult?.success(null)
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error resolving contact: ${e.message}")
                    contactResult?.success(null)
                }
            } else {
                contactResult?.success(null)
            }
            contactResult = null
        }
    }

    private fun renderPdfToImages(pdfPath: String): List<String> {
        val imagePaths = mutableListOf<String>()
        try {
            val file = File(pdfPath)
            if (!file.exists()) return emptyList()

            val pfd = android.os.ParcelFileDescriptor.open(file, android.os.ParcelFileDescriptor.MODE_READ_ONLY)
            val renderer = android.graphics.pdf.PdfRenderer(pfd)
            val pageCount = renderer.pageCount

            val cacheDir = applicationContext.cacheDir
            for (i in 0 until pageCount) {
                val page = renderer.openPage(i)
                val width = page.width * 2
                val height = page.height * 2
                val bitmap = android.graphics.Bitmap.createBitmap(width, height, android.graphics.Bitmap.Config.ARGB_8888)
                
                val canvas = android.graphics.Canvas(bitmap)
                canvas.drawColor(android.graphics.Color.WHITE)
                
                page.render(bitmap, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                page.close()

                val tempFile = File(cacheDir, "pdf_page_${System.currentTimeMillis()}_$i.png")
                val fos = java.io.FileOutputStream(tempFile)
                bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 90, fos)
                fos.flush()
                fos.close()
                bitmap.recycle()

                imagePaths.add(tempFile.absolutePath)
            }
            renderer.close()
            pfd.close()
        } catch (e: Exception) {
            Log.e(TAG, "Error rendering PDF to images: ${e.message}")
        }
        return imagePaths
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(downloadReceiver)
        } catch (e: Exception) {
            // Receiver not registered
        }
        destroyed = true
        streamSink = null
        TransactionNotificationListener.eventSink = null
        mainHandler.removeCallbacks(batchFlushRunnable)
        generationRequestId = ""
        val outstanding = mainScope.coroutineContext[Job]?.children?.toList() ?: emptyList()
        mainScope.cancel()
        CoroutineScope(inferenceDispatcher).launch {
            try {
                outstanding.joinAll()
                conversation?.close()
                engine?.close()
                conversation = null
                engine = null
            } finally { inferenceDispatcher.close() }
        }
        super.onDestroy()
    }
}
