package com.vit.companion

import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/** Process-owned queue: capture, replay, ack and deletion use the same ordering.
 * Tasks accepted before listener destruction can finish durable persistence. */
object NotificationInboxWorker {
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "vitt-notification-inbox").apply { isDaemon = true }
    }
    private val main = Handler(Looper.getMainLooper())
    private val epoch = AtomicLong(0)
    fun captureEpoch(): Long = epoch.get()
    fun invalidateCapture() { epoch.incrementAndGet() }
    fun isCurrent(value: Long): Boolean = epoch.get() == value
    fun <T> submit(work: () -> T, done: (Result<T>) -> Unit) {
        executor.execute {
            val outcome = runCatching(work)
            main.post { done(outcome) }
        }
    }
}
