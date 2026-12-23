package com.example.pc_controller_mobile

import android.app.Activity
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView

class OriginWidgetOverlayActivity : Activity() {
    companion object {
        const val EXTRA_MODE = "overlay_mode"
        const val MODE_VOLUME = "volume"
        const val MODE_TIMER = "timer"
    }

    private var lastLiveSendMs = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val mode = intent.getStringExtra(EXTRA_MODE) ?: MODE_VOLUME
        if (mode == MODE_TIMER) {
            buildTimerOverlay()
        } else {
            buildVolumeOverlay()
        }
    }

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private data class Palette(
        val cardBg: Int,
        val cardBorder: Int,
        val tileBg: Int,
        val textPrimary: Int,
        val textSecondary: Int,
        val accent: Int,
        val onAccent: Int,
        val dangerBg: Int,
        val danger: Int,
        val trackBg: Int,
    )

    private fun palette(): Palette {
        val isDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        return if (isDark) {
            Palette(
                cardBg = Color.parseColor("#F7181B20"),
                cardBorder = Color.parseColor("#24FFFFFF"),
                tileBg = Color.parseColor("#FF21252D"),
                textPrimary = Color.parseColor("#FFF3F4F6"),
                textSecondary = Color.parseColor("#FF9CA3AF"),
                accent = Color.parseColor("#FFE54D1F"),
                onAccent = Color.WHITE,
                dangerBg = Color.parseColor("#28EF4444"),
                danger = Color.parseColor("#FFF87171"),
                trackBg = Color.parseColor("#FF2C313C"),
            )
        } else {
            Palette(
                cardBg = Color.parseColor("#FCFFFFFF"),
                cardBorder = Color.parseColor("#220F172A"),
                tileBg = Color.parseColor("#FFF3F4F6"),
                textPrimary = Color.parseColor("#FF111827"),
                textSecondary = Color.parseColor("#FF6B7280"),
                accent = Color.parseColor("#FFE04819"),
                onAccent = Color.WHITE,
                dangerBg = Color.parseColor("#18DC2626"),
                danger = Color.parseColor("#FFDC2626"),
                trackBg = Color.parseColor("#FFE5E7EB"),
            )
        }
    }

    private fun makeOverlayRoot(pal: Palette, content: View) {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#5C000000"))
            setOnClickListener { finish() }
        }
        val params = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER,
        ).apply {
            marginStart = dp(20)
            marginEnd = dp(20)
        }
        root.addView(content, params)
        setContentView(root)
    }

    private fun cardDrawable(bg: Int, border: Int, radiusDp: Int): GradientDrawable =
        GradientDrawable().apply {
            setColor(bg)
            cornerRadius = dp(radiusDp).toFloat()
            if (border != 0) setStroke(dp(1), border)
        }

    private fun buildVolumeOverlay() {
        val pal = palette()
        val prefs = OriginWidgetApiClient.getPrefs(this)
        val initialVol = prefs.getInt("origin_volume", 50).coerceIn(0, 100)
        var isMuted = prefs.getBoolean("origin_is_muted", false)
        val hostName = prefs.getString("origin_host_name", "PC") ?: "PC"

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = cardDrawable(pal.cardBg, pal.cardBorder, 22)
            setPadding(dp(18), dp(16), dp(18), dp(16))
            isClickable = true
        }

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val titleTv = TextView(this).apply {
            text = "$hostName · Âm lượng"
            setTextColor(pal.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }

        val pctTv = TextView(this).apply {
            text = if (isMuted) "MUTE" else "$initialVol%"
            setTextColor(if (isMuted) pal.danger else pal.textPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
        }

        header.addView(titleTv)
        header.addView(pctTv)

        val controlsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(12) }
        }

        val muteBtn = ImageView(this).apply {
            setImageResource(if (isMuted) R.drawable.ic_widget_mute else R.drawable.ic_widget_vol)
            setColorFilter(if (isMuted) pal.danger else pal.textPrimary)
            background = cardDrawable(if (isMuted) pal.dangerBg else pal.tileBg, pal.cardBorder, 12)
            setPadding(dp(9), dp(9), dp(9), dp(9))
            layoutParams = LinearLayout.LayoutParams(dp(38), dp(38))
        }

        val seekBar = SeekBar(this).apply {
            max = 100
            progress = if (isMuted) 0 else initialVol
            progressTintList = ColorStateList.valueOf(pal.accent)
            thumbTintList = ColorStateList.valueOf(pal.accent)
            progressBackgroundTintList = ColorStateList.valueOf(pal.trackBg)
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginStart = dp(10)
            }

            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, value: Int, fromUser: Boolean) {
                    if (!fromUser) return
                    isMuted = value == 0
                    pctTv.text = if (isMuted) "MUTE" else "$value%"
                    pctTv.setTextColor(if (isMuted) pal.danger else pal.textPrimary)
                    muteBtn.setImageResource(if (isMuted) R.drawable.ic_widget_mute else R.drawable.ic_widget_vol)
                    muteBtn.setColorFilter(if (isMuted) pal.danger else pal.textPrimary)

                    val now = System.currentTimeMillis()
                    if (now - lastLiveSendMs >= 80L) {
                        lastLiveSendMs = now
                        val appCtx = applicationContext
                        OriginWidgetApiClient.runAsync {
                            OriginWidgetApiClient.sendAction(appCtx, "set_volume", mapOf("level" to value))
                        }
                    }
                }

                override fun onStartTrackingTouch(sb: SeekBar?) {}

                override fun onStopTrackingTouch(sb: SeekBar?) {
                    val v = (sb?.progress ?: initialVol).coerceIn(0, 100)
                    prefs.edit()
                        .putInt("origin_volume", v)
                        .putBoolean("origin_is_muted", v == 0)
                        .commit()
                    OriginQuickDeckWidgetProvider.refreshAll(applicationContext)
                    val appCtx = applicationContext
                    OriginWidgetApiClient.runAsync {
                        OriginWidgetApiClient.sendAction(appCtx, "set_volume", mapOf("level" to v))
                    }
                }
            })
        }

        muteBtn.setOnClickListener {
            isMuted = !isMuted
            val curVol = prefs.getInt("origin_volume", initialVol).coerceIn(0, 100)
            muteBtn.setImageResource(if (isMuted) R.drawable.ic_widget_mute else R.drawable.ic_widget_vol)
            muteBtn.setColorFilter(if (isMuted) pal.danger else pal.textPrimary)
            muteBtn.background = cardDrawable(if (isMuted) pal.dangerBg else pal.tileBg, pal.cardBorder, 12)
            pctTv.text = if (isMuted) "MUTE" else "$curVol%"
            pctTv.setTextColor(if (isMuted) pal.danger else pal.textPrimary)
            seekBar.progress = if (isMuted) 0 else curVol

            prefs.edit().putBoolean("origin_is_muted", isMuted).commit()
            OriginQuickDeckWidgetProvider.refreshAll(applicationContext)
            val appCtx = applicationContext
            OriginWidgetApiClient.runAsync {
                OriginWidgetApiClient.sendAction(appCtx, "mute")
            }
        }

        controlsRow.addView(muteBtn)
        controlsRow.addView(seekBar)

        card.addView(header)
        card.addView(controlsRow)
        makeOverlayRoot(pal, card)
    }

    private fun buildTimerOverlay() {
        val pal = palette()
        val prefs = OriginWidgetApiClient.getPrefs(this)
        val timerActive = prefs.getBoolean("origin_timer_active", false)
        val existingMode = prefs.getString("origin_timer_mode", "sleep")?.ifEmpty { "sleep" } ?: "sleep"
        var selectedMode = existingMode
        var selectedMinutes = 30

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = cardDrawable(pal.cardBg, pal.cardBorder, 22)
            setPadding(dp(18), dp(16), dp(18), dp(16))
            isClickable = true
        }

        val titleRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val titleTv = TextView(this).apply {
            text = "Hẹn giờ nguồn PC"
            setTextColor(pal.textPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15.5f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val minReadout = TextView(this).apply {
            text = "${selectedMinutes}m"
            setTextColor(pal.accent)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
        }
        titleRow.addView(titleTv)
        titleRow.addView(minReadout)

        // Mode chips: Sleep / Shutdown / Lock
        val modeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(12) }
        }
        val modes = listOf("sleep" to "Sleep", "shutdown" to "Shutdown", "lock" to "Lock")
        val modeViews = mutableMapOf<String, TextView>()
        fun updateModeChips() {
            modeViews.forEach { (key, tv) ->
                val active = key == selectedMode
                tv.background = cardDrawable(
                    if (active) pal.accent else pal.tileBg,
                    if (active) 0 else pal.cardBorder,
                    12,
                )
                tv.setTextColor(if (active) pal.onAccent else pal.textPrimary)
            }
        }
        modes.forEachIndexed { idx, (key, label) ->
            val chip = TextView(this).apply {
                text = label
                gravity = Gravity.CENTER
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(8), dp(9), dp(8), dp(9))
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                    if (idx < modes.lastIndex) marginEnd = dp(6)
                }
                setOnClickListener {
                    selectedMode = key
                    updateModeChips()
                }
            }
            modeViews[key] = chip
            modeRow.addView(chip)
        }
        updateModeChips()

        // Minute slider (5m .. 180m in 5m increments -> 0..35)
        val slider = SeekBar(this).apply {
            max = 35
            progress = (selectedMinutes / 5) - 1
            progressTintList = ColorStateList.valueOf(pal.accent)
            thumbTintList = ColorStateList.valueOf(pal.accent)
            progressBackgroundTintList = ColorStateList.valueOf(pal.trackBg)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(14) }
        }

        // Quick preset chips: 15m, 30m, 45m, 60m, 90m
        val presetRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(10) }
        }
        val presets = listOf(15, 30, 45, 60, 90)
        val presetViews = mutableMapOf<Int, TextView>()
        fun syncPresetUI() {
            minReadout.text = if (selectedMinutes >= 60 && selectedMinutes % 60 == 0) {
                "${selectedMinutes / 60}h"
            } else {
                "${selectedMinutes}m"
            }
            presetViews.forEach { (m, tv) ->
                val active = m == selectedMinutes
                tv.background = cardDrawable(
                    if (active) pal.accent else pal.tileBg,
                    if (active) 0 else pal.cardBorder,
                    10,
                )
                tv.setTextColor(if (active) pal.onAccent else pal.textSecondary)
            }
        }
        presets.forEachIndexed { idx, mins ->
            val chip = TextView(this).apply {
                text = "${mins}m"
                gravity = Gravity.CENTER
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                setPadding(dp(4), dp(7), dp(4), dp(7))
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                    if (idx < presets.lastIndex) marginEnd = dp(5)
                }
                setOnClickListener {
                    selectedMinutes = mins
                    slider.progress = ((mins / 5) - 1).coerceIn(0, 35)
                    syncPresetUI()
                }
            }
            presetViews[mins] = chip
            presetRow.addView(chip)
        }
        slider.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(sb: SeekBar?, value: Int, fromUser: Boolean) {
                if (!fromUser) return
                selectedMinutes = (value + 1) * 5
                syncPresetUI()
            }
            override fun onStartTrackingTouch(sb: SeekBar?) {}
            override fun onStopTrackingTouch(sb: SeekBar?) {}
        })
        syncPresetUI()

        // Action Buttons Row (Cancel Timer if active + Start Timer)
        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(16) }
        }

        if (timerActive) {
            val cancelBtn = TextView(this).apply {
                text = "Hủy hẹn giờ"
                gravity = Gravity.CENTER
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(pal.danger)
                background = cardDrawable(pal.dangerBg, pal.danger, 13)
                setPadding(dp(12), dp(11), dp(12), dp(11))
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginEnd = dp(8)
                }
                setOnClickListener {
                    prefs.edit()
                        .putBoolean("origin_timer_active", false)
                        .putInt("origin_timer_remaining_sec", 0)
                        .putLong("origin_timer_target_epoch", 0L)
                        .commit()
                    OriginQuickDeckWidgetProvider.refreshAll(applicationContext)
                    val appCtx = applicationContext
                    OriginWidgetApiClient.runAsync {
                        OriginWidgetApiClient.sendAction(appCtx, "cancel_power")
                    }
                    finish()
                }
            }
            btnRow.addView(cancelBtn)
        }

        val startBtn = TextView(this).apply {
            text = "Đặt hẹn giờ"
            gravity = Gravity.CENTER
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(pal.onAccent)
            background = cardDrawable(pal.accent, 0, 13)
            setPadding(dp(12), dp(11), dp(12), dp(11))
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            setOnClickListener {
                val durSec = selectedMinutes * 60
                val targetEpoch = (System.currentTimeMillis() / 1000L) + durSec
                prefs.edit()
                    .putBoolean("origin_timer_active", true)
                    .putString("origin_timer_mode", selectedMode)
                    .putInt("origin_timer_remaining_sec", durSec)
                    .putLong("origin_timer_target_epoch", targetEpoch)
                    .commit()
                OriginQuickDeckWidgetProvider.refreshAll(applicationContext)
                val appCtx = applicationContext
                val chosenMode = selectedMode
                OriginWidgetApiClient.runAsync {
                    OriginWidgetApiClient.sendAction(
                        appCtx,
                        "schedule_power",
                        mapOf("mode" to chosenMode, "duration_seconds" to durSec),
                    )
                }
                finish()
            }
        }
        btnRow.addView(startBtn)

        card.addView(titleRow)
        card.addView(modeRow)
        card.addView(slider)
        card.addView(presetRow)
        card.addView(btnRow)
        makeOverlayRoot(pal, card)
    }
}
