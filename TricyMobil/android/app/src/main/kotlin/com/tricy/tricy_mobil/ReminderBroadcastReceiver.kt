package com.tricy.tricy_mobil

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class ReminderBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        HabitReminderEngine.ensureChannels(context)

        val taskId = intent.getStringExtra(HabitReminderEngine.EXTRA_TASK_ID) ?: return
        val title = intent.getStringExtra(HabitReminderEngine.EXTRA_TITLE) ?: "Tricy Görevi"
        val desc = intent.getStringExtra(HabitReminderEngine.EXTRA_DESC) ?: ""
        val category = intent.getStringExtra(HabitReminderEngine.EXTRA_CATEGORY) ?: "Genel"
        val time = intent.getStringExtra(HabitReminderEngine.EXTRA_TIME) ?: "09:00"
        val days = intent.getStringExtra(HabitReminderEngine.EXTRA_DAYS) ?: "1,2,3,4,5,6,7"
        val xp = intent.getIntExtra(HabitReminderEngine.EXTRA_XP, 25)
        val mode = intent.getStringExtra(HabitReminderEngine.EXTRA_MODE) ?: "escalate"
        val phase = intent.getStringExtra(HabitReminderEngine.EXTRA_PHASE) ?: "notify"
        val escalationSec = intent.getIntExtra(HabitReminderEngine.EXTRA_ESCALATION_SEC, 600)
        val isEscalated = intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_ESCALATED, false)
        val isTest = intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_TEST, false)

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

        // If user already tapped Yaptım / Yapmadım today, skip silently
        if (!isTest && HabitReminderEngine.isTaskAnsweredToday(context, taskId)) {
            if (!isEscalated) {
                HabitReminderEngine.scheduleNextOccurrence(context, task, escalationSec, skipToday = true)
            }
            return
        }

        if (phase == "ring") {
            // Launch foreground ringing service + full-screen incoming-call-like AlarmActivity
            val svcIntent = Intent(context, AlarmRingingService::class.java).apply {
                putExtra(HabitReminderEngine.EXTRA_TASK_ID, taskId)
                putExtra(HabitReminderEngine.EXTRA_TITLE, title)
                putExtra(HabitReminderEngine.EXTRA_DESC, desc)
                putExtra(HabitReminderEngine.EXTRA_CATEGORY, category)
                putExtra(HabitReminderEngine.EXTRA_TIME, time)
                putExtra(HabitReminderEngine.EXTRA_DAYS, days)
                putExtra(HabitReminderEngine.EXTRA_XP, xp)
                putExtra(HabitReminderEngine.EXTRA_MODE, mode)
                putExtra(HabitReminderEngine.EXTRA_ESCALATION_SEC, escalationSec)
                putExtra(HabitReminderEngine.EXTRA_IS_ESCALATED, isEscalated)
                putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
            }
            ContextCompat.startForegroundService(context, svcIntent)

            // If this was a direct recurring alarm (not an escalation), schedule next day
            if (!isTest && !isEscalated) {
                HabitReminderEngine.scheduleNextOccurrence(context, task, escalationSec, skipToday = true)
            }
        } else {
            // Phase 1: Drop actionable notification (Yaptım / Yapmadım) — no loud alarm yet
            showActionableNotification(context, task, escalationSec, isTest)

            // If mode == "escalate", schedule full-screen ringing alarm after escalationSec (default 10 min)
            if (mode == "escalate") {
                HabitReminderEngine.scheduleEscalationRing(context, task, escalationSec, isTest = isTest)
            }

            // Reschedule tomorrow's / next weekday's notification
            if (!isTest) {
                HabitReminderEngine.scheduleNextOccurrence(context, task, escalationSec, skipToday = true)
            }
        }
    }

    private fun showActionableNotification(
        context: Context,
        task: NativeHabitTask,
        escalationSec: Int,
        isTest: Boolean
    ) {
        val baseCode = HabitReminderEngine.stableBaseId(task.id)

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(HabitReminderEngine.EXTRA_PROMPT_TASK_ID, task.id)
            putExtra(HabitReminderEngine.EXTRA_TITLE, task.title)
            putExtra(HabitReminderEngine.EXTRA_DESC, task.description)
            putExtra(HabitReminderEngine.EXTRA_TIME, task.scheduledTime)
            putExtra(HabitReminderEngine.EXTRA_XP, task.xpReward)
            putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
        }
        val contentPi = PendingIntent.getActivity(
            context,
            baseCode + 6,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val donePi = PendingIntent.getBroadcast(
            context,
            baseCode + 7,
            buildActionIntent(context, HabitReminderEngine.ACTION_DONE, task, isTest),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val skipPi = PendingIntent.getBroadcast(
            context,
            baseCode + 8,
            buildActionIntent(context, HabitReminderEngine.ACTION_SKIP, task, isTest),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val escalateHint = if (task.reminderMode == "escalate") {
            val label = if (escalationSec >= 60) "${escalationSec / 60} dk" else "$escalationSec sn"
            "$label içinde yanıtlanmazsa alarm çalar."
        } else {
            "+${task.xpReward} XP · ${task.category}"
        }

        val body = if (task.description.isNotBlank()) {
            "${task.description} · $escalateHint"
        } else {
            "Vakti geldi (${task.scheduledTime}) · $escalateHint"
        }

        val notif = NotificationCompat.Builder(context, HabitReminderEngine.CHANNEL_NOTIFY)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(task.title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(contentPi)
            .addAction(0, "Yaptım", donePi)
            .addAction(0, "Yapmadım", skipPi)
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(HabitReminderEngine.notificationId(task.id), notif)
    }

    private fun buildActionIntent(
        context: Context,
        action: String,
        task: NativeHabitTask,
        isTest: Boolean
    ): Intent {
        return Intent(context, HabitActionReceiver::class.java).apply {
            this.action = action
            putExtra(HabitReminderEngine.EXTRA_TASK_ID, task.id)
            putExtra(HabitReminderEngine.EXTRA_TITLE, task.title)
            putExtra(HabitReminderEngine.EXTRA_DESC, task.description)
            putExtra(HabitReminderEngine.EXTRA_CATEGORY, task.category)
            putExtra(HabitReminderEngine.EXTRA_TIME, task.scheduledTime)
            putExtra(HabitReminderEngine.EXTRA_DAYS, task.daysOfWeek)
            putExtra(HabitReminderEngine.EXTRA_XP, task.xpReward)
            putExtra(HabitReminderEngine.EXTRA_MODE, task.reminderMode)
            putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
        }
    }
}
