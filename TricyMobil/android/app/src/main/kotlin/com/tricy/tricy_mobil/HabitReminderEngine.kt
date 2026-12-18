package com.tricy.tricy_mobil

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

data class NativeHabitTask(
    val id: String,
    val title: String,
    val description: String,
    val category: String,
    val scheduledTime: String,
    val daysOfWeek: String,
    val xpReward: Int,
    val reminderEnabled: Boolean,
    val reminderMode: String, // "escalate" | "alarm" | "notification"
    val completedToday: Boolean
)

object HabitReminderEngine {
    const val PREFS_NAME = "tricy_native_alarms"
    const val KEY_TASKS_JSON = "tasks_json"
    const val KEY_ESCALATION_MIN = "escalation_minutes"
    const val KEY_API_URL = "api_base_url"
    const val KEY_JWT = "jwt_token"
    const val KEY_PENDING_SYNC = "pending_sync_json"
    const val KEY_ACTIVE_CODES = "active_request_codes"

    const val CHANNEL_NOTIFY = "tricy_habit_notify_v3"
    const val CHANNEL_ALARM = "tricy_habit_alarm_v3"
    const val CHANNEL_CONFIRM = "tricy_habit_confirm_v3"

    const val EXTRA_TASK_ID = "tricy_task_id"
    const val EXTRA_TITLE = "tricy_title"
    const val EXTRA_DESC = "tricy_desc"
    const val EXTRA_CATEGORY = "tricy_category"
    const val EXTRA_TIME = "tricy_time"
    const val EXTRA_DAYS = "tricy_days"
    const val EXTRA_XP = "tricy_xp"
    const val EXTRA_MODE = "tricy_mode"
    const val EXTRA_PHASE = "tricy_phase" // "notify" | "ring"
    const val EXTRA_ESCALATION_SEC = "tricy_escalation_sec"
    const val EXTRA_IS_ESCALATED = "tricy_is_escalated"
    const val EXTRA_IS_TEST = "tricy_is_test"
    const val EXTRA_PROMPT_TASK_ID = "tricy_prompt_task_id"

    const val ACTION_DONE = "com.tricy.tricy_mobil.ACTION_DONE"
    const val ACTION_SKIP = "com.tricy.tricy_mobil.ACTION_SKIP"
    const val ACTION_SNOOZE = "com.tricy.tricy_mobil.ACTION_SNOOZE"
    const val ACTION_DISMISS_ALARM_UI = "com.tricy.tricy_mobil.ACTION_DISMISS_ALARM_UI"

