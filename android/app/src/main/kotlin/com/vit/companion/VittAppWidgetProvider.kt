package com.vit.companion

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Android AppWidget Provider for VITT.
 * Displays "Spent Today" and "Monthly Safe Spend" on the Android Home Screen.
 */
class VittAppWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
            val prefs = context.getSharedPreferences("vitt_widget_prefs", Context.MODE_PRIVATE)
            val spentToday = prefs.getString("spent_today", "₹ 0") ?: "₹ 0"
            val safeBudget = prefs.getString("safe_budget", "₹ --") ?: "₹ --"

            val views = RemoteViews(context.packageName, R.layout.vitt_app_widget).apply {
                setTextViewText(R.id.widget_spent_today, spentToday)
                setTextViewText(R.id.widget_safe_budget, safeBudget)

                // Tap opens MainActivity
                val intent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val pendingIntent = PendingIntent.getActivity(
                    context, 0, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                setOnClickPendingIntent(R.id.widget_container, pendingIntent)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        fun updateAllWidgets(context: Context, spentToday: String, safeBudget: String) {
            val prefs = context.getSharedPreferences("vitt_widget_prefs", Context.MODE_PRIVATE)
            prefs.edit()
                .putString("spent_today", spentToday)
                .putString("safe_budget", safeBudget)
                .apply()

            val appWidgetManager = AppWidgetManager.getInstance(context)
            val componentName = ComponentName(context, VittAppWidgetProvider::class.java)
            val appWidgetIds = appWidgetManager.getAppWidgetIds(componentName)

            for (appWidgetId in appWidgetIds) {
                updateAppWidget(context, appWidgetManager, appWidgetId)
            }
        }
    }
}
