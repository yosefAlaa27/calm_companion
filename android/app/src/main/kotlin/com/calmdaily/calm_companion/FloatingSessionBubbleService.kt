package com.calmdaily.calm_companion

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import androidx.annotation.Keep

/**
 * Legacy compatibility shim.
 * The floating pill overlay is now owned exclusively by [FloatingPillController] inside
 * [WellbeingMonitorService] to eliminate multi-service IPC races, BackgroundServiceStartNotAllowedException,
 * and duplicate WindowManager views.
 */
@Keep
class FloatingSessionBubbleService : Service() {
    companion object {
        fun hide(context: Context) {
            try {
                context.stopService(Intent(context, FloatingSessionBubbleService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        MizanPillLogger.d(this, "Legacy FloatingSessionBubbleService invoked; stopping immediately")
        stopSelf()
        return START_NOT_STICKY
    }
}
