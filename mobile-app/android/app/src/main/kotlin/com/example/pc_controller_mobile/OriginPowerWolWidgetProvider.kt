package com.example.pc_controller_mobile

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class OriginPowerWolWidgetProvider : HomeWidgetProvider() {
    companion object {
        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, OriginPowerWolWidgetProvider::class.java),
            )
            if (ids.isNotEmpty()) {
                OriginPowerWolWidgetProvider().onUpdate(
                    context,
                    mgr,
                    ids,
                    OriginWidgetApiClient.getPrefs(context),
                )
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_origin_power_wol).apply {
                val powerArmed = widgetData.getBoolean("origin_power_armed", false)
                setTextViewText(R.id.btn_power_2x2, if (powerArmed) "Sure?" else "Power")

                setOnClickPendingIntent(
                    R.id.btn_wol_2x2,
                    OriginQuickDeckWidgetProvider.broadcastActionIntent(context, 3001, "wol"),
                )
                setOnClickPendingIntent(
                    R.id.btn_lock_2x2,
                    OriginQuickDeckWidgetProvider.broadcastActionIntent(context, 3002, "lock"),
                )
                setOnClickPendingIntent(
                    R.id.btn_sleep_2x2,
                    OriginQuickDeckWidgetProvider.broadcastActionIntent(context, 3003, "sleep"),
                )
                setOnClickPendingIntent(
                    R.id.btn_power_2x2,
                    OriginQuickDeckWidgetProvider.broadcastActionIntent(context, 3004, "power"),
                )
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
