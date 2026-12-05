package com.vit.companion

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import io.flutter.plugin.common.EventChannel
import org.json.JSONObject

/**
 * Android NotificationListenerService that captures banking / fintech / UPI
 * notifications and forwards them to Flutter for automatic transaction tracking.
 *
 * Includes automatic rebind on disconnect, encrypted durable background buffering,
 * and comprehensive Indian banking/fintech package detection.
 */
class TransactionNotificationListener : NotificationListenerService() {

    companion object {
        private const val TAG = "TxnNotifListener"
        fun captureAllowed(context: Context): Boolean = context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE).getBoolean("consented", false)
        fun setCaptureAllowed(context: Context, allowed: Boolean) {
            check(context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE).edit().putBoolean("consented", allowed).commit())
        }
        fun sourceEnabled(context: Context, packageName: String): Boolean = context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE).getBoolean("source:$packageName", true)
        fun setSourceEnabled(context: Context, packageName: String, enabled: Boolean) {
            require(BANK_PACKAGES.contains(packageName))
            check(context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE).edit().putBoolean("source:$packageName", enabled).commit())
        }
        fun status(context: Context): Map<String, Any> = mapOf(
            "connected" to isConnected,
            "permissionGranted" to isListenerEnabled(context),
            "consented" to captureAllowed(context),
            "pending" to EncryptedNotificationInbox.pending(context),
            "lastCapture" to context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE).getLong("last_capture", 0),
            "sources" to BANK_PACKAGES.associateWith { sourceEnabled(context, it) }
        )

        // Comprehensive list of Indian Banking, UPI, and Fintech app package prefixes
        private val BANK_PACKAGES = setOf(
            // UPI & Fintech Apps
            "com.google.android.apps.nbu.paisa.user", // Google Pay
            "com.phonepe.app",                       // PhonePe
            "net.one97.paytm",                       // Paytm
            "com.dreamplug.androidapp",              // CRED
            "in.amazon.mShop.android.shopping",      // Amazon Pay
            "in.org.npci.upiapp",                    // BHIM
            "org.npci.upi.ppbl",                     // BHIM PPBL
            "com.freecharge.android",                // Freecharge
            "com.mobikwik_new",                      // MobiKwik
            "indwin.c3.shareapp",                    // Slice
            "com.slice",                             // Slice SuperCard
            "money.jupiter",                         // Jupiter
            "co.epifi.gordon",                       // Fi Money
            "com.naviapp",                           // Navi
            "com.tata.digital",                      // Tata Neu
            "com.supermoney.app",                    // Super.money
            "com.whizdm.moneyview",                  // Moneyview
            "com.gokiwi.app",                        // Kiwi UPI
            "club.pop.app",                          // POP UPI
            "com.samsung.android.spay",              // Samsung Wallet / Pay
            "com.samsung.android.raja.spay",         // Samsung Pay India

            // Major Indian Public & Private Sector Banks
            "com.sbi.lotusintouch",                  // YONO SBI
            "com.sbi.upi",                           // BHIM SBI Pay
            "com.sbi",                               // SBI general
            "com.statebankofindia",                  // State Bank of India
            "com.snapwork.hdfc",                     // HDFC MobileBanking
            "com.hdfcbank.payzapp",                  // PayZapp
            "com.hdfc",                              // HDFC Bank
            "com.csam.icici.bank.imobile",           // ICICI iMobile
            "com.csam.icici",                        // ICICI Bank
            "com.icicibank.pockets",                 // ICICI Pockets
            "com.axis.mobile",                       // Axis Mobile
            "com.axis.open",                         // Axis Open
            "com.msf.koenig.bank.kotak",             // Kotak 811
            "com.kotak.cherry",                      // Kotak Cherry
            "com.pnb.pnbone",                        // PNB One
            "com.canarabank.mobility",               // Canara ai1
            "com.bankofbaroda.mconnect",             // bob World
            "com.infrasofttech.uboi",                // Union Vyom
            "com.indusind.indusmobile",              // IndusInd Indie
            "com.idfcfirstbank.optimus",             // IDFC FIRST Bank
            "com.yesbank",                           // iris by YES BANK
            "com.fedmobile",                         // FedMobile
            "com.rblbank.mobank",                    // RBL MoBank
            "com.aubank.aubank",                     // AU 0101
            "com.bandhan.mpassbook",                 // Bandhan Bank
            "com.sc.einfo.in",                       // Standard Chartered India
            "com.htsu.hsbcpersonalbanking",          // HSBC India
            "com.dbs.in.dbsmbanking",                // DBS Bank India
            "com.ujjivan.mobilebanking",             // Ujjivan Small Finance Bank
            "com.equitasbank.mobilebanking"          // Equitas Bank
        )

        // EventChannel sink – set by Flutter side
        @Volatile
        var eventSink: EventChannel.EventSink? = null

        @Volatile
        var isConnected: Boolean = false

        /**
         * Check whether the user has granted Notification Listener access in system Settings.
         */
        fun isListenerEnabled(context: Context): Boolean {
            val flat = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val myComponent = ComponentName(context, TransactionNotificationListener::class.java)
            return flat.split(':').any { ComponentName.unflattenFromString(it) == myComponent }
        }

        /**
         * Reconnect / rebind the notification listener service if disconnected.
         * Toggles component setting to force OEM NotificationManagerService rebind.
         */
        fun checkAndRebind(context: Context) {
            if (!isListenerEnabled(context)) return

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val component = ComponentName(context, TransactionNotificationListener::class.java)
                    requestRebind(component)
                    Log.d(TAG, "Requested rebind for NotificationListenerService")
                }
            } catch (e: Exception) {
                Log.w(TAG, "requestRebind failed: ${e.message}, falling back to component toggle")
                try {
                    val pm = context.packageManager
                    val component = ComponentName(context, TransactionNotificationListener::class.java)
                    pm.setComponentEnabledSetting(
                        component,
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                    pm.setComponentEnabledSetting(
                        component,
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                        PackageManager.DONT_KILL_APP
                    )
                    Log.d(TAG, "Toggled component setting to force rebind")
                } catch (ex: Exception) {
                    Log.e(TAG, "Component toggle failed: ${ex.message}")
                }
            }
        }


    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        isConnected = true
        Log.i(TAG, "TransactionNotificationListener connected successfully")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        isConnected = false
        Log.w(TAG, "TransactionNotificationListener disconnected! Attempting rebind...")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                requestRebind(ComponentName(this, TransactionNotificationListener::class.java))
            } catch (e: Exception) {
                Log.e(TAG, "Auto-rebind failed: ${e.message}")
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return

        if (!captureAllowed(applicationContext)) return
        val pkg = sbn.packageName ?: return
        if (!BANK_PACKAGES.contains(pkg) || !sourceEnabled(applicationContext, pkg)) return
        if ((sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        val extras = sbn.notification?.extras ?: return

        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString() ?: ""

        // Multi-line text for InboxStyle / messaging notifications
        val textLines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.joinToString(" ") { it?.toString() ?: "" } ?: ""

        // Build comprehensive notification text body
        val bodyBuilder = StringBuilder()
        if (bigText.isNotEmpty()) bodyBuilder.append(bigText).append(" ")
        if (text.isNotEmpty() && text != bigText) bodyBuilder.append(text).append(" ")
        if (subText.isNotEmpty()) bodyBuilder.append(subText).append(" ")
        if (textLines.isNotEmpty()) bodyBuilder.append(textLines).append(" ")

        val body = bodyBuilder.toString().trim()
        val fullContent = "$title $body".trim()

        if (fullContent.isEmpty()) return

        val payload = JSONObject().apply {
            put("title", title)
            put("text", if (body.isNotEmpty()) body else title)
            put("package", pkg)
            put("timestamp", sbn.postTime) // epoch millis
            put("notification_key", sbn.key)
        }

        val context = applicationContext
        val epoch = NotificationInboxWorker.captureEpoch()
        // Durable IO is serial and off-main. Recheck consent at execution and delivery.
        NotificationInboxWorker.submit({
            if (!NotificationInboxWorker.isCurrent(epoch) || !captureAllowed(context) || !sourceEnabled(context, pkg)) {
                return@submit false
            }
            EncryptedNotificationInbox.put(applicationContext, payload)
            context.getSharedPreferences("vitt_capture_preferences", Context.MODE_PRIVATE)
                .edit().putLong("last_capture", sbn.postTime).apply()
            true
        }) { outcome ->
            if (outcome.getOrNull() == true && NotificationInboxWorker.isCurrent(epoch) &&
                captureAllowed(context) && sourceEnabled(context, pkg)) eventSink?.success(payload.toString())
            if (outcome.isFailure) Log.e(TAG, "Notification capture failed; no event delivered")
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // Not needed for transaction tracking
    }

    override fun onDestroy() {
        isConnected = false
        super.onDestroy()
    }
}
