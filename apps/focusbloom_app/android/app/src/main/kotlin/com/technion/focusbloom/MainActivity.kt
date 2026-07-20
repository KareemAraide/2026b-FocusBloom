package com.technion.focusbloom

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Base64
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "focusbloom/focus_mode"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureEdgeToEdge()
    }

    private fun configureEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    handleFocusModeCall(call, result)
                } catch (ex: Throwable) {
                    result.error("focus_mode_error", ex.message, null)
                }
            }
    }

    private fun handleFocusModeCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getRingerMode" -> result.success(getRingerMode())
            "setRingerMode" -> {
                val mode = call.argument<String>("mode") ?: "keep"
                result.success(setRingerMode(mode))
            }
            "hasDoNotDisturbPermission" -> {
                result.success(hasDoNotDisturbPermission())
            }
            "isDoNotDisturbEnabled" -> {
                result.success(isDoNotDisturbEnabled())
            }
            "setDoNotDisturbEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                result.success(setDoNotDisturbEnabled(enabled))
            }
            "openDoNotDisturbSettings" -> {
                openSettings(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                result.success(true)
            }
            "hasAppBlockingPermission" -> {
                result.success(hasAppBlockingPermission())
            }
            "openAppBlockingSettings" -> {
                openSettings(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                result.success(true)
            }
            "getLaunchableApps" -> {
                result.success(getLaunchableApps())
            }
            "startSessionGuard" -> {
                val strictMode = call.argument<Boolean>("strictMode") ?: false
                val ringerModeBefore = call.argument<String>("ringerModeBefore")
                val dndBefore = call.argument<Boolean>("dndBefore")
                val sessionEndEpochMsNumber = call.argument<Number>("sessionEndEpochMs")
                val blockedApps = (call.argument<List<String>>("blockedApps") ?: emptyList())
                    .map { it.trim() }
                    .filter { it.isNotEmpty() }
                    .toSet()
                startSessionGuard(
                    strictMode = strictMode,
                    ringerModeBefore = ringerModeBefore,
                    dndBefore = dndBefore,
                    blockedApps = blockedApps,
                    sessionEndEpochMs = sessionEndEpochMsNumber?.toLong()
                )
                result.success(true)
            }
            "clearSessionGuard" -> {
                clearSessionGuard()
                result.success(true)
            }
            "restoreAndClearSessionGuard" -> {
                restoreAndClearSessionGuard()
                result.success(true)
            }
            "getSessionGuardState" -> {
                result.success(getSessionGuardState())
            }
            else -> result.notImplemented()
        }
    }

    override fun onDestroy() {
        if (isFinishing && !isChangingConfigurations) {
            FocusModeGuardController.restoreAndClearSessionGuardIfNeeded(this)
        }
        super.onDestroy()
    }

    private fun audioManager(): AudioManager {
        return getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }

    private fun notificationManager(): NotificationManager {
        return getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    }

    private fun getRingerMode(): String {
        return when (audioManager().ringerMode) {
            AudioManager.RINGER_MODE_SILENT -> "silent"
            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            else -> "normal"
        }
    }

    private fun setRingerMode(mode: String): Boolean {
        val audio = audioManager()
        return when (mode) {
            "silent" -> {
                // On modern Android versions/emulators, a SILENT request may be internally
                // downgraded (e.g. to vibrate) without throwing. Verify after setting.
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_SILENT
                } catch (_: SecurityException) {
                    // Fall through to DND fallback below when available.
                }
                if (getRingerMode() == "silent") {
                    return true
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                    hasDoNotDisturbPermission()
                ) {
                    try {
                        notificationManager().setInterruptionFilter(
                            NotificationManager.INTERRUPTION_FILTER_NONE
                        )
                        return isDoNotDisturbEnabled()
                    } catch (_: SecurityException) {
                        // Ignore and continue to final failure below.
                    }
                }
                false
            }
            "vibrate" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                    hasDoNotDisturbPermission()
                ) {
                    try {
                        notificationManager().setInterruptionFilter(
                            NotificationManager.INTERRUPTION_FILTER_ALL
                        )
                    } catch (_: SecurityException) {
                        // Keep best-effort behavior and continue with ringer mode.
                    }
                }
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_VIBRATE
                    getRingerMode() == "vibrate"
                } catch (_: SecurityException) {
                    false
                }
            }
            "normal" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                    hasDoNotDisturbPermission()
                ) {
                    try {
                        notificationManager().setInterruptionFilter(
                            NotificationManager.INTERRUPTION_FILTER_ALL
                        )
                    } catch (_: SecurityException) {
                        // Keep best-effort behavior and continue with ringer mode.
                    }
                }
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_NORMAL
                    getRingerMode() == "normal"
                } catch (_: SecurityException) {
                    false
                }
            }
            else -> false
        }
    }

    private fun hasDoNotDisturbPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return notificationManager().isNotificationPolicyAccessGranted
    }

    private fun isDoNotDisturbEnabled(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        return notificationManager().currentInterruptionFilter !=
            NotificationManager.INTERRUPTION_FILTER_ALL
    }

    private fun setDoNotDisturbEnabled(enabled: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        if (!hasDoNotDisturbPermission()) return false
        return try {
            notificationManager().setInterruptionFilter(
                if (enabled) {
                    NotificationManager.INTERRUPTION_FILTER_PRIORITY
                } else {
                    NotificationManager.INTERRUPTION_FILTER_ALL
                }
            )
            true
        } catch (_: SecurityException) {
            false
        }
    }

    private fun hasAppBlockingPermission(): Boolean {
        val accessibilityEnabled = Settings.Secure.getInt(
            contentResolver,
            Settings.Secure.ACCESSIBILITY_ENABLED,
            0
        ) == 1
        if (!accessibilityEnabled) return false
        val fullClassName = FocusModeBlockerAccessibilityService::class.java.name
        val serviceIdFull = "$packageName/$fullClassName"
        val serviceIdShort = "$packageName/.${FocusModeBlockerAccessibilityService::class.java.simpleName}"
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        if (enabled.isBlank()) return false
        return enabled.split(':').any { raw ->
            val entry = raw.trim()
            if (entry.isEmpty()) return@any false
            entry.equals(serviceIdFull, ignoreCase = true) ||
                entry.equals(serviceIdShort, ignoreCase = true) ||
                entry.endsWith("/$fullClassName", ignoreCase = true) ||
                entry.endsWith(
                    "/.${FocusModeBlockerAccessibilityService::class.java.simpleName}",
                    ignoreCase = true
                )
        }
    }

    private fun openSettings(action: String) {
        val intent = Intent(action).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun startSessionGuard(
        strictMode: Boolean,
        ringerModeBefore: String?,
        dndBefore: Boolean?,
        blockedApps: Set<String>,
        sessionEndEpochMs: Long?
    ) {
        FocusModeGuardController.saveSessionGuard(
            context = this,
            strictMode = strictMode,
            ringerModeBefore = ringerModeBefore,
            dndBefore = dndBefore,
            blockedApps = blockedApps,
            sessionEndEpochMs = sessionEndEpochMs
        )
        startService(Intent(this, FocusModeGuardService::class.java))
    }

    private fun clearSessionGuard() {
        FocusModeGuardController.clearSessionGuard(this)
        stopService(Intent(this, FocusModeGuardService::class.java))
    }

    private fun restoreAndClearSessionGuard() {
        FocusModeGuardController.restoreAndClearSessionGuard(
            context = this,
            ignoreStrictMode = true
        )
        stopService(Intent(this, FocusModeGuardService::class.java))
    }

    private fun getSessionGuardState(): Map<String, Any?> {
        return mapOf(
            "active" to FocusModeGuardController.isGuardActive(this),
            "strictMode" to FocusModeGuardController.isStrictMode(this),
            "sessionEndEpochMs" to FocusModeGuardController.sessionEndEpochMs(this)
        )
    }

    private fun getLaunchableApps(): List<Map<String, String>> {
        val packageManager = packageManager
        val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val launchableActivities = packageManager.queryIntentActivities(launcherIntent, 0)
        val apps = ArrayList<Map<String, String>>()
        val seenPackages = mutableSetOf<String>()
        for (activityInfo in launchableActivities.mapNotNull { it.activityInfo }) {
            val packageName = activityInfo.packageName
            if (packageName == this.packageName) {
                continue
            }
            if (!seenPackages.add(packageName)) {
                continue
            }
            val label = activityInfo.loadLabel(packageManager)?.toString()?.trim().orEmpty()
            if (label.isEmpty()) continue
            val drawable = try {
                activityInfo.loadIcon(packageManager)
            } catch (_: Throwable) {
                null
            }
            val iconBase64 = drawable?.let(::drawableToBase64Png).orEmpty()
            apps.add(
                mapOf(
                    "id" to packageName,
                    "label" to label,
                    "iconBase64" to iconBase64
                )
            )
        }
        apps.sortBy { (it["label"] ?: "").lowercase() }
        return apps
    }

    private fun drawableToBase64Png(drawable: Drawable): String {
        val bitmap = when (drawable) {
            is BitmapDrawable -> drawable.bitmap
            else -> {
                val width = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else 96
                val height = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else 96
                val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                bmp
            }
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }
}
