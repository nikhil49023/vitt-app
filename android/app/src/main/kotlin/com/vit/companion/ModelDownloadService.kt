package com.vit.companion

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.*
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

class ModelDownloadService : Service() {
    private val TAG = "ModelDownloadService"
    private val CHANNEL_ID = "vitt_model_download"
    private val NOTIFICATION_ID = 1001
    private val serviceScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var downloadJob: Job? = null

    companion object {
        const val ACTION_START_DOWNLOAD = "com.vitt.START_DOWNLOAD"
        const val ACTION_CANCEL_DOWNLOAD = "com.vitt.CANCEL_DOWNLOAD"
        const val EXTRA_MODEL_URL = "model_url"
        const val EXTRA_MODEL_FILENAME = "model_filename"
        const val EXTRA_MODEL_SIZE = "model_size"
        
        // Broadcast actions for Dart
        const val BROADCAST_DOWNLOAD_PROGRESS = "com.vitt.DOWNLOAD_PROGRESS"
        const val BROADCAST_DOWNLOAD_COMPLETE = "com.vitt.DOWNLOAD_COMPLETE"
        const val BROADCAST_DOWNLOAD_ERROR = "com.vitt.DOWNLOAD_ERROR"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_ERROR = "error"
        const val EXTRA_FILENAME = "filename"
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START_DOWNLOAD -> {
                val url = intent.getStringExtra(EXTRA_MODEL_URL) ?: ""
                val filename = intent.getStringExtra(EXTRA_MODEL_FILENAME) ?: ""
                val size = intent.getLongExtra(EXTRA_MODEL_SIZE, 0)
                
                if (url.isNotEmpty() && filename.isNotEmpty()) {
                    startDownload(url, filename, size)
                } else {
                    stopSelf()
                }
            }
            ACTION_CANCEL_DOWNLOAD -> {
                downloadJob?.cancel()
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Model Downloads",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Shows model download progress"
            setShowBadge(false)
        }
        val notificationManager = getSystemService(NotificationManager::class.java)
        notificationManager.createNotificationChannel(channel)
    }

