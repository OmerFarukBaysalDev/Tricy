package com.tricy.tricy_mobil

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Full-screen incoming-call-style Alarm UI that wakes the device and renders over
 * the lock screen even when the Flutter app is completely closed.
 */
class AlarmActivity : Activity() {

    private var taskId: String = ""
    private var taskTitle: String = ""
    private var taskDesc: String = ""
    private var taskCategory: String = "Genel"
    private var taskTime: String = "09:00"
    private var taskDays: String = "1,2,3,4,5,6,7"
    private var taskXp: Int = 25
    private var taskMode: String = "alarm"
    private var isEscalated: Boolean = false
    private var isTest: Boolean = false

    private val dismissReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            finishCleanly()
        }
    }

    private fun finishCleanly() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            finishAndRemoveTask()
        } else {
            finish()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            km.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Color.parseColor("#070908")
        window.navigationBarColor = Color.parseColor("#070908")

        readIntentExtras(intent)
        setContentView(buildAlarmLayout())

        val filter = IntentFilter(HabitReminderEngine.ACTION_DISMISS_ALARM_UI)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(dismissReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(dismissReceiver, filter)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readIntentExtras(intent)
        setContentView(buildAlarmLayout())
    }

    private fun readIntentExtras(intent: Intent) {
        taskId = intent.getStringExtra(HabitReminderEngine.EXTRA_TASK_ID) ?: ""
        taskTitle = intent.getStringExtra(HabitReminderEngine.EXTRA_TITLE) ?: "Görev Zamanı"
        taskDesc = intent.getStringExtra(HabitReminderEngine.EXTRA_DESC) ?: ""
        taskCategory = intent.getStringExtra(HabitReminderEngine.EXTRA_CATEGORY) ?: "Genel"
        taskTime = intent.getStringExtra(HabitReminderEngine.EXTRA_TIME) ?: SimpleDateFormat("HH:mm", Locale.US).format(Date())
        taskDays = intent.getStringExtra(HabitReminderEngine.EXTRA_DAYS) ?: "1,2,3,4,5,6,7"
        taskXp = intent.getIntExtra(HabitReminderEngine.EXTRA_XP, 25)
        taskMode = intent.getStringExtra(HabitReminderEngine.EXTRA_MODE) ?: "alarm"
        isEscalated = intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_ESCALATED, false)
        isTest = intent.getBooleanExtra(HabitReminderEngine.EXTRA_IS_TEST, false)
    }

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun buildAlarmLayout(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(Color.parseColor("#070908"))
            setPadding(dp(26), dp(52), dp(26), dp(36))
        }

        // Top badge
        val badgeText = if (isEscalated) "ONAYLANMADI · GÖREV ALARMI" else "TRICY · GÖREV ALARMI"
        val badge = TextView(this).apply {
            text = badgeText
            setTextColor(Color.parseColor("#4ADE80"))
            textSize = 11.5f
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            letterSpacing = 0.14f
            setPadding(dp(14), dp(7), dp(14), dp(7))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#0D2317"))
                cornerRadius = dp(99).toFloat()
                setStroke(dp(1), Color.parseColor("#1F5434"))
            }
        }
        root.addView(badge)

        // Pulsing emblem rings (incoming-call visual feel)
        val pulseBox = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(176), dp(176)).apply {
                topMargin = dp(34)
                bottomMargin = dp(24)
            }
        }

        val outerRing = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(168), dp(168), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1422C55E"))
                setStroke(dp(1), Color.parseColor("#4422C55E"))
            }
        }
        val innerRing = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(122), dp(122), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#2422C55E"))
                setStroke(dp(1), Color.parseColor("#884ADE80"))
            }
        }
        val logoCircle = ImageView(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(88), dp(88), Gravity.CENTER)
            setImageResource(R.mipmap.ic_launcher)
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#060A07"))
            }
            clipToOutline = true
        }
        pulseBox.addView(outerRing)
        pulseBox.addView(innerRing)
        pulseBox.addView(logoCircle)
        root.addView(pulseBox)

        // Pulse animation
        ObjectAnimator.ofPropertyValuesHolder(
            outerRing,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 0.88f, 1.12f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 0.88f, 1.12f),
            PropertyValuesHolder.ofFloat(View.ALPHA, 0.85f, 0.18f)
        ).apply {
            duration = 1250
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            start()
        }

        // Large clock
        val nowTime = SimpleDateFormat("HH:mm", Locale.US).format(Date())
        val clockTv = TextView(this).apply {
            text = nowTime
            setTextColor(Color.parseColor("#F3F7F4"))
            textSize = 54f
            typeface = Typeface.create("sans-serif-light", Typeface.BOLD)
            gravity = Gravity.CENTER
        }
        root.addView(clockTv)

        // Task Title
        val titleTv = TextView(this).apply {
            text = taskTitle
            setTextColor(Color.WHITE)
            textSize = 24f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(10)
            }
        }
        root.addView(titleTv)

        // Category + XP pill
        val metaTv = TextView(this).apply {
            text = "$taskCategory  ·  +$taskXp XP  ·  Planlı saat $taskTime"
            setTextColor(Color.parseColor("#94A69B"))
            textSize = 13.5f
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(8)
            }
        }
        root.addView(metaTv)

        if (taskDesc.isNotBlank()) {
            val descTv = TextView(this).apply {
                text = taskDesc
                setTextColor(Color.parseColor("#7E9186"))
                textSize = 13.5f
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = dp(10)
                }
            }
            root.addView(descTv)
        }

        // Flexible spacer
        root.addView(View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, 0, 1f)
        })

        // Two bold incoming-call-style buttons: Yapmadım (Left) & Yaptım (Right)
        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        val skipBtn = makeActionButton(
            label = "Yapmadım",
            bgHex = "#2A1214",
            strokeHex = "#EF4444",
            textHex = "#FCA5A5"
        ) {
            dispatchHabitAction(HabitReminderEngine.ACTION_SKIP)
        }

        val doneBtn = makeActionButton(
            label = "Yaptım",
            bgHex = "#22C55E",
            strokeHex = "#4ADE80",
            textHex = "#041409"
        ) {
            dispatchHabitAction(HabitReminderEngine.ACTION_DONE)
        }

        btnRow.addView(skipBtn, LinearLayout.LayoutParams(0, dp(60), 1f).apply { rightMargin = dp(12) })
        btnRow.addView(doneBtn, LinearLayout.LayoutParams(0, dp(60), 1.25f))
        root.addView(btnRow)

        // Snooze 5 minutes secondary pill
        val snoozeBtn = TextView(this).apply {
            text = "5 dakika ertele"
            setTextColor(Color.parseColor("#94A69B"))
            textSize = 14f
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(dp(20), dp(13), dp(20), dp(13))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#121915"))
                cornerRadius = dp(14).toFloat()
                setStroke(dp(1), Color.parseColor("#233029"))
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(14)
            }
            setOnClickListener {
                dispatchHabitAction(HabitReminderEngine.ACTION_SNOOZE)
            }
        }
        root.addView(snoozeBtn)

        return root
    }

    private fun makeActionButton(
        label: String,
        bgHex: String,
        strokeHex: String,
        textHex: String,
        onClick: () -> Unit
    ): TextView {
        return TextView(this).apply {
            text = label
            setTextColor(Color.parseColor(textHex))
            textSize = 17f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(Color.parseColor(bgHex))
                cornerRadius = dp(18).toFloat()
                setStroke(dp(1), Color.parseColor(strokeHex))
            }
            setOnClickListener { onClick() }
        }
    }

    private fun dispatchHabitAction(action: String) {
        val intent = Intent(this, HabitActionReceiver::class.java).apply {
            this.action = action
            putExtra(HabitReminderEngine.EXTRA_TASK_ID, taskId)
            putExtra(HabitReminderEngine.EXTRA_TITLE, taskTitle)
            putExtra(HabitReminderEngine.EXTRA_DESC, taskDesc)
            putExtra(HabitReminderEngine.EXTRA_CATEGORY, taskCategory)
            putExtra(HabitReminderEngine.EXTRA_TIME, taskTime)
            putExtra(HabitReminderEngine.EXTRA_DAYS, taskDays)
            putExtra(HabitReminderEngine.EXTRA_XP, taskXp)
            putExtra(HabitReminderEngine.EXTRA_MODE, taskMode)
            putExtra(HabitReminderEngine.EXTRA_IS_TEST, isTest)
        }
        sendBroadcast(intent)
        finishCleanly()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Require explicit choice (Yaptım / Yapmadım / 5 dk ertele) like an incoming call
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(dismissReceiver)
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
