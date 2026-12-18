package com.tricy.tricy_mobil

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.tricy/alarms"
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var methodChannel: MethodChannel? = null

        fun notifyFlutterAction(taskId: String, decision: String) {
            mainHandler.post {
                methodChannel?.invokeMethod(
                    "onNativeTaskDecision",
                    mapOf("taskId" to taskId, "decision" to decision)
                )
            }
        }
    }

    private var pendingPromptPayload: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        capturePromptFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = capturePromptFromIntent(intent)
        if (payload != null) {
            mainHandler.post {
                methodChannel?.invokeMethod("onPromptTask", payload)
            }
        }
    }

    private fun capturePromptFromIntent(intent: Intent?): Map<String, Any?>? {
        val taskId = intent?.getStringExtra(HabitReminderEngine.EXTRA_PROMPT_TASK_ID) ?: return null
        val payload = mapOf(
            "taskId" to taskId,
            "title" to (intent.getStringExtra(HabitReminderEngine.EXTRA_TITLE) ?: ""),
            "description" to (intent.getStringExtra(HabitReminderEngine.EXTRA_DESC) ?: ""),
            "scheduledTime" to (intent.getStringExtra(HabitReminderEngine.EXTRA_TIME) ?: ""),
            "xpReward" to intent.getIntExtra(HabitReminderEngine.EXTRA_XP, 25),
            "isTest" to intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_TEST, false)
        )
        pendingPromptPayload = payload
        intent.removeExtra(HabitReminderEngine.EXTRA_PROMPT_TASK_ID)
        return payload
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HabitReminderEngine.ensureChannels(this)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "syncTasks" -> {
                    val tasksJson = call.argument<String>("tasksJson") ?: "[]"
                    val escalationMinutes = call.argument<Int>("escalationMinutes") ?: 10
                    val apiBaseUrl = call.argument<String>("apiBaseUrl")
                    val jwtToken = call.argument<String>("jwtToken")
                    HabitReminderEngine.saveAndSyncTasks(
                        this,
                        tasksJson,
                        escalationMinutes,
                        apiBaseUrl,
                        jwtToken
                    )
                    result.success(true)
                }

                "markTaskAnswered" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    val decision = call.argument<String>("decision") ?: "done"
                    HabitReminderEngine.markTaskDecision(this, taskId, decision)
                    HabitReminderEngine.cancelNotificationAndEscalation(this, taskId)
                    result.success(true)
                }

                "clearTaskDecision" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    HabitReminderEngine.clearTaskDecision(this, taskId)
                    result.success(true)
                }

                "getTodayDecisions" -> {
                    val taskIds = call.argument<List<String>>("taskIds") ?: emptyList()
                    val map = mutableMapOf<String, String>()
                    for (id in taskIds) {
                        val d = HabitReminderEngine.getTodayDecision(this, id)
                        if (d != null) map[id] = d
                    }
                    result.success(map)
                }

                "cancelAllAlarms" -> {
                    HabitReminderEngine.cancelAllScheduledAlarms(this)
                    stopService(Intent(this, AlarmRingingService::class.java))
                    result.success(true)
                }

                "scheduleTestEscalation" -> {
                    val notifySec = call.argument<Int>("notifyDelaySec") ?: 5
                    val escalateSec = call.argument<Int>("escalateDelaySec") ?: 15
                    HabitReminderEngine.scheduleTestEscalation(this, notifySec, escalateSec)
                    result.success(true)
                }

                "scheduleTestDirectAlarm" -> {
                    val delaySec = call.argument<Int>("delaySec") ?: 5
                    HabitReminderEngine.scheduleTestDirectAlarm(this, delaySec)
                    result.success(true)
                }

                "consumePendingPrompt" -> {
                    val payload = pendingPromptPayload
                    pendingPromptPayload = null
                    result.success(payload)
                }

                "consumePendingSync" -> {
                    result.success(HabitReminderEngine.consumePendingSync(this))
                }

                "getAlarmCapabilities" -> {
                    val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) am.canScheduleExactAlarms() else true
                    val canFullScreen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) nm.canUseFullScreenIntent() else true
                    val ignoringBattery = pm.isIgnoringBatteryOptimizations(packageName)
                    result.success(
                        mapOf(
                            "canExactAlarms" to canExact,
                            "canFullScreenIntent" to canFullScreen,
                            "ignoringBatteryOptimizations" to ignoringBattery
                        )
                    )
                }

                "openBatteryOptimizationSettings" -> {
                    try {
                        val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                            data = Uri.parse("package:$packageName")
                        }
                        startActivity(i)
                    } catch (_: Exception) {
                        try {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        } catch (_: Exception) {}
                    }
                    result.success(true)
                }

                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        try {
                            val i = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(i)
                        } catch (_: Exception) {}
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        methodChannel = null
        super.onDestroy()
    }
}