    private fun getCancelPendingIntent(): PendingIntent {
        val cancelIntent = Intent(this, ModelDownloadService::class.java).apply {
            action = ACTION_CANCEL_DOWNLOAD
        }
        return PendingIntent.getService(
            this, 1, cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun getOpenActivityPendingIntent(): PendingIntent {
        val notificationIntent = Intent(this, MainActivity::class.java)
        return PendingIntent.getActivity(
            this, 0, notificationIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun buildDownloadNotification(progress: Int, speed: String, isPreparing: Boolean = false): Notification {
        val contentText = if (isPreparing) {
            "Preparing neural weights..."
        } else {
            "Syncing private neural weights • $speed"
        }
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Vitt AI Offline Core")
            .setContentText(contentText)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setContentIntent(getOpenActivityPendingIntent())
            .setProgress(100, progress, isPreparing)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Cancel", getCancelPendingIntent())
            .setColor(0xFF2EC4B6.toInt())
            .build()
    }

    private fun startForegroundNotification(contentText: String) {
        val notification = buildDownloadNotification(0, "", isPreparing = true)
        startForeground(NOTIFICATION_ID, notification)
    }

    private fun updateNotification(progress: Int, speed: String) {
        val notification = buildDownloadNotification(progress, speed)
        val notificationManager = getSystemService(NotificationManager::class.java)
        notificationManager.notify(NOTIFICATION_ID, notification)
    }

    private fun startDownload(url: String, filename: String, expectedSize: Long) {
        downloadJob = serviceScope.launch {
            var connection: HttpURLConnection? = null
            var tempFile: File? = null
            try {
                Log.d(TAG, "Starting download: $filename from $url")
                
                val downloadDir = File(filesDir, "llm")
                if (!downloadDir.exists()) downloadDir.mkdirs()
                
                // Clean up old OTA model files to free disk space
                downloadDir.listFiles()?.forEach { oldFile ->
                    if (oldFile.name != filename && oldFile.name != "$filename.tmp") {
                        Log.d(TAG, "Deleting old OTA model file: ${oldFile.name}")
                        oldFile.delete()
                    }
                }
                
                val outputFile = File(downloadDir, filename)
                tempFile = File(downloadDir, "$filename.tmp")
                
                // Check if already downloaded
                if (outputFile.exists() && outputFile.length() >= expectedSize * 0.9) {
                    sendBroadcast(Intent(BROADCAST_DOWNLOAD_COMPLETE).apply {
                        putExtra(EXTRA_FILENAME, filename)
                    })
                    stopSelf()
                    return@launch
                }

                var currentUrl = url
                var redirectCount = 0
                val maxRedirects = 5
                var responseCode = -1

                while (redirectCount < maxRedirects) {
                    val conn = URL(currentUrl).openConnection() as HttpURLConnection
                    conn.connectTimeout = 30000
                    conn.readTimeout = 60000
                    conn.instanceFollowRedirects = true
                    conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Mobile Safari/537.36")
                    
                    connection = conn
                    responseCode = conn.responseCode
                    Log.d(TAG, "Response code: $responseCode for URL: $currentUrl")

                    if (responseCode == HttpURLConnection.HTTP_MOVED_TEMP || 
                        responseCode == HttpURLConnection.HTTP_MOVED_PERM || 
                        responseCode == 303 || responseCode == 307 || responseCode == 308) {
                        
                        val newUrl = conn.getHeaderField("Location")
                        conn.disconnect()
                        if (newUrl == null) {
                            throw Exception("Redirect Location header is missing")
                        }
                        currentUrl = newUrl
                        redirectCount++
                    } else {
                        break
                    }
                }

                if (redirectCount >= maxRedirects) {
                    throw Exception("Too many redirects")
                }

                if (responseCode != HttpURLConnection.HTTP_OK) {
                    throw Exception("Server returned HTTP response code: $responseCode for URL: $currentUrl")
                }

                val totalBytes = connection!!.contentLength.toLong().coerceAtLeast(expectedSize)
                val inputStream = connection!!.inputStream
                val outputStream = FileOutputStream(tempFile)

                val buffer = ByteArray(8192)
                var totalRead = 0L
                var lastProgressUpdate = 0L
                val startTime = System.currentTimeMillis()

                while (isActive) {
                    val bytesRead = inputStream.read(buffer)
                    if (bytesRead == -1) break
                    
                    outputStream.write(buffer, 0, bytesRead)
                    totalRead += bytesRead

                    val currentTime = System.currentTimeMillis()
                    if (currentTime - lastProgressUpdate > 500) { // Update every 500ms
                        val progress = if (totalBytes > 0) (totalRead * 100 / totalBytes).toInt() else 0
                        val elapsed = (currentTime - startTime) / 1000.0
                        val speedBytesPerSec = if (elapsed > 0) totalRead / elapsed else 0.0
                        val speedMB = speedBytesPerSec / (1024 * 1024)
                        
                        updateNotification(progress, "%.1f MB/s".format(speedMB))
                        
                        // Broadcast to Dart
                        sendBroadcast(Intent(BROADCAST_DOWNLOAD_PROGRESS).apply {
                            putExtra(EXTRA_PROGRESS, progress.toFloat() / 100f)
                            putExtra(EXTRA_FILENAME, filename)
                        })
                        
                        lastProgressUpdate = currentTime
                    }
                }

                outputStream.flush()
                outputStream.close()
                inputStream.close()

                // Rename temp file to final
                if (outputFile.exists()) outputFile.delete()
                tempFile?.renameTo(outputFile)

                Log.d(TAG, "Download complete: $filename (${outputFile.length()} bytes)")
                
                sendBroadcast(Intent(BROADCAST_DOWNLOAD_COMPLETE).apply {
                    putExtra(EXTRA_FILENAME, filename)
                })
                stopSelf()

            } catch (e: CancellationException) {
                Log.d(TAG, "Download cancelled: $filename")
                tempFile?.delete()
                stopSelf()
            } catch (e: Exception) {
                Log.e(TAG, "Download failed: ${e.message}")
                File(filesDir, "llm/$filename.tmp").delete()
                
                sendBroadcast(Intent(BROADCAST_DOWNLOAD_ERROR).apply {
                    putExtra(EXTRA_ERROR, e.message ?: "Unknown error")
                    putExtra(EXTRA_FILENAME, filename)
                })
                stopSelf()
            } finally {
                connection?.disconnect()
            }
        }
    }

    override fun onDestroy() {
        downloadJob?.cancel()
        serviceScope.cancel()
        super.onDestroy()
    }
}
