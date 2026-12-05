package com.vit.companion

import android.app.*
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.io.IOException
import java.io.EOFException

/** One durable, resumable installer. Installation is distinct from runtime readiness. */
class ModelDownloadService : Service() {
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var job: Job? = null
    @Volatile private var connection: HttpURLConnection? = null
    @Volatile private var stopState = "paused"
    private val commands = Channel<Pair<Intent, Int>>(Channel.UNLIMITED)
    @Volatile private var latestStartId = 0
    private var requestId = ""
    @Volatile private var latestRequestId = ""

    companion object {
        const val ACTION_START_DOWNLOAD = "com.vitt.START_DOWNLOAD"
        const val ACTION_CANCEL_DOWNLOAD = "com.vitt.CANCEL_DOWNLOAD"
        const val ACTION_PAUSE_DOWNLOAD = "com.vitt.PAUSE_DOWNLOAD"
        const val EXTRA_MODEL_URL = "model_url"
        const val EXTRA_MODEL_FILENAME = "model_filename"
        const val EXTRA_MODEL_SIZE = "model_size"
        const val EXTRA_MODEL_SHA256 = "model_sha256"
        const val EXTRA_REQUEST_ID = "request_id"
        const val BROADCAST_DOWNLOAD_PROGRESS = "com.vitt.DOWNLOAD_PROGRESS"
        const val BROADCAST_DOWNLOAD_COMPLETE = "com.vitt.DOWNLOAD_COMPLETE"
        const val BROADCAST_DOWNLOAD_ERROR = "com.vitt.DOWNLOAD_ERROR"
        private const val PREFS = "model_install_v1"
        private const val CHANNEL = "vitt_model_download"
        private const val NOTIFICATION = 1001
        @Volatile private var running = false

        fun snapshot(context: Context): Map<String, Any> {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val saved = prefs.getString("state", "cancelled")!!
            val filename = prefs.getString("filename", "").orEmpty()
            val total = prefs.getLong("total", 0)
            val target = File(context.filesDir, "llm/$filename")
            val missingInstalledFile = saved == "installed" && (!target.exists() || target.length() != total)
            val state = when {
                missingInstalledFile -> "cancelled"
                !running && saved in setOf("checking", "downloading", "verifying") -> "paused"
                else -> saved
            }
            val bytes = if (missingInstalledFile) 0L else prefs.getLong("bytes", 0)
            return mapOf("state" to state, "filename" to prefs.getString("filename", "")!!,
                "request_id" to prefs.getString("request_id", "")!!,
                "bytes" to bytes, "total" to total, "error" to prefs.getString("error", "")!!,
                "progress" to if (total > 0) (bytes.toDouble() / total).coerceIn(0.0, 0.98) else 0.0)
        }

        fun publish(context: Context, state: String, filename: String, bytes: Long, total: Long, error: String = "", requestId: String = "") {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("state", state).putString("filename", filename)
                .putLong("bytes", bytes).putLong("total", total).putString("error", error)
                .putString("request_id", requestId).commit()
            context.sendBroadcast(Intent(BROADCAST_DOWNLOAD_PROGRESS).setPackage(context.packageName))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        // Commands are processed in order; a cancelled worker finishes before
        // another can touch the same partial file, connection or foreground service.
        scope.launch { for ((intent, id) in commands) handleCommand(intent, id) }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) return START_NOT_STICKY
        val requested = intent.getStringExtra(EXTRA_REQUEST_ID)
        if (intent.action != ACTION_START_DOWNLOAD && requested != null && requested != latestRequestId && requested != snapshot(this)["request_id"]) {
            return START_NOT_STICKY
        }
        latestStartId = startId
        if (intent.action == ACTION_START_DOWNLOAD) {
            latestRequestId = requested ?: "native-$startId"
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "Model downloads", NotificationManager.IMPORTANCE_LOW))
            // Plain (non-foreground) service: the status notification is best effort,
            // and progress survives in the partial file if Android stops the service.
            runCatching { manager.notify(NOTIFICATION, notification("Checking model", 0)) }
        }
        commands.trySend(intent to startId)
        return START_NOT_STICKY
    }

    private suspend fun handleCommand(intent: Intent, startId: Int) {
        when (intent.action) {
            ACTION_START_DOWNLOAD -> {
                stopState = "paused"
                job?.cancel()
                connection?.disconnect()
                job?.join()
                requestId = intent.getStringExtra(EXTRA_REQUEST_ID) ?: "native-$startId"
                val url = intent.getStringExtra(EXTRA_MODEL_URL).orEmpty()
                val filename = intent.getStringExtra(EXTRA_MODEL_FILENAME).orEmpty()
                val size = intent.getLongExtra(EXTRA_MODEL_SIZE, 0)
                val sha = intent.getStringExtra(EXTRA_MODEL_SHA256).orEmpty()
                val uri = runCatching { URL(url) }.getOrNull()
                if (uri?.protocol != "https" || (uri.host != "huggingface.co" && !uri.host.endsWith(".huggingface.co")) ||
                    !Regex("[A-Za-z0-9_.-]+").matches(filename) || size <= 0 ||
                    !Regex("[a-f0-9]{64}").matches(sha) || !url.contains("/resolve/")) {
                    publish(this, "failed", filename, 0, size, "Invalid model manifest", requestId)
                    finish(startId)
                    return
                }
                running = true
                stopState = "paused"
                job = scope.launch { install(url, filename, size, sha, startId) }
            }
            ACTION_PAUSE_DOWNLOAD, ACTION_CANCEL_DOWNLOAD -> {
                val requested = intent.getStringExtra(EXTRA_REQUEST_ID)
                if (requested != null && requested != requestId && requested != snapshot(this)["request_id"]) return
                stopState = if (intent.action == ACTION_CANCEL_DOWNLOAD) "cancelled" else "paused"
                if (job?.isActive == true) {
                    job?.cancel()
                    connection?.disconnect()
                }
                job?.join()
                val state = snapshot(this)
                if (stopState == "cancelled") {
                    val name = state["filename"] as String
                    if (Regex("[A-Za-z0-9_.-]+").matches(name)) File(filesDir, "llm/$name.part").delete()
                }
                publish(this, stopState, state["filename"] as String, state["bytes"] as Long, state["total"] as Long, requestId = state["request_id"] as String)
                finish(startId)
            }
        }
    }

    private fun finish(startId: Int) {
        if (latestStartId != startId) return
        running = false
        getSystemService(NotificationManager::class.java).cancel(NOTIFICATION)
        stopSelfResult(startId)
    }

    private fun notification(text: String, progress: Int): Notification {
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val pause = PendingIntent.getService(this, 1, Intent(this, ModelDownloadService::class.java).setAction(ACTION_PAUSE_DOWNLOAD), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        return NotificationCompat.Builder(this, CHANNEL).setContentTitle("VITT · On-device AI")
            .setContentText(text).setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open)
            .setProgress(100, progress, progress == 0).addAction(0, "Pause", pause).build()
    }

    private suspend fun verify(file: File, size: Long, sha: String): Boolean {
        if (!file.exists() || file.length() != size) return false
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                currentCoroutineContext().ensureActive()
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) } == sha
    }

    private suspend fun install(url: String, filename: String, size: Long, sha: String, startId: Int) {
        val directory = File(filesDir, "llm").apply { mkdirs() }
        val target = File(directory, filename)
        val partial = File(directory, "$filename.part")
        try {
            publish(this, "checking", filename, partial.length(), size, requestId = requestId)
            if (!verify(target, size, sha)) {
                if (partial.length() > size) check(partial.delete())
                var offset = partial.length()
                if (directory.usableSpace < size - offset + 64L * 1024 * 1024) error("Not enough free storage. Free space and retry.")
                var attempts = 0
                while (partial.length() < size) {
                    offset = partial.length()
                    try {
                    var currentUrl = URL(url)
                    var conn: HttpURLConnection? = null
                    for (redirect in 0..8) {
                        currentCoroutineContext().ensureActive()
                        conn = currentUrl.openConnection() as HttpURLConnection
                        connection = conn
                        conn.connectTimeout = 30_000
                        conn.readTimeout = 30_000
                        conn.instanceFollowRedirects = false
                        conn.setRequestProperty("Accept-Encoding", "identity")
                        if (offset > 0) conn.setRequestProperty("Range", "bytes=$offset-")
                        val status = conn.responseCode
                        if (status in listOf(301, 302, 303, 307, 308)) {
                            val next = URL(currentUrl, conn.getHeaderField("Location") ?: error("Missing redirect"))
                            check(next.protocol == "https") { "Insecure model redirect" }
                            conn.disconnect()
                            currentUrl = next
                            if (redirect == 8) error("Too many model redirects")
                        } else break
                    }
                    val active = conn ?: error("Could not connect")
                    offset = ModelDownloadResponse.resumeOffset(active.responseCode,
                        active.getHeaderField("Content-Range"), offset, size)
                    active.inputStream.use { input ->
                        FileOutputStream(partial, offset > 0).use { output ->
                            val buffer = ByteArray(64 * 1024)
                            var bytes = offset
                            var last = 0L
                            while (true) {
                                currentCoroutineContext().ensureActive()
                                val read = input.read(buffer)
                                if (read < 0) break
                                output.write(buffer, 0, read)
                                bytes += read
                                check(bytes <= size) { "Model exceeds expected size" }
                                val now = System.currentTimeMillis()
                                if (now - last > 750) {
                                    publish(this, "downloading", filename, bytes, size, requestId = requestId)
                                    getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification("Downloading model", (bytes * 100 / size).toInt()))
                                    last = now
                                }
                            }
                            output.fd.sync()
                            if (bytes < size) throw EOFException("Download interrupted")
                        }
                    }
                    } catch (error: IOException) {
                    if (++attempts >= 3) throw error
                    currentCoroutineContext().ensureActive()
                    publish(this, "downloading", filename, partial.length(), size,
                        "Connection interrupted. Retrying…", requestId)
                    delay(attempts * 1000L)
                    } finally {
                    connection?.disconnect()
                    connection = null
                    }
                }
                publish(this, "verifying", filename, partial.length(), size, requestId = requestId)
                if (!verify(partial, size, sha)) {
                    partial.delete()
                    error("Model checksum verification failed. Retry the download.")
                }
                currentCoroutineContext().ensureActive()
                // Same filesystem rename atomically replaces only this model after verification.
                android.system.Os.rename(partial.absolutePath, target.absolutePath)
            }
            publish(this, "installed", filename, size, size, requestId = requestId)
        } catch (e: Exception) {
            if (currentCoroutineContext().isActive) Log.w("VittModelDownload", "Model installation failed for $filename", e)
            if (!currentCoroutineContext().isActive) {
                if (stopState == "cancelled") partial.delete()
                if (latestStartId == startId) publish(this, stopState, filename, partial.length(), size, requestId = requestId)
            } else publish(this, "failed", filename, partial.length(), size,
                if (e is IOException) "Could not reach the model host. Check VITT's internet access, Wi-Fi or mobile data, then resume. Downloaded progress is kept."
                else e.message ?: "Model installation failed", requestId)
        } finally {
            connection?.disconnect()
            connection = null
            finish(startId)
        }
    }

    override fun onDestroy() {
        getSystemService(NotificationManager::class.java).cancel(NOTIFICATION)
        job?.cancel()
        connection?.disconnect()
        scope.cancel()
        running = false
        super.onDestroy()
    }
}
