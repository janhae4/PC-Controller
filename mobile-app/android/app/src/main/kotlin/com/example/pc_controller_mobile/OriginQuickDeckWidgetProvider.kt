package com.example.pc_controller_mobile

import android.app.ActivityOptions
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetProvider

class OriginQuickDeckWidgetProvider : HomeWidgetProvider() {
    companion object {
        private val VOL_ZONE_IDS = intArrayOf(
            R.id.vol_z0,
            R.id.vol_z1,
            R.id.vol_z2,
            R.id.vol_z3,
            R.id.vol_z4,
            R.id.vol_z5,
            R.id.vol_z6,
            R.id.vol_z7,
            R.id.vol_z8,
            R.id.vol_z9,
            R.id.vol_z10,
        )

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, OriginQuickDeckWidgetProvider::class.java),
            )
            if (ids.isNotEmpty()) {
                OriginQuickDeckWidgetProvider().onUpdate(
                    context,
                    mgr,
                    ids,
                    OriginWidgetApiClient.getPrefs(context),
                )
            }
        }

        internal fun broadcastActionIntent(
            context: Context,
            requestCode: Int,
            cmd: String,
            volume: Int? = null,
        ): PendingIntent {
            val intent = Intent(context, OriginWidgetActionReceiver::class.java).apply {
                action = OriginWidgetActionReceiver.ACTION_WIDGET_CMD
                putExtra(OriginWidgetActionReceiver.EXTRA_CMD, cmd)
                if (volume != null) putExtra(OriginWidgetActionReceiver.EXTRA_VOLUME, volume)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
            return PendingIntent.getBroadcast(context, requestCode, intent, flags)
        }

        private fun overlayActivityIntent(
            context: Context,
            requestCode: Int,
            mode: String,
        ): PendingIntent {
            val intent = Intent(context, OriginWidgetOverlayActivity::class.java).apply {
                putExtra(OriginWidgetOverlayActivity.EXTRA_MODE, mode)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)

            if (Build.VERSION.SDK_INT >= 34) {
                val options = ActivityOptions.makeBasic()
                if (Build.VERSION.SDK_INT >= 35) {
                    options.setPendingIntentCreatorBackgroundActivityStartMode(
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    options.pendingIntentBackgroundActivityStartMode =
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
                }
                return PendingIntent.getActivity(context, requestCode, intent, flags, options.toBundle())
            }
            return PendingIntent.getActivity(context, requestCode, intent, flags)
        }

        private fun loadRoundedThumb(context: Context): Bitmap? {
            val file = OriginWidgetApiClient.thumbFile(context)
            if (!file.exists() || file.length() <= 0L) return null
            return try {
                val opts = BitmapFactory.Options().apply { inPreferredConfig = Bitmap.Config.ARGB_8888 }
                val raw = BitmapFactory.decodeFile(file.absolutePath, opts) ?: return null
                val size = 120
                val scaled = Bitmap.createScaledBitmap(raw, size, size, true)
                if (scaled != raw) raw.recycle()
                val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(out)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG)
                val rect = Rect(0, 0, size, size)
                val rectF = RectF(rect)
                val radius = size * 0.24f
                canvas.drawRoundRect(rectF, radius, radius, paint)
                paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
                canvas.drawBitmap(scaled, rect, rect, paint)
                scaled.recycle()
                out
            } catch (_: Exception) {
                null
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val textPrimary = ContextCompat.getColor(context, R.color.origin_widget_text_primary)
        val textSecondary = ContextCompat.getColor(context, R.color.origin_widget_text_secondary)
        val dangerColor = ContextCompat.getColor(context, R.color.origin_widget_danger)
        val accentColor = ContextCompat.getColor(context, R.color.origin_widget_accent)

        val hostName = widgetData.getString("origin_host_name", "PC") ?: "PC"
        val isOnline = widgetData.getBoolean("origin_is_online", false)
        val volume = widgetData.getInt("origin_volume", 60).coerceIn(0, 100)
        val isMuted = widgetData.getBoolean("origin_is_muted", false)
        val isPlaying = widgetData.getBoolean("origin_is_playing", false)
        val powerArmed = widgetData.getBoolean("origin_power_armed", false)

        val mediaTitle = widgetData.getString("origin_media_title", "")?.trim() ?: ""
        val mediaArtist = widgetData.getString("origin_media_artist", "")?.trim() ?: ""
        val mediaSource = widgetData.getString("origin_media_source", "")?.trim() ?: ""
        val hasThumb = widgetData.getBoolean("origin_has_thumb", false)
        val thumbBmp = if (hasThumb) loadRoundedThumb(context) else null

        val timerActive = widgetData.getBoolean("origin_timer_active", false)
        val timerTargetEpoch = (widgetData.all["origin_timer_target_epoch"] as? Number)?.toLong() ?: 0L
        val storedRemSec = (widgetData.all["origin_timer_remaining_sec"] as? Number)?.toInt() ?: 0
        val effectiveRemSec = if (timerActive && timerTargetEpoch > 0L) {
            ((timerTargetEpoch - System.currentTimeMillis() / 1000L).toInt()).coerceAtLeast(0)
        } else if (timerActive) {
            storedRemSec
        } else {
            0
        }
        val showTimerActive = timerActive && effectiveRemSec > 0
        val timerLabel = if (showTimerActive) {
            val mins = ((effectiveRemSec + 59) / 60).coerceAtLeast(1)
            if (mins >= 60) "${mins / 60}h${if (mins % 60 > 0) "${mins % 60}" else ""}" else "${mins}m"
        } else {
            "Timer"
        }

        val displayTitle = mediaTitle.ifEmpty { "Chưa phát nhạc" }
        val displaySub = when {
            mediaTitle.isNotEmpty() -> {
                val parts = mutableListOf<String>()
                if (mediaArtist.isNotEmpty() && mediaArtist != "Playing on PC") parts.add(mediaArtist)
                if (mediaSource.isNotEmpty()) parts.add(mediaSource)
                if (parts.isEmpty()) hostName else parts.joinToString(" · ")
            }
            else -> "$hostName · ${if (isOnline) "Online" else "Offline"}"
        }

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_origin_quick_deck).apply {
                // ROW 1: Media Thumbnail + Info + Transport
                if (thumbBmp != null) {
                    setImageViewBitmap(R.id.iv_media_thumb, thumbBmp)
                    setViewVisibility(R.id.iv_media_thumb, View.VISIBLE)
                    setViewVisibility(R.id.iv_media_fallback, View.GONE)
                } else {
                    setViewVisibility(R.id.iv_media_thumb, View.GONE)
                    setViewVisibility(R.id.iv_media_fallback, View.VISIBLE)
                }
                setTextViewText(R.id.tv_media_title, displayTitle)
                setTextViewText(R.id.tv_media_sub, displaySub)
                setImageViewResource(
                    R.id.btn_media_play,
                    if (isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
                )

                // ROW 2: Speaker Mute + Volume Bar + %
                setImageViewResource(
                    R.id.iv_vol_icon,
                    if (isMuted || volume == 0) R.drawable.ic_widget_mute else R.drawable.ic_widget_vol,
                )
                setInt(
                    R.id.iv_vol_icon,
                    "setColorFilter",
                    if (isMuted) dangerColor else textSecondary,
                )
                setProgressBar(R.id.pb_volume, 100, if (isMuted) 0 else volume, false)
                setTextViewText(R.id.tv_volume_pct, if (isMuted) "MUTE" else "$volume%")
                setTextColor(R.id.tv_volume_pct, if (isMuted) dangerColor else textPrimary)

                // ROW 3: 4 Action Tiles (Lock, Timer, Sleep, Power)
                setInt(
                    R.id.btn_timer,
                    "setBackgroundResource",
                    if (showTimerActive) R.drawable.bg_origin_widget_tile_timer_active else R.drawable.bg_origin_widget_tile,
                )
                setInt(R.id.iv_timer, "setColorFilter", if (showTimerActive) accentColor else textPrimary)
                setTextViewText(R.id.tv_timer, timerLabel)
                setTextColor(R.id.tv_timer, if (showTimerActive) accentColor else textPrimary)
                setTextViewText(R.id.tv_power, if (powerArmed) "Sure?" else "Power")

                // Click Intents — Native BroadcastReceiver (unique requestCodes, zero JobIntentService)
                setOnClickPendingIntent(R.id.btn_media_prev, broadcastActionIntent(context, 1001, "media_prev"))
                setOnClickPendingIntent(R.id.btn_media_play, broadcastActionIntent(context, 1002, "media_play_pause"))
                setOnClickPendingIntent(R.id.btn_media_next, broadcastActionIntent(context, 1003, "media_next"))
                setOnClickPendingIntent(R.id.iv_vol_icon, broadcastActionIntent(context, 1004, "mute"))
                setOnClickPendingIntent(R.id.btn_lock, broadcastActionIntent(context, 1005, "lock"))
                setOnClickPendingIntent(R.id.btn_sleep, broadcastActionIntent(context, 1006, "sleep"))
                setOnClickPendingIntent(R.id.btn_power, broadcastActionIntent(context, 1007, "power"))

                // 11 Direct Touch-Seek Zones (0%..100%)
                VOL_ZONE_IDS.forEachIndexed { idx, zoneViewId ->
                    setOnClickPendingIntent(
                        zoneViewId,
                        broadcastActionIntent(context, 1100 + idx, "vol_set", volume = idx * 10),
                    )
                }

                // Floating Overlays (Android 14–16 BAL-allowed)
                setOnClickPendingIntent(
                    R.id.tv_volume_pct,
                    overlayActivityIntent(context, 2001, OriginWidgetOverlayActivity.MODE_VOLUME),
                )
                setOnClickPendingIntent(
                    R.id.btn_timer,
                    overlayActivityIntent(context, 2002, OriginWidgetOverlayActivity.MODE_TIMER),
                )
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
