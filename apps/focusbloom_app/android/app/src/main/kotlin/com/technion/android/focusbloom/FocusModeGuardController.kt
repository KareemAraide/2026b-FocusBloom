package com.technion.android.focusbloom

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.os.Build

object FocusModeGuardController {
    private const val guardPrefsName = "focus_mode_guard"
    private const val guardActiveKey = "active"
    private const val guardStrictKey = "strict_mode"
    private const val guardRingerBeforeKey = "ringer_before"
    private const val guardDndBeforeKey = "dnd_before"
    private const val guardBlockedAppsKey = "blocked_apps"
    private const val guardSessionEndAtMsKey = "session_end_at_ms"

    fun saveSessionGuard(
        context: Context,
        strictMode: Boolean,
        ringerModeBefore: String?,
        dndBefore: Boolean?,
        blockedApps: Set<String>,
        sessionEndEpochMs: Long?
    ) {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        prefs.edit()
            .putBoolean(guardActiveKey, true)
            .putBoolean(guardStrictKey, strictMode)
            .putString(guardRingerBeforeKey, ringerModeBefore)
            .putStringSet(guardBlockedAppsKey, blockedApps)
            .apply {
                if (dndBefore == null) {
                    remove(guardDndBeforeKey)
                } else {
                    putBoolean(guardDndBeforeKey, dndBefore)
                }
                if (sessionEndEpochMs == null) {
                    remove(guardSessionEndAtMsKey)
                } else {
                    putLong(guardSessionEndAtMsKey, sessionEndEpochMs)
                }
            }
            .apply()
    }

    fun clearSessionGuard(context: Context) {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        prefs.edit()
            .remove(guardActiveKey)
            .remove(guardStrictKey)
            .remove(guardRingerBeforeKey)
            .remove(guardDndBeforeKey)
            .remove(guardBlockedAppsKey)
            .remove(guardSessionEndAtMsKey)
            .apply()
    }

    fun isGuardActive(context: Context): Boolean {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        return prefs.getBoolean(guardActiveKey, false)
    }

    fun isStrictMode(context: Context): Boolean {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        return prefs.getBoolean(guardStrictKey, false)
    }

    fun blockedApps(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        return prefs.getStringSet(guardBlockedAppsKey, emptySet()) ?: emptySet()
    }

    fun isPackageBlocked(context: Context, packageName: String): Boolean {
        val normalizedPkg = packageName.trim().lowercase()
        if (normalizedPkg.isEmpty()) return false
        return blockedApps(context).any { blocked ->
            val normalizedBlocked = blocked.trim().lowercase()
            normalizedBlocked.isNotEmpty() &&
                (
                    normalizedPkg == normalizedBlocked ||
                        normalizedPkg.startsWith("$normalizedBlocked:") ||
                        normalizedPkg.startsWith("$normalizedBlocked/")
                )
        }
    }

    fun sessionEndEpochMs(context: Context): Long? {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        if (!prefs.contains(guardSessionEndAtMsKey)) return null
        return prefs.getLong(guardSessionEndAtMsKey, 0L)
    }

    fun restoreAndClearSessionGuardIfNeeded(context: Context) {
        restoreAndClearSessionGuard(context, ignoreStrictMode = false)
    }

    fun restoreAndClearSessionGuard(
        context: Context,
        ignoreStrictMode: Boolean = false
    ) {
        val prefs = context.getSharedPreferences(guardPrefsName, Context.MODE_PRIVATE)
        val active = prefs.getBoolean(guardActiveKey, false)
        if (!active) return

        val strictMode = prefs.getBoolean(guardStrictKey, false)
        if (strictMode && !ignoreStrictMode) {
            return
        }

        val ringerBefore = prefs.getString(guardRingerBeforeKey, null)
        if (!ringerBefore.isNullOrBlank()) {
            setRingerMode(context, ringerBefore)
        }

        if (prefs.contains(guardDndBeforeKey)) {
            val dndBefore = prefs.getBoolean(guardDndBeforeKey, false)
            setDoNotDisturbEnabled(context, dndBefore)
        }
        clearSessionGuard(context)
    }

    private fun setRingerMode(context: Context, mode: String): Boolean {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return when (mode) {
            "silent" -> {
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_SILENT
                    true
                } catch (_: SecurityException) {
                    false
                }
            }
            "vibrate" -> {
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_VIBRATE
                    true
                } catch (_: SecurityException) {
                    false
                }
            }
            "normal" -> {
                try {
                    audio.ringerMode = AudioManager.RINGER_MODE_NORMAL
                    true
                } catch (_: SecurityException) {
                    false
                }
            }
            else -> false
        }
    }

    private fun setDoNotDisturbEnabled(context: Context, enabled: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.isNotificationPolicyAccessGranted) return false
        return try {
            manager.setInterruptionFilter(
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
}
