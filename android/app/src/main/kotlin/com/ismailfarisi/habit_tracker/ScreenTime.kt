package com.ismailfarisi.habit_tracker

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import java.io.ByteArrayOutputStream
import java.util.Calendar

/**
 * Screen time through Android's Usage access permission, which only reports how long apps were in
 * front. App limits and bedtime are left to the phone's own Digital Wellbeing: an accessibility
 * service could pause apps, but banking apps refuse to run while a sideloaded one is enabled.
 */
object ScreenTime {
    private const val GOOGLE_WELLBEING = "com.google.android.apps.wellbeing"
    private const val SAMSUNG_WELLBEING = "com.samsung.android.forest"

    // UsageEvents.Event types; literals so they also read on older SDKs.
    private const val RESUMED = 1 // ACTIVITY_RESUMED / MOVE_TO_FOREGROUND
    private const val PAUSED = 2 // ACTIVITY_PAUSED / MOVE_TO_BACKGROUND
    private const val SCREEN_OFF = 16 // SCREEN_NON_INTERACTIVE (API 28)
    private const val LOCKED = 17 // KEYGUARD_SHOWN (API 28)

    fun hasAccess(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java) ?: return false
        val mode = if (Build.VERSION.SDK_INT >= 29) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        } else {
            @Suppress("DEPRECATION")
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    fun openUsageAccess(context: Context) {
        val app = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${context.packageName}"))
        if (!start(context, app)) start(context, Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
    }

    /** Opens Digital Wellbeing (Google or Samsung). Returns what opened: wellbeing or settings. */
    fun openWellbeing(context: Context): String {
        val pm = context.packageManager
        val candidates = listOfNotNull(
            Intent().setClassName(GOOGLE_WELLBEING, "$GOOGLE_WELLBEING.settings.TopLevelSettingsActivity"),
            pm.getLaunchIntentForPackage(GOOGLE_WELLBEING),
            Intent().setClassName(SAMSUNG_WELLBEING, "$SAMSUNG_WELLBEING.launcher.LauncherActivity"),
            pm.getLaunchIntentForPackage(SAMSUNG_WELLBEING),
        )
        if (candidates.any { start(context, it) }) return "wellbeing"
        start(context, Intent(Settings.ACTION_SETTINGS))
        return "settings"
    }

    private fun start(context: Context, intent: Intent): Boolean = try {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    /**
     * Today's time in front and opens per app, most used first, without this app, the home screen
     * or apps that can't be opened from the launcher. Empty without Usage access.
     */
    fun today(context: Context, limit: Int): List<Map<String, Any>> {
        if (!hasAccess(context)) return emptyList()
        val usm = context.getSystemService(UsageStatsManager::class.java) ?: return emptyList()
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val now = System.currentTimeMillis()
        val time = HashMap<String, Long>()
        val opens = HashMap<String, Int>()
        val seen = HashSet<String>()
        var front: String? = null
        var since = 0L
        var lastOpened: String? = null

        fun close(at: Long) {
            front?.let { time[it] = (time[it] ?: 0L) + (at - since).coerceAtLeast(0L) }
            front = null
        }

        val events = usm.queryEvents(start, now)
        val e = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            val pkg = e.packageName ?: continue
            when (e.eventType) {
                RESUMED -> if (front != pkg) {
                    close(e.timeStamp)
                    front = pkg
                    since = e.timeStamp
                    seen.add(pkg)
                    if (lastOpened != pkg) opens[pkg] = (opens[pkg] ?: 0) + 1
                    lastOpened = pkg
                }
                PAUSED -> when {
                    front == pkg -> close(e.timeStamp)
                    // Already open at midnight: count from the start of the day.
                    front == null && pkg !in seen -> {
                        time[pkg] = (time[pkg] ?: 0L) + (e.timeStamp - start)
                        seen.add(pkg)
                    }
                }
                SCREEN_OFF, LOCKED -> {
                    close(e.timeStamp)
                    lastOpened = null
                }
            }
        }
        close(now)

        val pm = context.packageManager
        val home = pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)
            .map { it.activityInfo.packageName }.toSet()
        return time.entries
            .filter { (pkg, ms) ->
                ms >= 60_000 && pkg != context.packageName && pkg !in home && pm.getLaunchIntentForPackage(pkg) != null
            }
            .sortedByDescending { it.value }
            .take(limit)
            .map { (pkg, ms) ->
                buildMap<String, Any> {
                    put("package", pkg)
                    put("name", runCatching { pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString() }.getOrDefault(pkg))
                    put("ms", ms)
                    put("opens", opens[pkg] ?: 0)
                    icon(context, pkg)?.let { put("icon", it) }
                }
            }
    }

    private fun icon(context: Context, pkg: String): ByteArray? = runCatching {
        val d = context.packageManager.getApplicationIcon(pkg)
        val b = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, 96, 96)
        d.draw(Canvas(b))
        ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }.getOrNull()
}
