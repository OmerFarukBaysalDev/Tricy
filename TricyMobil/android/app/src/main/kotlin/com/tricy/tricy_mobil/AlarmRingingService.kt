package com.tricy.tricy_mobil

import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat

class AlarmRingingService : Service() {

    companion object {
        @Volatile
        var currentTaskId: String? = null
    }

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val timeoutHandler = Handler(Looper.getMainLooper())
    private val autoStopRunnable = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        HabitReminderEngine.ensureChannels(this)

        val taskId = intent?.getStringExtra(HabitReminderEngine.EXTRA_TASK_ID) ?: "alarm"
        val title = intent?.getStringExtra(HabitReminderEngine.EXTRA_TITLE) ?: "Tricy Görev Alarmı"
        val desc = intent?.getStringExtra(HabitReminderEngine.EXTRA_DESC) ?: ""
        val category = intent?.getStringExtra(HabitReminderEngine.EXTRA_CATEGORY) ?: "Genel"
        val time = intent?.getStringExtra(HabitReminderEngine.EXTRA_TIME) ?: "09:00"
        val days = intent?.getStringExtra(HabitReminderEngine.EXTRA_DAYS) ?: "1,2,3,4,5,6,7"
        val xp = intent?.getIntExtra(HabitReminderEngine.EXTRA_XP, 25) ?: 25
        val mode = intent?.getStringExtra(HabitReminderEngine.EXTRA_MODE) ?: "alarm"
        val isEscalated = intent?.getBooleanExtra(HabitReminderEngine.EXTRA_IS_ESCALATED, false) ?: false
        val isTest = intent?.getBooleanExtra(HabitReminderEngine.EXTRA_IS_TEST, false) ?: false

        // Dismiss the earlier quiet notification if it's still sitting in the shade
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(HabitReminderEngine.notificationId(taskId))

        currentTaskId = taskId
        acquireWakeLock()

        val fullScreenIntent = Intent(this, AlarmActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(HabitReminderEngine.EXTRA_TASK_ID, taskId)
            putExtra(HabitReminderEngine.EXTRA_TITLE, title)
            putExtra(HabitReminderEngine.EXTRA_DESC, desc)
            putExtra(HabitReminderEngine.EXTRA_CATEGORY, category)
            putExtra(HabitReminderEngine.EXTRA_TIME, time)
            putExtra(HabitReminderEngine.EXTRA_DAYS, days)
            putExtra(HabitReminderEngine.EXTRA_XP, xp)
            putExtra(HabitReminderEngine.EXTRA_MODE, mode)
            putExtra(HabitReminderEngine.EXTRA_IS_ESCALATED, isEscalated)
            putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
        }

        val baseCode = HabitReminderEngine.stableBaseId(taskId)
        val fullScreenPi = PendingIntent.getActivity(
            this,
            baseCode + 10,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val donePi = PendingIntent.getBroadcast(
            this,
            baseCode + 11,
            buildActionIntent(HabitReminderEngine.ACTION_DONE, taskId, title, desc, category, time, days, xp, mode, isTest),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val skipPi = PendingIntent.getBroadcast(
            this,
            baseCode + 12,
            buildActionIntent(HabitReminderEngine.ACTION_SKIP, taskId, title, desc, category, time, days, xp, mode, isTest),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val subtitle = if (isEscalated) {
            "Bildirim onaylanmadı · Yaptım veya Yapmadım seç"
        } else {
            "$time · +$xp XP · Görev alarmı çalıyor"
        }

        val notif = NotificationCompat.Builder(this, HabitReminderEngine.CHANNEL_ALARM)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setFullScreenIntent(fullScreenPi, true)
            .setContentIntent(fullScreenPi)
            .addAction(0, "Yaptım", donePi)
            .addAction(0, "Yapmadım", skipPi)
            .build()

        val notifId = HabitReminderEngine.alarmNotificationId(taskId)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(notifId, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(notifId, notif)
        }

        startRingingSound()
        startRingingVibration()

        // Launch full-screen incoming-call AlarmActivity directly onto screen
        try {
            startActivity(fullScreenIntent)
        } catch (_: Exception) {}

        // Safety auto-stop after 3 minutes so it cannot ring indefinitely
        timeoutHandler.removeCallbacks(autoStopRunnable)
        timeoutHandler.postDelayed(autoStopRunnable, 180_000L)

        return START_NOT_STICKY
    }

    private fun buildActionIntent(
        action: String,
        taskId: String,
        title: String,
        desc: String,
        category: String,
        time: String,
        days: String,
        xp: Int,
        mode: String,
        isTest: Boolean
    ): Intent {
        return Intent(this, HabitActionReceiver::class.java).apply {
            this.action = action
            putExtra(HabitReminderEngine.EXTRA_TASK_ID, taskId)
            putExtra(HabitReminderEngine.EXTRA_TITLE, title)
            putExtra(HabitReminderEngine.EXTRA_DESC, desc)
            putExtra(HabitReminderEngine.EXTRA_CATEGORY, category)
            putExtra(HabitReminderEngine.EXTRA_TIME, time)
            putExtra(HabitReminderEngine.EXTRA_DAYS, days)
            putExtra(HabitReminderEngine.EXTRA_XP, xp)
            putExtra(HabitReminderEngine.EXTRA_MODE, mode)
            putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "Tricy:AlarmWakeLock"
            ).apply {
                acquire(180_000L)
            }
        } catch (_: Exception) {}
    }

    private fun startRingingSound() {
        stopRingingSound()
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ?: return

        try {
            mediaPlayer = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                setDataSource(this@AlarmRingingService, uri)
                isLooping = true
                prepare()
                start()
            }
        } catch (_: Exception) {}
    }

    private fun stopRingingSound() {
        try {
            mediaPlayer?.let {
                if (it.isPlaying) it.stop()
                it.release()
            }
        } catch (_: Exception) {}
        mediaPlayer = null
    }

    private fun startRingingVibration() {
        try {
            vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            val pattern = longArrayOf(0, 750, 500)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vibrator?.vibrate(pattern, 0)
            }
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        timeoutHandler.removeCallbacks(autoStopRunnable)
        stopRingingSound()
        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
        try {
            wakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {}
        currentTaskId = null
        super.onDestroy()
    }
}
