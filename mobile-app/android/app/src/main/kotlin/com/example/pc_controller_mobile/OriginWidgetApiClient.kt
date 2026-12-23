package com.example.pc_controller_mobile

import android.content.Context
import android.content.SharedPreferences
import android.util.Base64
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.io.File
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.concurrent.Executors
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManager
import javax.net.ssl.X509TrustManager

object OriginWidgetApiClient {
    const val THUMB_FILE_NAME = "widget_media_thumb.jpg"

    private val executor = Executors.newSingleThreadExecutor()

    fun runAsync(task: () -> Unit) {
        executor.execute(task)
    }

    fun getPrefs(context: Context): SharedPreferences = HomeWidgetPlugin.getData(context)

    fun thumbFile(context: Context): File = File(context.filesDir, THUMB_FILE_NAME)

    fun sendAction(
        context: Context,
        action: String,
        extras: Map<String, Any> = emptyMap(),
    ): Boolean {
        val prefs = getPrefs(context)
        val host = prefs.getString("origin_host", null)?.trim()
        val port = (prefs.all["origin_port"] as? Number)?.toInt() ?: 8080
        val token = prefs.getString("origin_token", null)?.trim()
        val fingerprint = prefs.getString("origin_fingerprint", null)?.trim()

        if (host.isNullOrEmpty() || token.isNullOrEmpty()) {
            return false
        }

        val bodyJson = JSONObject().apply {
            put("action", action)
            extras.forEach { (k, v) -> put(k, v) }
        }.toString().toByteArray(Charsets.UTF_8)

        val responseText = executeHttpsPost(host, port, token, fingerprint, bodyJson)
            ?: return false

        applyServerSnapshot(context, prefs, responseText)
        OriginQuickDeckWidgetProvider.refreshAll(context)
        OriginPowerWolWidgetProvider.refreshAll(context)
        return true
    }

    fun sendWakeOnLan(context: Context): Boolean {
        val prefs = getPrefs(context)
        val mac = prefs.getString("origin_mac", null)?.trim() ?: return false
        val host = prefs.getString("origin_host", null)?.trim()

        val cleanMac = mac.replace(Regex("[^0-9A-Fa-f]"), "")
        if (cleanMac.length != 12) return false

        val macBytes = ByteArray(6) { i ->
            cleanMac.substring(i * 2, i * 2 + 2).toInt(16).toByte()
        }
        val packet = ByteArray(6 + 16 * 6)
        for (i in 0 until 6) packet[i] = 0xFF.toByte()
        for (i in 0 until 16) System.arraycopy(macBytes, 0, packet, 6 + i * 6, 6)

        return try {
            DatagramSocket().use { socket ->
                socket.broadcast = true
                val targets = mutableListOf("255.255.255.255")
                if (!host.isNullOrEmpty()) {
                    val parts = host.split('.')
                    if (parts.size == 4) {
                        targets.add("${parts[0]}.${parts[1]}.${parts[2]}.255")
                    }
                }
                for (ip in targets) {
                    val addr = InetAddress.getByName(ip)
                    socket.send(DatagramPacket(packet, packet.size, addr, 9))
                    socket.send(DatagramPacket(packet, packet.size, addr, 7))
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun executeHttpsPost(
        host: String,
        port: Int,
        token: String,
        expectedFingerprint: String?,
        body: ByteArray,
    ): String? {
        var conn: HttpsURLConnection? = null
        return try {
            val url = URL("https://$host:$port/api/v1/widget/action")
            conn = (url.openConnection() as HttpsURLConnection).apply {
                connectTimeout = 2500
                readTimeout = 3000
                requestMethod = "POST"
                doOutput = true
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
                setRequestProperty("Content-Length", body.size.toString())
                setRequestProperty("Connection", "close")
                sslSocketFactory = buildPinnedSslContext(expectedFingerprint).socketFactory
                hostnameVerifier = HostnameVerifier { _, _ -> true }
            }
            conn.outputStream.use { it.write(body) }
            if (conn.responseCode in 200..299) {
                conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun buildPinnedSslContext(expectedFingerprint: String?): SSLContext {
        val normalizedExpected = expectedFingerprint?.replace(":", "")?.lowercase()?.trim()
        val trustManager = object : X509TrustManager {
            override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) {}
            override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
                if (normalizedExpected.isNullOrEmpty() || chain.isEmpty()) return
                val digest = MessageDigest.getInstance("SHA-256").digest(chain[0].encoded)
                val actualHex = digest.joinToString("") { "%02x".format(it) }
                if (!actualHex.equals(normalizedExpected, ignoreCase = true)) {
                    throw SecurityException("TLS certificate fingerprint mismatch")
                }
            }
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        }
        return SSLContext.getInstance("TLS").apply {
            init(null, arrayOf<TrustManager>(trustManager), SecureRandom())
        }
    }

    private fun applyServerSnapshot(
        context: Context,
        prefs: SharedPreferences,
        responseText: String,
    ) {
        try {
            val json = JSONObject(responseText)
            val editor = prefs.edit()
            editor.putBoolean("origin_is_online", true)

            val hostName = json.optString("host_name", "")
            if (hostName.isNotEmpty()) editor.putString("origin_host_name", hostName)

            if (json.has("volume")) {
                editor.putInt("origin_volume", json.optInt("volume", 50).coerceIn(0, 100))
            }
            if (json.has("is_muted")) {
                editor.putBoolean("origin_is_muted", json.optBoolean("is_muted", false))
            }

            val media = json.optJSONObject("media")
            if (media != null) {
                val title = media.optString("title", "")
                val artist = media.optString("artist", "")
                val source = media.optString("source_app", "")
                val status = media.optString("playback_status", "")
                editor.putString("origin_media_title", title)
                editor.putString("origin_media_artist", artist)
                editor.putString("origin_media_source", source)
                editor.putBoolean("origin_is_playing", status.equals("playing", ignoreCase = true))

                val b64 = media.optString("thumbnail_base64", "")
                val file = thumbFile(context)
                if (b64.isNotEmpty()) {
                    try {
                        val bytes = Base64.decode(b64, Base64.DEFAULT)
                        file.writeBytes(bytes)
                        editor.putBoolean("origin_has_thumb", true)
                    } catch (_: Exception) {}
                } else {
                    if (file.exists()) file.delete()
                    editor.putBoolean("origin_has_thumb", false)
                }
            } else {
                editor.putString("origin_media_title", "")
                editor.putString("origin_media_artist", "")
                editor.putString("origin_media_source", "")
                editor.putBoolean("origin_is_playing", false)
                val file = thumbFile(context)
                if (file.exists()) file.delete()
                editor.putBoolean("origin_has_thumb", false)
            }

            val sched = json.optJSONObject("scheduled_power")
            if (sched != null && sched.optBoolean("is_active", false)) {
                editor.putBoolean("origin_timer_active", true)
                editor.putString("origin_timer_mode", sched.optString("mode", "sleep"))
                editor.putInt("origin_timer_remaining_sec", sched.optInt("remaining_seconds", 0))
                editor.putLong("origin_timer_target_epoch", sched.optLong("target_time", 0L))
            } else {
                editor.putBoolean("origin_timer_active", false)
                editor.putString("origin_timer_mode", "")
                editor.putInt("origin_timer_remaining_sec", 0)
                editor.putLong("origin_timer_target_epoch", 0L)
            }

            editor.commit()
        } catch (_: Exception) {}
    }
}
