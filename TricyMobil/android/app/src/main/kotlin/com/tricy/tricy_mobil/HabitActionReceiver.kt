package com.tricy.tricy_mobil

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Handles Yaptım / Yapmadım / 5 dk Ertele actions directly from the notification shade
 * or full-screen AlarmActivity — works even when the Flutter app is closed.
 */
class HabitActionReceiver : BroadcastReceiver() {

    companion object {
        private val networkExecutor = Executors.newSingleThreadExecutor()
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val taskId = intent.getStringExtra(HabitReminderEngine.EXTRA_TASK_ID) ?: return
        val title = intent.getStringExtra(HabitReminderEngine.EXTRA_TITLE) ?: "Görev"
        val desc = intent.getStringExtra(HabitReminderEngine.EXTRA_DESC) ?: ""
        val category = intent.getStringExtra(HabitReminderEngine.EXTRA_CATEGORY) ?: "Genel"
        val time = intent.getStringExtra(HabitReminderEngine.EXTRA_TIME) ?: "09:00"
        val days = intent.getStringExtra(HabitReminderEngine.EXTRA_DAYS) ?: "1,2,3,4,5,6,7"
        val xp = intent.getIntExtra(HabitReminderEngine.EXTRA_XP, 25)
        val mode = intent.getStringExtra(HabitReminderEngine.EXTRA_MODE) ?: "escalate"
        val isTest = intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_TEST, false)

        // Immediately stop ringing alarm & dismiss notifications + pending escalation
        context.stopService(Intent(context, AlarmRingingService::class.java))
        context.sendBroadcast(Intent(HabitReminderEngine.ACTION_DISMISS_ALARM_UI).setPackage(context.packageName))
        HabitReminderEngine.cancelNotificationAndEscalation(context, taskId)

        when (action) {
            HabitReminderEngine.ACTION_DONE -> {
                HabitReminderEngine.markTaskDecision(context, taskId, "done")
                HabitReminderEngine.enqueuePendingSync(context, taskId, "done")
                MainActivity.notifyFlutterAction(taskId, "done")

                if (isTest) {
                    showBriefConfirmation(context, taskId, "Test Onaylandı", "Yaptım seçildi — 10 dk alarmı iptal edildi.")
                    return
                }

                // Complete task immediately on TricyBackend even if app is closed
                val pendingResult = goAsync()
                networkExecutor.execute {
                    try {
                        completeTaskOnBackend(context, taskId)
                        showBriefConfirmation(
                            context,
                            taskId,
                            "Görev Tamamlandı",
                            "\"$title\" tamamlandı (+$xp XP)."
                        )
                    } catch (_: Exception) {
                        showBriefConfirmation(
                            context,
                            taskId,
                            "Görev İşaretlendi",
                            "\"$title\" kaydedildi, uygulama açıldığında eşitlenecek."
                        )
                    } finally {
                        pendingResult.finish()
                    }
                }
            }

            HabitReminderEngine.ACTION_SKIP -> {
                HabitReminderEngine.markTaskDecision(context, taskId, "skip")
                HabitReminderEngine.enqueuePendingSync(context, taskId, "skip")
                MainActivity.notifyFlutterAction(taskId, "skip")
                if (isTest) {
                    showBriefConfirmation(context, taskId, "Test İptal Edildi", "Yapmadım seçildi — alarm durduruldu.")
                }
            }

            HabitReminderEngine.ACTION_SNOOZE -> {
                val task = NativeHabitTask(
                    id = taskId,
                    title = title,
                    description = desc,
                    category = category,
                    scheduledTime = time,
                    daysOfWeek = days,
                    xpReward = xp,
                    reminderEnabled = true,
                    reminderMode = mode,
                    completedToday = false
                )
                HabitReminderEngine.scheduleSnoozeRing(context, task, snoozeMinutes = 5)
                showBriefConfirmation(context, taskId, "5 Dakika Ertelendi", "\"$title\" 5 dk sonra tekrar çalacak.")
            }
        }
    }

    private fun completeTaskOnBackend(context: Context, taskId: String) {
        val prefs = context.getSharedPreferences(HabitReminderEngine.PREFS_NAME, Context.MODE_PRIVATE)
        val baseUrl = prefs.getString(HabitReminderEngine.KEY_API_URL, null)
            ?.trimEnd('/') ?: return
        val jwt = prefs.getString(HabitReminderEngine.KEY_JWT, null) ?: return
        if (jwt.isBlank()) return

        // Use idempotent /complete endpoint (falls back gracefully if backend hasn't restarted yet)
        val url = URL("$baseUrl/api/tasks/$taskId/complete")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 8000
            readTimeout = 8000
            doOutput = true
            setRequestProperty("Authorization", "Bearer $jwt")
            setRequestProperty("Content-Type", "application/json")
        }
        try {
            conn.outputStream.use { it.write("{}".toByteArray()) }
            val code = conn.responseCode
            if (code == 404) {
                // Backward compatibility if older backend without /complete is still running
                val fallbackConn = (URL("$baseUrl/api/tasks/$taskId/toggle").openConnection() as HttpURLConnection).apply {
                    requestMethod = "POST"
                    connectTimeout = 8000
                    readTimeout = 8000
                    doOutput = true
                    setRequestProperty("Authorization", "Bearer $jwt")
                    setRequestProperty("Content-Type", "application/json")
                }
                try {
                    fallbackConn.outputStream.use { it.write("{}".toByteArray()) }
                    fallbackConn.responseCode
                } finally {
                    fallbackConn.disconnect()
                }
            }
        } finally {
            conn.disconnect()
        }
    }

    private fun showBriefConfirmation(context: Context, taskId: String, title: String, body: String) {
        HabitReminderEngine.ensureChannels(context)
        val notif = NotificationCompat.Builder(context, HabitReminderEngine.CHANNEL_CONFIRM)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setTimeoutAfter(4500L)
            .build()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(HabitReminderEngine.stableBaseId(taskId) + 9, notif)
    }
}
