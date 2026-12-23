package com.example.pc_controller_mobile

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class OriginWidgetActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_WIDGET_CMD = "com.example.pc_controller_mobile.WIDGET_CMD"
        const val EXTRA_CMD = "cmd"
        const val EXTRA_VOLUME = "volume"
        private const val PREF_POWER_ARMED_UNTIL = "origin_power_armed_until_ms"
        private const val POWER_CONFIRM_WINDOW_MS = 3500L
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_WIDGET_CMD) return
        val cmd = intent.getStringExtra(EXTRA_CMD)?.lowercase()?.trim() ?: return
        val prefs = OriginWidgetApiClient.getPrefs(context)

        // 2-tap safety gate for Power shutdown
        if (cmd == "power") {
            val now = System.currentTimeMillis()
            val armedUntil = prefs.getLong(PREF_POWER_ARMED_UNTIL, 0L)
            if (armedUntil <= now) {
                prefs.edit()
                    .putLong(PREF_POWER_ARMED_UNTIL, now + POWER_CONFIRM_WINDOW_MS)
                    .putBoolean("origin_power_armed", true)
                    .commit()
                OriginQuickDeckWidgetProvider.refreshAll(context)
                OriginPowerWolWidgetProvider.refreshAll(context)
                return
            }
            prefs.edit()
                .remove(PREF_POWER_ARMED_UNTIL)
                .putBoolean("origin_power_armed", false)
                .commit()
            OriginQuickDeckWidgetProvider.refreshAll(context)
            OriginPowerWolWidgetProvider.refreshAll(context)
        } else if (prefs.getBoolean("origin_power_armed", false)) {
            prefs.edit()
                .remove(PREF_POWER_ARMED_UNTIL)
                .putBoolean("origin_power_armed", false)
                .commit()
        }

        // Instant optimistic widget UI feedback before network round-trip
        val extras = mutableMapOf<String, Any>()
        val apiAction = when (cmd) {
            "vol_set" -> {
                val vol = intent.getIntExtra(EXTRA_VOLUME, 50).coerceIn(0, 100)
                prefs.edit()
                    .putInt("origin_volume", vol)
                    .putBoolean("origin_is_muted", vol == 0)
                    .commit()
                OriginQuickDeckWidgetProvider.refreshAll(context)
                extras["level"] = vol
                "set_volume"
            }
            "mute" -> {
                val nextMuted = !prefs.getBoolean("origin_is_muted", false)
                prefs.edit().putBoolean("origin_is_muted", nextMuted).commit()
                OriginQuickDeckWidgetProvider.refreshAll(context)
                "mute"
            }
            "media_play_pause", "media" -> {
                val nextPlaying = !prefs.getBoolean("origin_is_playing", false)
                prefs.edit().putBoolean("origin_is_playing", nextPlaying).commit()
                OriginQuickDeckWidgetProvider.refreshAll(context)
                "media_play_pause"
            }
            "power" -> "shutdown"
            else -> cmd
        }

        val pendingResult = goAsync()
        val appCtx = context.applicationContext
        OriginWidgetApiClient.runAsync {
            try {
                if (apiAction == "wol") {
                    OriginWidgetApiClient.sendWakeOnLan(appCtx)
                } else {
                    OriginWidgetApiClient.sendAction(appCtx, apiAction, extras)
                    // After media transport changes, poll fresh SMTC metadata/thumbnail once PC settles
                    if (apiAction == "media_next" || apiAction == "media_prev" || apiAction == "media_play_pause") {
                        try {
                            Thread.sleep(1350)
                            OriginWidgetApiClient.sendAction(appCtx, "status")
                        } catch (_: InterruptedException) {}
                    }
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
