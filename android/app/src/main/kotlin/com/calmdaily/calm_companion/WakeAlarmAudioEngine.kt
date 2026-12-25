package com.calmdaily.calm_companion

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.annotation.Keep
import java.io.File
import kotlin.math.ceil

/**
 * Native Android alarm audio engine shared by both [WakeAlarmService] (real
 * ringing) and the Flutter editor preview over MethodChannel so previews sound
 * identical to the actual alarm.
 *
 * Uses [AudioAttributes.USAGE_ALARM] + [AudioAttributes.CONTENT_TYPE_SONIFICATION]
 * on [AudioManager.STREAM_ALARM], requests exclusive transient audio focus,
 * saves & restores the user's previous alarm stream volume, and supports
 * Gentle, Intense, and Extra loud volume styles. Zero vibration.
 */
@Keep
object WakeAlarmAudioEngine {
    private const val TAG = "MizanWakeAudio"
    private const val PREFS_NAME = "mizan_native_wake_alarms"
    private const val KEY_SAVED_PREV_VOL = "saved_prev_alarm_vol"
    const val MAX_RING_DURATION_MS = 30L * 60L * 1000L

    private val mainHandler = Handler(Looper.getMainLooper())
    private var mediaPlayer: MediaPlayer? = null
    private var audioFocusRequest: Any? = null
    private var rampRunnable: Runnable? = null
    private var previewStopRunnable: Runnable? = null
    private var maxRingTimeoutRunnable: Runnable? = null
    private var onMaxRingTimeoutCallback: (() -> Unit)? = null

    private var activeStyle: String = "intense"
    private var activeVolumePercent: Int = 80
    private var activeGentleRampSec: Int = 30
    private var activeExtraLoudRampSec: Int = 60
    private var rampStartMs: Long = 0L
    private var ringSessionStartMs: Long = 0L
    private var isPlayingPreview: Boolean = false
    private var isRingPaused: Boolean = false
    private var lastSoundType: String = "intense"
    private var lastSoundId: String = "alarm_classic_beep"
    private var lastSoundUri: String? = null

    @Synchronized
    fun startRing(
        context: Context,
        soundType: String,
        soundId: String,
        soundUri: String?,
        volumePercent: Int,
        wakeStyle: String,
        gentleRampSeconds: Int,
        extraLoudRampSeconds: Int,
        onMaxRingTimeout: (() -> Unit)? = null
    ) {
        onMaxRingTimeoutCallback = onMaxRingTimeout
        startOrResumeLooping(
            context = context,
            soundType = soundType,
            soundId = soundId,
            soundUri = soundUri,
            volumePercent = volumePercent,
            wakeStyle = wakeStyle,
            gentleRampSeconds = gentleRampSeconds,
            extraLoudRampSeconds = extraLoudRampSeconds,
            isResume = false
        )
    }

