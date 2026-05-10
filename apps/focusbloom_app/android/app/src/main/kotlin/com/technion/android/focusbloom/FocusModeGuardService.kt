package com.technion.android.focusbloom

import android.app.AppOpsManager
import android.app.Service
import android.app.usage.UsageStats
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.IBinder
import android.os.SystemClock
import android.widget.Toast

class FocusModeGuardService : Service() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var lastBlockedPackage: String? = null
    private var lastBlockedAtMs: Long = 0L
    private val pollRunnable =
        object : Runnable {
            override fun run() {
                enforceBlockedForegroundApp()
                mainHandler.postDelayed(this, 350L)
            }
        }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        mainHandler.removeCallbacks(pollRunnable)
        mainHandler.post(pollRunnable)
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        FocusModeGuardController.restoreAndClearSessionGuardIfNeeded(this)
        mainHandler.removeCallbacks(pollRunnable)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(pollRunnable)
        super.onDestroy()
    }

    private fun enforceBlockedForegroundApp() {
        if (!FocusModeGuardController.isGuardActive(this)) return
        val topPackage = currentForegroundPackage() ?: return
        if (topPackage == packageName) return
        if (!FocusModeGuardController.isPackageBlocked(this, topPackage)) return
        val now = SystemClock.elapsedRealtime()
        val shouldShowMessage =
            lastBlockedPackage != topPackage || now - lastBlockedAtMs > 1200L
        val homeIntent =
            Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
        startActivity(homeIntent)
        if (shouldShowMessage) {
            val timerLeft = formattedTimeLeft()
            mainHandler.postDelayed(
                {
                    Toast.makeText(
                        this,
                        "Focus Mode is active. Stay on your task.\nTime left: $timerLeft",
                        Toast.LENGTH_LONG
                    ).show()
                },
                120L
            )
            lastBlockedPackage = topPackage
            lastBlockedAtMs = now
        }
    }

    private fun formattedTimeLeft(): String {
        val endAt = FocusModeGuardController.sessionEndEpochMs(this) ?: return "--:--"
        val msLeft = (endAt - System.currentTimeMillis()).coerceAtLeast(0L)
        val totalSeconds = msLeft / 1000L
        val hours = totalSeconds / 3600L
        val minutes = (totalSeconds % 3600L) / 60L
        val seconds = totalSeconds % 60L
        return if (hours > 0) {
            "%02d:%02d:%02d".format(hours, minutes, seconds)
        } else {
            "%02d:%02d".format(minutes, seconds)
        }
    }

    private fun currentForegroundPackage(): String? {
        if (!hasUsageAccessPermission()) return null
        val usage = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - 15000L
        val events = usage.queryEvents(start, end)
        val event = UsageEvents.Event()
        var top: String? = null
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.packageName.isNullOrBlank()) continue
            if (
                event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
            ) {
                top = event.packageName
            }
        }
        if (!top.isNullOrBlank()) return top

        // Fallback: last-time-used app in a short window.
        val stats = usage.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
        if (stats.isNullOrEmpty()) return null
        val latest = stats.maxByOrNull(UsageStats::getLastTimeUsed)
        return latest?.packageName
    }

    private fun hasUsageAccessPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return false
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = appOps.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS,
            android.os.Process.myUid(),
            packageName
        )
        if (mode == AppOpsManager.MODE_ALLOWED) return true
        if (mode != AppOpsManager.MODE_DEFAULT) return false

        // Some devices report MODE_DEFAULT even when Usage Access is effectively usable.
        val usage = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - 60_000L
        val stats = usage.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
        return !stats.isNullOrEmpty()
    }
}