    fun todayKey(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    fun stableBaseId(taskId: String): Int {
        var hash = 0x811c9dc5.toInt()
        for (ch in taskId) {
            hash = hash xor ch.code
            hash *= 0x01000193
        }
        return ((hash and 0x0FFFFFFF) % 500000) * 10 + 10000
    }

    fun notifyRequestCode(taskId: String): Int = stableBaseId(taskId) + 1
    fun ringRequestCode(taskId: String): Int = stableBaseId(taskId) + 2
    fun snoozeRequestCode(taskId: String): Int = stableBaseId(taskId) + 3
    fun notificationId(taskId: String): Int = stableBaseId(taskId) + 4
    fun alarmNotificationId(taskId: String): Int = stableBaseId(taskId) + 5

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val notifyChannel = NotificationChannel(
            CHANNEL_NOTIFY,
            "Görev Hatırlatıcıları",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Yaptım / Yapmadım butonlu görev bildirimleri"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 260, 140, 260)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        nm.createNotificationChannel(notifyChannel)

        val alarmSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        val alarmAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val alarmChannel = NotificationChannel(
            CHANNEL_ALARM,
            "Tam Ekran Görev Alarmları",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Onaylanmayan veya alarm modundaki görevler için çalan tam ekran alarm"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 700, 450, 700)
            setSound(alarmSound, alarmAttrs)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            setBypassDnd(true)
        }
        nm.createNotificationChannel(alarmChannel)

        val confirmChannel = NotificationChannel(
            CHANNEL_CONFIRM,
            "Görev Onay Bildirimleri",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Tamamlanan görev onay mesajları"
            setSound(null, null)
            enableVibration(false)
        }
        nm.createNotificationChannel(confirmChannel)
    }

    fun saveAndSyncTasks(
        context: Context,
        tasksJson: String,
        escalationMinutes: Int,
        apiBaseUrl: String?,
        jwtToken: String?
    ) {
        ensureChannels(context)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        cancelAllScheduledAlarms(context)

        val clampedMin = escalationMinutes.coerceIn(1, 60)
        prefs.edit().apply {
            putString(KEY_TASKS_JSON, tasksJson)
            putInt(KEY_ESCALATION_MIN, clampedMin)
            if (!apiBaseUrl.isNullOrBlank()) putString(KEY_API_URL, apiBaseUrl)
            if (!jwtToken.isNullOrBlank()) putString(KEY_JWT, jwtToken)
            apply()
        }

        val tasks = parseTasks(tasksJson)
        val today = todayKey()
        val trackedCodes = mutableSetOf<String>()

        for (task in tasks) {
            if (task.completedToday) {
                markTaskDecision(context, task.id, "done")
                cancelNotificationAndEscalation(context, task.id)
            }
            if (!task.reminderEnabled) continue

            val skipToday = task.completedToday || isTaskAnsweredToday(context, task.id)
            val scheduledCode = scheduleNextOccurrence(context, task, clampedMin * 60, skipToday)
            if (scheduledCode != null) {
                trackedCodes.add(scheduledCode.toString())
            }
        }

        prefs.edit().putStringSet(KEY_ACTIVE_CODES, trackedCodes).apply()
    }

    fun rescheduleAllFromStorage(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val tasksJson = prefs.getString(KEY_TASKS_JSON, null) ?: return
        val escalationMin = prefs.getInt(KEY_ESCALATION_MIN, 10)
        val baseUrl = prefs.getString(KEY_API_URL, null)
        val jwt = prefs.getString(KEY_JWT, null)
        saveAndSyncTasks(context, tasksJson, escalationMin, baseUrl, jwt)
    }

    fun cancelAllScheduledAlarms(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        // Cancel previously tracked request codes
        val oldCodes = prefs.getStringSet(KEY_ACTIVE_CODES, emptySet()) ?: emptySet()
        for (raw in oldCodes) {
            val code = raw.toIntOrNull() ?: continue
            cancelCode(context, am, code)
        }

        // Also cancel by parsed tasks just in case
        val tasksJson = prefs.getString(KEY_TASKS_JSON, null)
        if (!tasksJson.isNullOrBlank()) {
            for (t in parseTasks(tasksJson)) {
                cancelCode(context, am, notifyRequestCode(t.id))
                cancelCode(context, am, ringRequestCode(t.id))
                cancelCode(context, am, snoozeRequestCode(t.id))
            }
        }
    }

    private fun cancelCode(context: Context, am: AlarmManager, requestCode: Int) {
        val intent = Intent(context, ReminderBroadcastReceiver::class.java)
        val pi = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    fun cancelNotificationAndEscalation(context: Context, taskId: String) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        cancelCode(context, am, ringRequestCode(taskId))
        cancelCode(context, am, snoozeRequestCode(taskId))

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(notificationId(taskId))
        nm.cancel(alarmNotificationId(taskId))

        if (AlarmRingingService.currentTaskId == taskId) {
            context.stopService(Intent(context, AlarmRingingService::class.java))
            context.sendBroadcast(Intent(ACTION_DISMISS_ALARM_UI).setPackage(context.packageName))
        }
    }

    fun markTaskDecision(context: Context, taskId: String, decision: String) {
        if (taskId.startsWith("test_")) return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString("decision_${todayKey()}_$taskId", decision).apply()
    }

    fun clearTaskDecision(context: Context, taskId: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove("decision_${todayKey()}_$taskId").apply()
    }

    fun isTaskAnsweredToday(context: Context, taskId: String): Boolean {
        if (taskId.startsWith("test_")) return false
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return !prefs.getString("decision_${todayKey()}_$taskId", null).isNullOrEmpty()
    }

    fun getTodayDecision(context: Context, taskId: String): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getString("decision_${todayKey()}_$taskId", null)
    }

    fun enqueuePendingSync(context: Context, taskId: String, decision: String) {
        if (taskId.startsWith("test_")) return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString(KEY_PENDING_SYNC, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        val obj = JSONObject().apply {
            put("taskId", taskId)
            put("decision", decision)
            put("date", todayKey())
        }
        arr.put(obj)
        prefs.edit().putString(KEY_PENDING_SYNC, arr.toString()).apply()
    }

    fun consumePendingSync(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PENDING_SYNC, "[]") ?: "[]"
        prefs.edit().putString(KEY_PENDING_SYNC, "[]").apply()
        return raw
    }