    @Synchronized
    fun pauseRing(context: Context) {
        if (isPlayingPreview) return
        stopRampTimer()
        isRingPaused = true
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) {
                    mp.pause()
                }
            }
        } catch (t: Throwable) {
            Log.e(TAG, "pauseRing failed", t)
        }
    }

    @Synchronized
    fun resumeRing(context: Context) {
        if (isPlayingPreview) return
        startOrResumeLooping(
            context = context,
            soundType = lastSoundType,
            soundId = lastSoundId,
            soundUri = lastSoundUri,
            volumePercent = activeVolumePercent,
            wakeStyle = "intense",
            gentleRampSeconds = activeGentleRampSec,
            extraLoudRampSeconds = activeExtraLoudRampSec,
            isResume = true
        )
    }

    /**
     * Single shared looping playback entry point used by BOTH the initial alarm ring
     * and the "ring again on task timeout" path so both paths behave identically.
     */
    private fun startOrResumeLooping(
        context: Context,
        soundType: String,
        soundId: String,
        soundUri: String?,
        volumePercent: Int,
        wakeStyle: String,
        gentleRampSeconds: Int,
        extraLoudRampSeconds: Int,
        isResume: Boolean
    ) {
        val appCtx = context.applicationContext
        val now = System.currentTimeMillis()
        isRingPaused = false
        lastSoundType = soundType
        lastSoundId = soundId
        lastSoundUri = soundUri

        if (!isResume || ringSessionStartMs <= 0L) {
            ringSessionStartMs = now
        }
        val elapsedMs = (now - ringSessionStartMs).coerceAtLeast(0L)
        val remainingMs = MAX_RING_DURATION_MS - elapsedMs
        if (remainingMs <= 0L) {
            Log.i(TAG, "Max 30-min ring duration already elapsed; stopping")
            val cb = onMaxRingTimeoutCallback
            stop(appCtx)
            cb?.invoke()
            return
        }

        // Fast path: if resuming an already-prepared paused MediaPlayer, restart it cleanly.
        val existingMp = mediaPlayer
        if (isResume && existingMp != null) {
            try {
                applyEffectiveFraction(appCtx, activeVolumePercent / 100f)
                existingMp.isLooping = true
                if (!existingMp.isPlaying) {
                    existingMp.start()
                }
                scheduleMaxRingTimeout(appCtx, remainingMs)
                return
            } catch (t: Throwable) {
                Log.e(TAG, "Resume existing MediaPlayer failed; recreating", t)
            }
        }

        scheduleMaxRingTimeout(appCtx, remainingMs)
        startInternal(
            context = appCtx,
            soundType = soundType,
            soundId = soundId,
            soundUri = soundUri,
            volumePercent = volumePercent,
            wakeStyle = wakeStyle,
            gentleRampSeconds = gentleRampSeconds,
            extraLoudRampSeconds = extraLoudRampSeconds,
            preview = false
        )
    }

    private fun scheduleMaxRingTimeout(appCtx: Context, remainingMs: Long) {
        maxRingTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        val timeoutTask = Runnable {
            Log.i(TAG, "30-min max ring timeout reached; auto-stopping alarm")
            val cb = onMaxRingTimeoutCallback
            stop(appCtx)
            cb?.invoke()
        }
        maxRingTimeoutRunnable = timeoutTask
        mainHandler.postDelayed(timeoutTask, remainingMs.coerceAtLeast(1_000L))
    }

    fun startPreview(
        context: Context,
        soundType: String,
        soundId: String,
        soundUri: String?,
        volumePercent: Int,
        wakeStyle: String,
        gentleRampSeconds: Int,
        extraLoudRampSeconds: Int,
        durationMs: Long = 3000L
    ) {
        val appCtx = context.applicationContext
        startInternal(
            context = appCtx,
            soundType = soundType,
            soundId = soundId,
            soundUri = soundUri,
            volumePercent = volumePercent,
            wakeStyle = wakeStyle,
            gentleRampSeconds = gentleRampSeconds,
            extraLoudRampSeconds = extraLoudRampSeconds,
            preview = true
        )
        if (durationMs > 0L) {
            val stopTask = Runnable { stopPreview(appCtx) }
            previewStopRunnable = stopTask
            mainHandler.postDelayed(stopTask, durationMs.coerceIn(500L, 180_000L))
        }
    }

    fun updatePreviewVolume(context: Context, volumePercent: Int) {
        if (!isPlayingPreview || mediaPlayer == null) return
        activeVolumePercent = volumePercent.coerceIn(10, 100)
        applyEffectiveFraction(context.applicationContext, activeVolumePercent / 100f)
    }

    fun stopPreview(context: Context) {
        if (isPlayingPreview) {
            stop(context)
        }
    }

    @Synchronized
    fun stop(context: Context) {
        val appCtx = context.applicationContext
        stopRampTimer()
        maxRingTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        maxRingTimeoutRunnable = null
        onMaxRingTimeoutCallback = null
        ringSessionStartMs = 0L
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) {
                    mp.stop()
                }
                mp.release()
            }
        } catch (t: Throwable) {
            Log.e(TAG, "stop() failed", t)
        }
        mediaPlayer = null
        isPlayingPreview = false
        isRingPaused = false
        abandonAudioFocus(appCtx)
        restorePreviousAlarmVolume(appCtx)
    }

    private fun startInternal(
        context: Context,
        soundType: String,
        soundId: String,
        soundUri: String?,
        volumePercent: Int,
        wakeStyle: String,
        gentleRampSeconds: Int,
        extraLoudRampSeconds: Int,
        preview: Boolean
    ) {
        // Stop any existing playback without restoring volume mid-switch if already saved
        stopRampTimer()
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) mp.stop()
                mp.release()
            }
        } catch (_: Exception) {
        }
        mediaPlayer = null

        activeVolumePercent = volumePercent.coerceIn(10, 100)
        activeStyle = wakeStyle
        activeGentleRampSec = gentleRampSeconds.coerceIn(5, 180)
        activeExtraLoudRampSec = extraLoudRampSeconds.coerceIn(10, 300)
        isPlayingPreview = preview

        savePreviousAlarmVolumeIfNeeded(context)
        requestAlarmAudioFocus(context)

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val player = MediaPlayer()
        try {
            player.setAudioAttributes(attrs)
            if (!preview) {
                try {
                    player.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
                } catch (t: Throwable) {
                    Log.w(TAG, "setWakeMode unavailable", t)
                }
            }
            if (!configureDataSourceWithFallback(context, player, soundType, soundId, soundUri)) {
                player.release()
                restorePreviousAlarmVolume(context)
                return
            }
            player.isLooping = true
            player.prepare()
            mediaPlayer = player

            // For editor preview, play immediately at the chosen slider level so user
            // hears the selected sound clearly; for real ring, honor wakeStyle ramp.
            val initialFraction = if (preview) {
                activeVolumePercent / 100f
            } else {
                when (activeStyle) {
                    "gentle" -> 0.10f
                    else -> activeVolumePercent / 100f
                }
            }
            applyEffectiveFraction(context, initialFraction)
            player.start()
            Log.i(TAG, "MediaPlayer started (preview=$preview, soundType=$soundType, soundId=$soundId, style=$activeStyle)")

            if (!preview && (activeStyle == "gentle" || activeStyle == "extraLoud")) {
                startRampTimer(context)
            }
        } catch (t: Throwable) {
            Log.e(TAG, "MediaPlayer start failed (preview=$preview, soundId=$soundId)", t)
            try {
                player.release()
            } catch (_: Exception) {
            }
            mediaPlayer = null
            abandonAudioFocus(context)
            restorePreviousAlarmVolume(context)
        }
    }

    private fun configureDataSourceWithFallback(
        context: Context,
        player: MediaPlayer,
        soundType: String,
        soundId: String,
        soundUri: String?
    ): Boolean {
        // 1. Primary requested source
        try {
            when (soundType) {
                "device" -> {
                    if (!soundUri.isNullOrBlank()) {
                        player.setDataSource(context, Uri.parse(soundUri))
                        return true
                    }
                }
                "nature" -> {
                    val safeId = soundId.replace(Regex("[^a-z0-9_]"), "")
                    if (safeId.isNotEmpty()) {
                        // 1) Bundled local Flutter asset (100% offline)
                        try {
                            val afd = context.assets.openFd("flutter_assets/assets/sounds/nature_$safeId.mp3")
                            try {
                                player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                                return true
                            } finally {
                                afd.close()
                            }
                        } catch (_: Exception) {
                        }
                        // 2) Legacy local cache fallback
                        val cached = File(File(context.filesDir, "nature_sounds"), "$safeId.mp3")
                        if (cached.exists() && cached.length() > 1024L) {
                            player.setDataSource(cached.absolutePath)
                            return true
                        }
                    }
                    // 3) Fallback -> soft_chimes
                    val softUri = Uri.parse("android.resource://${context.packageName}/${R.raw.soft_chimes}")
                    player.setDataSource(context, softUri)
                    return true
                }
                else -> {
                    val resId = resolveRawResId(soundId)
                    val rawUri = Uri.parse("android.resource://${context.packageName}/$resId")
                    player.setDataSource(context, rawUri)
                    return true
                }
            }
        } catch (_: Exception) {
            try {
                player.reset()
                player.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
            } catch (_: Exception) {
            }
        }

        // 2. Fallback to device default alarm tone
        try {
            val defaultUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            if (defaultUri != null) {
                player.setDataSource(context, defaultUri)
                return true
            }
        } catch (_: Exception) {
            try {
                player.reset()
                player.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
            } catch (_: Exception) {
            }
        }

        // 3. Final guaranteed fallback: bundled alarm_classic_beep
        return try {
            val fallbackUri = Uri.parse(
                "android.resource://${context.packageName}/${R.raw.alarm_classic_beep}"
            )
            player.setDataSource(context, fallbackUri)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveRawResId(soundId: String): Int = when (soundId) {
        "alarm_classic_beep" -> R.raw.alarm_classic_beep
        "alarm_escalating" -> R.raw.alarm_escalating
        "alarm_siren" -> R.raw.alarm_siren
        "alarm_buzzer" -> R.raw.alarm_buzzer
        "alarm_bell" -> R.raw.alarm_bell
        "alarm_rapid_pulse" -> R.raw.alarm_rapid_pulse
        "alarm_two_tone" -> R.raw.alarm_two_tone
        "soft_chimes" -> R.raw.soft_chimes
        else -> R.raw.alarm_classic_beep
    }

    private fun startRampTimer(context: Context) {
        stopRampTimer()
        rampStartMs = System.currentTimeMillis()
        val appCtx = context.applicationContext
        val runnable = object : Runnable {
            override fun run() {
                if (mediaPlayer == null) return
                val elapsedSec = (System.currentTimeMillis() - rampStartMs) / 1000f
                val targetFrac = (activeVolumePercent / 100f).coerceIn(0.10f, 1.0f)

                val (currentFrac, done) = when (activeStyle) {
                    "gentle" -> {
                        val dur = activeGentleRampSec.toFloat().coerceAtLeast(1f)
                        val p = (elapsedSec / dur).coerceIn(0f, 1f)
                        val f = 0.10f + (targetFrac - 0.10f) * p
                        Pair(f.coerceIn(0.10f, targetFrac), p >= 1f)
                    }
                    "extraLoud" -> {
                        val dur = activeExtraLoudRampSec.toFloat().coerceAtLeast(1f)
                        val p = (elapsedSec / dur).coerceIn(0f, 1f)
                        val f = targetFrac + (1.0f - targetFrac) * p
                        Pair(f.coerceIn(targetFrac, 1.0f), p >= 1f)
                    }
                    else -> Pair(targetFrac, true)
                }

                applyEffectiveFraction(appCtx, currentFrac)
                if (!done) {
                    mainHandler.postDelayed(this, 250L)
                }
            }
        }
        rampRunnable = runnable
        mainHandler.postDelayed(runnable, 250L)
    }

    private fun stopRampTimer() {
        rampRunnable?.let { mainHandler.removeCallbacks(it) }
        rampRunnable = null
        previewStopRunnable?.let { mainHandler.removeCallbacks(it) }
        previewStopRunnable = null
    }

    /**
     * Maps [fraction] (`0.05..1.0` of device max alarm volume) smoothly onto
     * discrete hardware `STREAM_ALARM` steps + fine `MediaPlayer.setVolume` gain.
     * Never exceeds `getStreamMaxVolume(STREAM_ALARM)`.
     */
    private fun applyEffectiveFraction(context: Context, fraction: Float) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1)
        val clamped = fraction.coerceIn(0.05f, 1.0f)
        val exactUnits = clamped * maxVol
        val streamIndex = ceil(exactUnits.toDouble()).toInt().coerceIn(1, maxVol)
        val fineGain = (exactUnits / streamIndex.toFloat()).coerceIn(0.08f, 1.0f)

        try {
            if (am.getStreamVolume(AudioManager.STREAM_ALARM) != streamIndex) {
                am.setStreamVolume(AudioManager.STREAM_ALARM, streamIndex, 0)
            }
        } catch (_: Exception) {
        }
        try {
            mediaPlayer?.setVolume(fineGain, fineGain)
        } catch (_: Exception) {
        }
    }

    private fun savePreviousAlarmVolumeIfNeeded(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getInt(KEY_SAVED_PREV_VOL, -1) >= 0) return
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val current = am.getStreamVolume(AudioManager.STREAM_ALARM)
        prefs.edit().putInt(KEY_SAVED_PREV_VOL, current).apply()
    }

    private fun restorePreviousAlarmVolume(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val prev = prefs.getInt(KEY_SAVED_PREV_VOL, -1)
        if (prev < 0) return
        prefs.edit().putInt(KEY_SAVED_PREV_VOL, -1).apply()
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1)
        try {
            am.setStreamVolume(AudioManager.STREAM_ALARM, prev.coerceIn(0, maxVol), 0)
        } catch (_: Exception) {
        }
    }

    private fun requestAlarmAudioFocus(context: Context) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
                    .setAudioAttributes(attrs)
                    .setAcceptsDelayedFocusGain(false)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    null,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonAudioFocus(context: Context) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                (audioFocusRequest as? AudioFocusRequest)?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
    }
}
