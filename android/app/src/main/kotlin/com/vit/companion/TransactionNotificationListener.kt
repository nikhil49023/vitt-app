package com.vit.companion

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.text.TextUtils
import android.util.Log
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Android NotificationListenerService that captures banking / fintech / UPI
 * notifications and forwards them to Flutter for automatic transaction tracking.
 *
 * Includes automatic rebind on disconnect, resilient background buffering via JSON array,
 * and comprehensive Indian banking/fintech package detection.
 */
class TransactionNotificationListener : NotificationListenerService() {

    companion object {
        private const val TAG = "TxnNotifListener"
        private const val PREFS_NAME = "vitt_notif_buffer"
        private const val KEY_BUFFERED_NOTIFS = "buffered_notifications_json"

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
            "com.zerodha.kite3",                     // Zerodha Kite
            "com.nextbillion.groww",                 // Groww
            "com.angelbroking.i智慧",                 // Angel One
            "com.msf.angelmobile",                   // Angel One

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

        // General banking / financial transaction keyword content pattern
        private val BANK_CONTENT_PATTERN = Regex(
            "(debited|credited|debit|credit|a/c|acct|account\\s*\\w*\\d|avl\\.?\\s*bal|" +
            "avail(?:able)?\\s*bal|closing\\s*bal|txn|transaction|UPI|NEFT|RTGS|IMPS|" +
            "withdrawn|transferred|received|paid\\s+to|sent\\s+to|spent\\s+on|vpa|" +
            "payment\\s+(?:of\\s+)?(?:rs|inr|₹)|rs\\.?\\s*\\d+|inr\\s*\\d+|₹\\s*\\d+)",
            RegexOption.IGNORE_CASE
        )

        // Strict payment confirmation pattern for messaging apps (WhatsApp / WhatsApp Business)
        private val WHATSAPP_PAYMENT_PATTERN = Regex(
            "(?:(?:you\\s+)?paid|(?:you\\s+)?sent|received|payment\\s+received|payment\\s+of)\\s*(?:rs\\.?|inr|₹)\\s*\\d+",
            RegexOption.IGNORE_CASE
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
            return flat.contains(myComponent.flattenToString())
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

        /**
         * Save notification payload safely to SharedPreferences JSON array.
         */
        @Synchronized
        fun bufferNotification(context: Context, payloadJson: String) {
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_BUFFERED_NOTIFS, "[]") ?: "[]"
                val array = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
                array.put(JSONObject(payloadJson))
                prefs.edit().putString(KEY_BUFFERED_NOTIFS, array.toString()).apply()
                Log.d(TAG, "Buffered notification safely (total buffered: ${array.length()})")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to buffer notification: ${e.message}")
            }
        }

        /**
         * Retrieve and clear buffered notifications.
         */
        @Synchronized
        fun flushBufferedNotifications(context: Context): List<String> {
            val list = mutableListOf<String>()
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_BUFFERED_NOTIFS, "[]") ?: "[]"
                val array = JSONArray(raw)
                for (i in 0 until array.length()) {
                    list.add(array.getJSONObject(i).toString())
                }
                prefs.edit().remove(KEY_BUFFERED_NOTIFS).apply()
            } catch (e: Exception) {
                Log.e(TAG, "Failed to flush buffered notifications: ${e.message}")
            }
            return list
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

        val pkg = sbn.packageName ?: return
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

        // 1. WhatsApp / WhatsApp Business: Strict official payment template filter
        if (pkg.startsWith("com.whatsapp")) {
            val isWhatsAppPayment = WHATSAPP_PAYMENT_PATTERN.containsMatchIn(fullContent)
            if (!isWhatsAppPayment) return
        } else {
            // 2. Banking / Fintech / SMS Filter:
            val isKnownBank = BANK_PACKAGES.any { pkg.startsWith(it) }
            val hasFinanceContent = BANK_CONTENT_PATTERN.containsMatchIn(fullContent)

            if (!isKnownBank && !hasFinanceContent) return
        }

        Log.d(TAG, "Banking notification from $pkg: $title | ${body.take(120)}")

        val payload = JSONObject().apply {
            put("title", title)
            put("text", if (body.isNotEmpty()) body else title)
            put("package", pkg)
            put("timestamp", sbn.postTime) // epoch millis
        }

        // Forward to Flutter if stream is active, or buffer in SharedPreferences
        val sink = eventSink
        if (sink != null) {
            try {
                sink.success(payload.toString())
            } catch (e: Exception) {
                Log.e(TAG, "Error sending notification to Flutter: ${e.message}, buffering payload")
                bufferNotification(applicationContext, payload.toString())
            }
        } else {
            Log.d(TAG, "Flutter eventSink is null; buffering notification payload")
            bufferNotification(applicationContext, payload.toString())
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // Not needed for transaction tracking
    }
}