    fun scheduleNextOccurrence(
        context: Context,
        task: NativeHabitTask,
        escalationSeconds: Int,
        skipToday: Boolean
    ): Int? {
        val triggerAtMs = computeNextTriggerMillis(task.scheduledTime, task.daysOfWeek, skipToday)
            ?: return null

        val mode = task.reminderMode.lowercase(Locale.US)
        val isDirectAlarm = mode == "alarm"
        val phase = if (isDirectAlarm) "ring" else "notify"
        val reqCode = if (isDirectAlarm) ringRequestCode(task.id) else notifyRequestCode(task.id)

        val intent = buildReminderIntent(
            context = context,
            task = task,
            phase = phase,
            escalationSec = escalationSeconds,
            isEscalated = false,
            isTest = false
        )

        scheduleExactAlarm(
            context = context,
            requestCode = reqCode,
            triggerAtMs = triggerAtMs,
            intent = intent,
            useAlarmClock = isDirectAlarm
        )
        return reqCode
    }

    fun scheduleEscalationRing(
        context: Context,
        task: NativeHabitTask,
        delaySeconds: Int,
        isTest: Boolean = false
    ) {
        val triggerAtMs = System.currentTimeMillis() + delaySeconds.coerceAtLeast(5) * 1000L
        val intent = buildReminderIntent(
            context = context,
            task = task,
            phase = "ring",
            escalationSec = delaySeconds,
            isEscalated = true,
            isTest = isTest
        )
        scheduleExactAlarm(
            context = context,
            requestCode = ringRequestCode(task.id),
            triggerAtMs = triggerAtMs,
            intent = intent,
            useAlarmClock = true
        )
    }

    fun scheduleSnoozeRing(
        context: Context,
        task: NativeHabitTask,
        snoozeMinutes: Int = 5
    ) {
        val triggerAtMs = System.currentTimeMillis() + snoozeMinutes * 60_000L
        val intent = buildReminderIntent(
            context = context,
            task = task,
            phase = "ring",
            escalationSec = snoozeMinutes * 60,
            isEscalated = true,
            isTest = task.id.startsWith("test_")
        )
        scheduleExactAlarm(
            context = context,
            requestCode = snoozeRequestCode(task.id),
            triggerAtMs = triggerAtMs,
            intent = intent,
            useAlarmClock = true
        )
    }

    fun scheduleTestEscalation(
        context: Context,
        notifyDelaySec: Int,
        escalateDelaySec: Int
    ) {
        ensureChannels(context)
        val testTask = NativeHabitTask(
            id = "test_escalate_demo",
            title = "Tricy Akıllı Hatırlatıcı Testi",
            description = "Onaylamazsan $escalateDelaySec sn sonra telefon çalar gibi alarm devreye girer.",
            category = "Odak",
            scheduledTime = SimpleDateFormat("HH:mm", Locale.US).format(Date()),
            daysOfWeek = "1,2,3,4,5,6,7",
            xpReward = 25,
            reminderEnabled = true,
            reminderMode = "escalate",
            completedToday = false
        )
        cancelNotificationAndEscalation(context, testTask.id)

        val triggerAtMs = System.currentTimeMillis() + notifyDelaySec.coerceAtLeast(2) * 1000L
        val intent = buildReminderIntent(
            context = context,
            task = testTask,
            phase = "notify",
            escalationSec = escalateDelaySec.coerceAtLeast(8),
            isEscalated = false,
            isTest = true
        )
        scheduleExactAlarm(
            context = context,
            requestCode = notifyRequestCode(testTask.id),
            triggerAtMs = triggerAtMs,
            intent = intent,
            useAlarmClock = false
        )
    }

