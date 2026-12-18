import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/models.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  static const MethodChannel _alarmChannel = MethodChannel('com.tricy/alarms');

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  void Function(String? payload)? onNotificationTap;
  void Function(Map<String, dynamic> promptPayload)? onPromptTask;
  void Function(String taskId, String decision)? onNativeTaskDecision;

  bool get _useNativeAndroid => !kIsWeb && Platform.isAndroid;

  static int stableId(String input, [int offset = 0]) {
    int hash = 0x811c9dc5;
    for (int i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return ((hash + offset) & 0x0FFFFFFF) + 1000;
  }

  void _configureLocalTimeZone() {
    tz.initializeTimeZones();
    final deviceOffset = DateTime.now().timeZoneOffset;
    if (deviceOffset == const Duration(hours: 3)) {
      try {
        tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
        return;
      } catch (_) {}
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(nowMs).offset == deviceOffset) {
        tz.setLocalLocation(loc);
        return;
      }
    }
    try {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    } catch (_) {}
  }

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      _configureLocalTimeZone();

      if (_useNativeAndroid) {
        _alarmChannel.setMethodCallHandler((call) async {
          if (call.method == 'onPromptTask' && call.arguments is Map) {
            onPromptTask?.call(Map<String, dynamic>.from(call.arguments as Map));
          } else if (call.method == 'onNativeTaskDecision' &&
              call.arguments is Map) {
            final map = Map<String, dynamic>.from(call.arguments as Map);
            final taskId = map['taskId']?.toString() ?? '';
            final decision = map['decision']?.toString() ?? '';
            if (taskId.isNotEmpty && decision.isNotEmpty) {
              onNativeTaskDecision?.call(taskId, decision);
            }
          }
        });
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (resp) {
          onNotificationTap?.call(resp.payload);
        },
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();

      final canExact = await androidImpl?.canScheduleExactNotifications();
      if (canExact == false) {
        await androidImpl?.requestExactAlarmsPermission();
      }

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init atlandı: $e');
    }
  }

  NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String channelDesc,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        visibility: NotificationVisibility.public,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  Future<void> showInstant({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized || kIsWeb) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details(
          channelId: 'tricy_ai_alerts_v2',
          channelName: 'Tricy Program ve Seviye Bildirimleri',
          channelDesc: 'AI program onayları ve seviye bildirimleri',
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('Anlık bildirim gönderilemedi: $e');
    }
  }

  /// Syncs all habit reminders using the native Android Alarm & Escalation Engine
  /// (supports 'notification', 'alarm', and 'escalate': notify -> 10 min full-screen alarm).
  Future<void> syncTaskReminders(
    List<HabitTask> tasks, {
    int escalationMinutes = 10,
    String? apiBaseUrl,
    String? jwtToken,
  }) async {
    if (!_initialized || kIsWeb) return;

    if (_useNativeAndroid) {
      try {
        // Clear any legacy plugin-scheduled task alarms so there are zero duplicates
        final pending = await _plugin.pendingNotificationRequests();
        for (final req in pending) {
          if (req.id >= 1000) {
            await _plugin.cancel(id: req.id);
          }
        }

        final payloadJson =
            jsonEncode(tasks.map((t) => t.toNativeJson()).toList());
        await _alarmChannel.invokeMethod('syncTasks', {
          'tasksJson': payloadJson,
          'escalationMinutes': escalationMinutes,
          'apiBaseUrl': apiBaseUrl,
          'jwtToken': jwtToken,
        });
      } catch (e) {
        debugPrint('Native alarm sync hatası: $e');
      }
      return;
    }

    // Fallback for iOS/macOS via flutter_local_notifications
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final req in pending) {
        if (req.id >= 1000) {
          await _plugin.cancel(id: req.id);
        }
      }
      final now = tz.TZDateTime.now(tz.local);
      final details = _details(
        channelId: 'tricy_habit_reminders_v2',
        channelName: 'Görev Saat Hatırlatıcıları',
        channelDesc: 'Günlük ve haftalık alışkanlık saat bildirimleri',
      );
      for (final task in tasks) {
        if (!task.reminderEnabled) continue;
        final parts = task.scheduledTime.split(':');
        if (parts.length < 2) continue;
        final hour = (int.tryParse(parts[0]) ?? 9).clamp(0, 23);
        final minute = (int.tryParse(parts[1]) ?? 0).clamp(0, 59);
        var scheduled =
            tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
        if (!scheduled.isAfter(now)) {
          scheduled = scheduled.add(const Duration(days: 1));
        }
        await _plugin.zonedSchedule(
          id: stableId(task.id),
          title: task.title,
          body: task.description?.isNotEmpty == true
              ? '${task.description!} (+${task.xpReward} XP)'
              : 'Planlı alışkanlık zamanı (+${task.xpReward} XP).',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: 'task:${task.id}',
        );
      }
    } catch (e) {
      debugPrint('iOS görev bildirimleri senkronize edilemedi: $e');
    }
  }

  Future<void> markTaskAnswered(String taskId, String decision) async {
    if (!_useNativeAndroid) return;
    try {
      await _alarmChannel.invokeMethod('markTaskAnswered', {
        'taskId': taskId,
        'decision': decision,
      });
    } catch (_) {}
  }

  Future<void> clearTaskDecision(String taskId) async {
    if (!_useNativeAndroid) return;
    try {
      await _alarmChannel.invokeMethod('clearTaskDecision', {
        'taskId': taskId,
      });
    } catch (_) {}
  }

  Future<Map<String, String>> getTodayDecisions(List<String> taskIds) async {
    if (!_useNativeAndroid || taskIds.isEmpty) return {};
    try {
      final raw = await _alarmChannel.invokeMethod<Map>('getTodayDecisions', {
        'taskIds': taskIds,
      });
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>?> consumePendingPrompt() async {
    if (!_useNativeAndroid) return null;
    try {
      final raw = await _alarmChannel.invokeMethod<Map>('consumePendingPrompt');
      if (raw == null) return null;
      return Map<String, dynamic>.from(raw);
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> consumePendingSync() async {
    if (!_useNativeAndroid) return [];
    try {
      final raw = await _alarmChannel.invokeMethod<String>('consumePendingSync');
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> scheduleTestEscalation({
    int notifyDelaySec = 5,
    int escalateDelaySec = 15,
  }) async {
    if (!_useNativeAndroid) return;
    await _alarmChannel.invokeMethod('scheduleTestEscalation', {
      'notifyDelaySec': notifyDelaySec,
      'escalateDelaySec': escalateDelaySec,
    });
  }

  Future<void> scheduleTestDirectAlarm({int delaySec = 5}) async {
    if (!_useNativeAndroid) return;
    await _alarmChannel.invokeMethod('scheduleTestDirectAlarm', {
      'delaySec': delaySec,
    });
  }

  Future<Map<String, bool>> getAlarmCapabilities() async {
    if (!_useNativeAndroid) {
      return {
        'canExactAlarms': true,
        'canFullScreenIntent': true,
        'ignoringBatteryOptimizations': true,
      };
    }
    try {
      final raw = await _alarmChannel.invokeMethod<Map>('getAlarmCapabilities');
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v == true));
    } catch (_) {
      return {};
    }
  }

  Future<void> openBatteryOptimizationSettings() async {
    if (!_useNativeAndroid) return;
    try {
      await _alarmChannel.invokeMethod('openBatteryOptimizationSettings');
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    if (!_initialized || kIsWeb) return;
    try {
      await _plugin.cancelAll();
      if (_useNativeAndroid) {
        await _alarmChannel.invokeMethod('cancelAllAlarms');
      }
    } catch (_) {}
  }
}
