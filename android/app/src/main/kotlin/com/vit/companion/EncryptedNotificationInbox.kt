package com.vit.companion

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONArray
import org.json.JSONObject

/** Persist-before-delivery inbox. Ciphertext is atomically replaced and never
 * silently reset when authentication, storage, or migration fails. */
object EncryptedNotificationInbox {
    private const val KEY_ALIAS = "vitt.notification.inbox.v1"
    private const val MAX_ROWS = 500
    @Volatile private var pendingCount: Int? = null
    private fun file(context: Context) = AtomicFile(File(context.noBackupFilesDir, "notification-inbox.enc"))
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    private fun read(context: Context): JSONArray {
        val target = file(context)
        if (!target.baseFile.exists()) return JSONArray()
        val encrypted = target.readFully()
        require(encrypted.size > 12) { "Invalid encrypted inbox" }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, encrypted.copyOfRange(0, 12)))
        return JSONArray(String(cipher.doFinal(encrypted.copyOfRange(12, encrypted.size)), Charsets.UTF_8))
    }
    private fun write(context: Context, rows: JSONArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val encrypted = cipher.iv + cipher.doFinal(rows.toString().toByteArray(Charsets.UTF_8))
        val target = file(context)
        val stream = target.startWrite()
        try {
            stream.write(encrypted)
            target.finishWrite(stream)
        } catch (error: Exception) {
            target.failWrite(stream)
            throw error
        }
    }
    fun identify(payload: JSONObject): String {
        if (!payload.has("event_id")) {
            val identity = listOf(payload.optString("notification_key"), payload.optString("package"), payload.optLong("timestamp").toString(), payload.optString("title"), payload.optString("text")).joinToString("\u0000")
            payload.put("event_id", MessageDigest.getInstance("SHA-256").digest(identity.toByteArray()).joinToString("") { "%02x".format(it) })
        }
        return payload.getString("event_id")
    }
    @Synchronized private fun migrate(context: Context) {
        val prefs = context.getSharedPreferences("vitt_notif_buffer", Context.MODE_PRIVATE)
        val legacy = prefs.getString("buffered_notifications_json", null) ?: return
        val old = JSONArray(legacy)
        val rows = read(context)
        val known = (0 until rows.length()).map { identify(rows.getJSONObject(it)) }.toMutableSet()
        for (i in 0 until old.length()) {
            val row = old.getJSONObject(i)
            if (known.add(identify(row))) rows.put(row)
        }
        write(context, rows)
        check(prefs.edit().remove("buffered_notifications_json").commit())
    }
    @Synchronized fun put(context: Context, payload: JSONObject) {
        migrate(context)
        val rows = read(context)
        val id = identify(payload)
        if ((0 until rows.length()).any { identify(rows.getJSONObject(it)) == id }) return
        rows.put(payload)
        // Bound the file so an unconsumed inbox cannot make every capture slower.
        val bounded = if (rows.length() > MAX_ROWS) {
            JSONArray().also { kept -> for (i in rows.length() - MAX_ROWS until rows.length()) kept.put(rows.get(i)) }
        } else rows
        write(context, bounded)
        pendingCount = bounded.length()
    }
    /** Cheap count for status polling; decrypts only on first use after process start. */
    @Synchronized fun pending(context: Context): Int {
        pendingCount?.let { return it }
        return peek(context).size
    }
    @Synchronized fun peek(context: Context): List<String> {
        migrate(context)
        val rows = read(context)
        pendingCount = rows.length()
        return (0 until rows.length()).map { rows.getJSONObject(it).toString() }
    }
    @Synchronized fun acknowledge(context: Context, id: String) {
        val rows = read(context)
        val remaining = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.getJSONObject(i)
            if (identify(row) != id) remaining.put(row)
        }
        write(context, remaining)
        pendingCount = remaining.length()
    }
    @Synchronized fun clear(context: Context) {
        pendingCount = 0
        file(context).delete()
        check(context.getSharedPreferences("vitt_notif_buffer", Context.MODE_PRIVATE).edit().clear().commit())
    }
}