    fun scheduleTestDirectAlarm(context: Context, delaySec: Int) {
        ensureChannels(context)
        val testTask = NativeHabitTask(
            id = "test_direct_alarm",
            title = "Tricy Tam Ekran Alarm Testi",
            description = "Doğrudan alarm modu: uygulama kapalı olsa da tam ekran çalar.",
            category = "Spor",
            scheduledTime = SimpleDateFormat("HH:mm", Locale.US).format(Date()),
            daysOfWeek = "1,2,3,4,5,6,7",
            xpReward = 30,
            reminderEnabled = true,
            reminderMode = "alarm",
            completedToday = false
        )
        cancelNotificationAndEscalation(context, testTask.id)

        val triggerAtMs = System.currentTimeMillis() + delaySec.coerceAtLeast(2) * 1000L
        val intent = buildReminderIntent(
            context = context,
            task = testTask,
            phase = "ring",
            escalationSec = 600,
            isEscalated = false,
            isTest = true
        )
        scheduleExactAlarm(
            context = context,
            requestCode = ringRequestCode(testTask.id),
            triggerAtMs = triggerAtMs,
            intent = intent,
            useAlarmClock = true
        )
    }

    private fun buildReminderIntent(
        context: Context,
        task: NativeHabitTask,
        phase: String,
        escalationSec: Int,
        isEscalated: Boolean,
        isTest: Boolean
    ): Intent {
        return Intent(context, ReminderBroadcastReceiver::class.java).apply {
            putExtra(EXTRA_TASK_ID, task.id)
            putExtra(EXTRA_TITLE, task.title)
            putExtra(EXTRA_DESC, task.description)
            putExtra(EXTRA_CATEGORY, task.category)
            putExtra(EXTRA_TIME, task.scheduledTime)
            putExtra(EXTRA_DAYS, task.daysOfWeek)
            putExtra(EXTRA_XP, task.xpReward)
            putExtra(EXTRA_MODE, task.reminderMode)
            putExtra(EXTRA_PHASE, phase)
            putExtra(EXTRA_ESCALATION_SEC, escalationSec)
            putExtra(EXTRA_IS_ESCALATED, isEscalated)
            putExtra(EXTRA_IS_TEST, isTest)
        }
    }

    private fun scheduleExactAlarm(
        context: Context,
        requestCode: Int,
        triggerAtMs: Long,
        intent: Intent,
        useAlarmClock: Boolean
    ) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        if (useAlarmClock && canExact) {
            val showIntent = PendingIntent.getActivity(
                context,
                requestCode + 500000,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.setAlarmClock(AlarmManager.AlarmClockInfo(triggerAtMs, showIntent), pending)
        } else if (canExact) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pending)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pending)
        }
    }

    private fun computeNextTriggerMillis(
        scheduledTime: String,
        daysOfWeek: String,
        skipToday: Boolean
    ): Long? {
        val parts = scheduledTime.split(":")
        if (parts.size < 2) return null
        val hour = parts[0].trim().toIntOrNull()?.coerceIn(0, 23) ?: return null
        val minute = parts[1].trim().toIntOrNull()?.coerceIn(0, 59) ?: return null

        val allowedIsoDays = daysOfWeek.split(",")
            .mapNotNull { it.trim().toIntOrNull() }
            .filter { it in 1..7 }
            .toSet()
            .ifEmpty { setOf(1, 2, 3, 4, 5, 6, 7) }

        val now = Calendar.getInstance()
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        if (skipToday || !cal.after(now)) {
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }

        for (i in 0..7) {
            val calDow = cal.get(Calendar.DAY_OF_WEEK)
            val isoDow = if (calDow == Calendar.SUNDAY) 7 else calDow - 1
            if (allowedIsoDays.contains(isoDow)) {
                return cal.timeInMillis
            }
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        return null
    }

    fun parseTasks(rawJson: String): List<NativeHabitTask> {
        val list = mutableListOf<NativeHabitTask>()
        try {
            val arr = JSONArray(rawJson)
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                list.add(
                    NativeHabitTask(
                        id = o.optString("id"),
                        title = o.optString("title"),
                        description = o.optString("description", ""),
                        category = o.optString("category", "Genel"),
                        scheduledTime = o.optString("scheduledTime", "09:00"),
                        daysOfWeek = o.optString("daysOfWeek", "1,2,3,4,5,6,7"),
                        xpReward = o.optInt("xpReward", 25),
                        reminderEnabled = o.optBoolean("reminderEnabled", true),
                        reminderMode = o.optString("reminderMode", "escalate"),
                        completedToday = o.optBoolean("completedToday", false)
                    )
                )
            }
        } catch (_: Exception) {}
        return list
    }
}
