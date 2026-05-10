package com.technion.android.focusbloom

import android.accessibilityservice.AccessibilityService
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.TextView

class FocusModeBlockerAccessibilityService : AccessibilityService() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var lastBlockedPackage: String? = null
    private var lastBlockedAtMs: Long = 0L
    private var messageOverlay: View? = null
    private var messageOverlayDismissTask: Runnable? = null

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val eventType = event?.eventType ?: return
        if (
            eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }

        val pkg = event?.packageName?.toString()?.trim().orEmpty()
        if (pkg.isEmpty() || pkg == packageName) return
        if (!FocusModeGuardController.isGuardActive(this)) return
        if (!FocusModeGuardController.isPackageBlocked(this, pkg)) return

        val now = SystemClock.elapsedRealtime()
        val shouldShowMessage =
            lastBlockedPackage != pkg || now - lastBlockedAtMs > 1200L
        performGlobalAction(GLOBAL_ACTION_BACK)
        performGlobalAction(GLOBAL_ACTION_HOME)
        if (shouldShowMessage) {
            val timerLeft = formattedTimeLeft()
            mainHandler.postDelayed(
                {
                    showBlockedOverlay(
                        "Focus Mode is active. Stay on your task.\nTime left: $timerLeft",
                    )
                },
                120L
            )
            lastBlockedPackage = pkg
            lastBlockedAtMs = now
        }
        // Reinforce once after a short delay for apps that re-grab focus.
        mainHandler.postDelayed(
            {
                performGlobalAction(GLOBAL_ACTION_HOME)
            },
            120L
        )
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        super.onDestroy()
        removeBlockedOverlay()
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

    private fun showBlockedOverlay(message: String) {
        val windowManager = getSystemService(WINDOW_SERVICE) as? WindowManager ?: return
        removeBlockedOverlay()
        val view =
            TextView(this).apply {
                text = message
                setTextColor(Color.WHITE)
                textSize = 14f
                gravity = Gravity.CENTER
                setPadding(36, 24, 36, 24)
                setBackgroundColor(Color.parseColor("#CC1F2937"))
            }
        val params =
            WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
                y = 120
            }
        try {
            windowManager.addView(view, params)
            messageOverlay = view
            val dismissTask = Runnable { removeBlockedOverlay() }
            messageOverlayDismissTask = dismissTask
            mainHandler.postDelayed(dismissTask, 1800L)
        } catch (_: Throwable) {
            removeBlockedOverlay()
        }
    }

    private fun removeBlockedOverlay() {
        val dismissTask = messageOverlayDismissTask
        if (dismissTask != null) {
            mainHandler.removeCallbacks(dismissTask)
            messageOverlayDismissTask = null
        }
        val overlay = messageOverlay ?: return
        val windowManager = getSystemService(WINDOW_SERVICE) as? WindowManager ?: return
        try {
            windowManager.removeViewImmediate(overlay)
        } catch (_: Throwable) {
            // Ignore.
        } finally {
            messageOverlay = null
        }
    }
}
