import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';

class AppState extends ChangeNotifier {
  final ApiService api = ApiService();
  final NotificationService notifications = NotificationService();

  bool isInitializing = true;
  bool isBusy = false;
  bool isAiBusy = false;
  int currentTab = 0;

  UserProfile? user;
  List<HabitTask> tasks = [];
  Set<String> skippedTodayTaskIds = {};
  List<ChatMessageItem> chatMessages = [];
  List<ProgramProposal> proposals = [];
  List<AppNotificationItem> appNotifications = [];
  StatsData? stats;
  String? healthComment;
  String? connectionError;

  AppState() {
    api.onTokensUpdated = (access, refresh) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tricy_jwt', access);
      await prefs.setString('tricy_refresh', refresh);
      await _syncNativeReminders();
    };
    api.onSessionExpired = () async {
      await _clearLocalSession();
    };
    notifications.onNativeTaskDecision = (taskId, decision) {
      _handleNativeDecision(taskId, decision);
    };
  }

  bool get isLoggedIn => user != null && (api.token?.isNotEmpty ?? false);
  bool get needsOnboarding => user != null && !user!.onboardingCompleted;

  List<ProgramProposal> get pendingProposals =>
      proposals.where((p) => p.isPending).toList();

  int get unreadNotificationCount =>
      appNotifications.where((n) => !n.isRead).length;

  Future<void> _syncNativeReminders() async {
    if (!isLoggedIn || user == null) return;
    await notifications.syncTaskReminders(
      tasks,
      escalationMinutes: user!.escalationMinutes,
      apiBaseUrl: api.baseUrl,
      jwtToken: api.token,
    );
  }

  Future<void> _handleNativeDecision(String taskId, String decision) async {
    if (decision == 'skip') {
      skippedTodayTaskIds = {...skippedTodayTaskIds, taskId};
      notifyListeners();
    } else if (decision == 'done') {
      skippedTodayTaskIds =
          skippedTodayTaskIds.where((id) => id != taskId).toSet();
      if (isLoggedIn) {
        try {
          await refreshAllData();
        } catch (_) {}
      }
    }
  }

  /// Called on startup and app resume to reconcile actions taken from notification shade / alarm screen.
  Future<void> reconcileNativeState() async {
    if (!isLoggedIn) return;
    final pending = await notifications.consumePendingSync();
    bool shouldRefresh = false;

    for (final item in pending) {
      final taskId = item['taskId']?.toString() ?? '';
      final decision = item['decision']?.toString() ?? '';
      if (taskId.isEmpty) continue;
      if (decision == 'done') {
        shouldRefresh = true;
        // Ensure backend recorded completion even if network failed in background
        try {
          await api.completeTask(taskId);
        } catch (_) {}
      } else if (decision == 'skip') {
        skippedTodayTaskIds = {...skippedTodayTaskIds, taskId};
      }
    }

    if (shouldRefresh) {
      try {
        await refreshAllData();
      } catch (_) {}
    } else {
      await _loadTodayNativeDecisions();
    }
  }

  Future<void> _loadTodayNativeDecisions() async {
    if (tasks.isEmpty) return;
    final decisions =
        await notifications.getTodayDecisions(tasks.map((t) => t.id).toList());
    skippedTodayTaskIds = decisions.entries
        .where((e) => e.value == 'skip')
        .map((e) => e.key)
        .toSet();
    notifyListeners();
  }

  Future<void> initialize() async {
    isInitializing = true;
    connectionError = null;
    notifyListeners();

    await notifications.init();
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString('tricy_api_url');
    if (savedUrl != null && savedUrl.isNotEmpty) {
      api.baseUrl = savedUrl;
    }

    final savedToken = prefs.getString('tricy_jwt');
    final savedRefresh = prefs.getString('tricy_refresh');
    if (savedToken != null && savedToken.isNotEmpty) {
      api.token = savedToken;
      api.refreshToken = savedRefresh;
      try {
        user = await api.getProfile();
        if (user!.onboardingCompleted) {
          await refreshAllData();
          await reconcileNativeState();
        }
      } on ApiException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          await _clearLocalSession();
        } else {
          connectionError = e.message;
        }
      } catch (_) {
        await _clearLocalSession();
      }
    }

    isInitializing = false;
    notifyListeners();
  }

  Future<void> setApiBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    api.baseUrl = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tricy_api_url', cleaned);
    await _syncNativeReminders();
    notifyListeners();
  }

  void setTab(int index) {
    currentTab = index;
    notifyListeners();
    if (index == 3) {
      refreshStats();
    }
  }

  Future<void> register(String name, String email, String password) async {
    isBusy = true;
    connectionError = null;
    notifyListeners();
    try {
      final res = await api.register(name, email, password);
      await _persistTokens(res.token, res.refreshToken);
      user = res.user;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    isBusy = true;
    connectionError = null;
    notifyListeners();
    try {
      final res = await api.login(email, password);
      await _persistTokens(res.token, res.refreshToken);
      user = res.user;
      if (user!.onboardingCompleted) {
        await refreshAllData();
      }
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<String> changePassword(
      String currentPassword, String newPassword) async {
    isBusy = true;
    notifyListeners();
    try {
      final res = await api.changePassword(currentPassword, newPassword);
      await _persistTokens(res.token, res.refreshToken);
      return res.message;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await api.logout();
    await _clearLocalSession();
  }

  Future<void> _persistTokens(String access, String refresh) async {
    api.token = access;
    api.refreshToken = refresh;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tricy_jwt', access);
    if (refresh.isNotEmpty) {
      await prefs.setString('tricy_refresh', refresh);
    }
  }

  Future<void> _clearLocalSession() async {
    api.token = null;
    api.refreshToken = null;
    user = null;
    tasks = [];
    skippedTodayTaskIds = {};
    chatMessages = [];
    proposals = [];
    appNotifications = [];
    stats = null;
    healthComment = null;
    connectionError = null;
    currentTab = 0;
    await notifications.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('tricy_jwt');
    await prefs.remove('tricy_refresh');
    notifyListeners();
  }

  Future<void> completeOnboarding(Map<String, dynamic> payload) async {
    isBusy = true;
    notifyListeners();
    try {
      user = await api.completeOnboarding(payload);
      await refreshAllData();
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> updateProfile(Map<String, dynamic> payload) async {
    isBusy = true;
    notifyListeners();
    try {
      user = await api.updateProfile(payload);
      await _syncNativeReminders();
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> refreshAllData() async {
    connectionError = null;
    try {
      final results = await Future.wait([
        api.getProfile(),
        api.getTasks(),
        api.getChatHistory(),
        api.getNotifications(),
        api.getStats(),
      ]);

      user = results[0] as UserProfile;
      tasks = results[1] as List<HabitTask>;
      final chatData = results[2]
          as ({List<ChatMessageItem> messages, List<ProgramProposal> proposals});
      chatMessages = chatData.messages;
      proposals = chatData.proposals;
      appNotifications = results[3] as List<AppNotificationItem>;
      stats = results[4] as StatsData;

      await _loadTodayNativeDecisions();
      await _syncNativeReminders();
      notifyListeners();
    } catch (e) {
      connectionError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> refreshStats() async {
    try {
      stats = await api.getStats();
      notifyListeners();
    } catch (_) {}
  }

  Future<ToggleTaskResult?> toggleTask(String taskId) async {
    final prevTasks = tasks;
    final prevSkipped = Set<String>.from(skippedTodayTaskIds);
    tasks = tasks
        .map((t) => t.id == taskId
            ? t.copyWith(completedToday: !t.completedToday)
            : t)
        .toList();
    skippedTodayTaskIds =
        skippedTodayTaskIds.where((id) => id != taskId).toSet();
    notifyListeners();

    try {
      final res = await api.toggleTask(taskId);
      tasks = tasks
          .map((t) =>
              t.id == taskId ? t.copyWith(completedToday: res.completedToday) : t)
          .toList();
      if (user != null) {
        user = user!.copyWith(evolution: res.evolution);
      }
      if (res.completedToday) {
        await notifications.markTaskAnswered(taskId, 'done');
      } else {
        await notifications.clearTaskDecision(taskId);
      }
      notifyListeners();

      if (res.leveledUp) {
        await notifications.showInstant(
          id: 500 + res.evolution.level,
          title: 'Seviye ${res.evolution.level} Açıldı',
          body:
              '${res.evolution.stageName} ${res.evolution.animalType} yeni aşamaya ulaştı.',
        );
      }

      refreshStats();
      return res;
    } catch (e) {
      tasks = prevTasks;
      skippedTodayTaskIds = prevSkipped;
      notifyListeners();
      rethrow;
    }
  }

  /// Idempotent "Yaptım" action used by in-app prompt & due cards.
  Future<ToggleTaskResult?> completeTask(String taskId) async {
    await notifications.markTaskAnswered(taskId, 'done');
    skippedTodayTaskIds =
        skippedTodayTaskIds.where((id) => id != taskId).toSet();
    final res = await api.completeTask(taskId);
    tasks = tasks
        .map((t) => t.id == taskId ? t.copyWith(completedToday: true) : t)
        .toList();
    if (user != null) {
      user = user!.copyWith(evolution: res.evolution);
    }
    notifyListeners();
    refreshStats();
    return res;
  }

  /// "Yapmadım" action: cancels any 10-minute escalation alarm & marks skipped for today.
  Future<void> skipTaskForToday(String taskId) async {
    await notifications.markTaskAnswered(taskId, 'skip');
    skippedTodayTaskIds = {...skippedTodayTaskIds, taskId};
    notifyListeners();
  }

  Future<void> createTask(Map<String, dynamic> body) async {
    final created = await api.createTask(body);
    tasks = [...tasks, created]
      ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    await _syncNativeReminders();
    notifyListeners();
  }

  Future<void> updateTask(String id, Map<String, dynamic> body) async {
    final updated = await api.updateTask(id, body);
    tasks = tasks.map((t) => t.id == id ? updated : t).toList()
      ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    await _syncNativeReminders();
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    await api.deleteTask(id);
    await notifications.markTaskAnswered(id, 'skip');
    tasks = tasks.where((t) => t.id != id).toList();
    await _syncNativeReminders();
    notifyListeners();
  }

  Map<String, String> messageActionBadges = {};

  Future<IngredientSuggestionBundle> fetchIngredientSuggestions(
      {String budgetLevel = 'dengeli'}) {
    return api.suggestIngredients(budgetLevel: budgetLevel);
  }

  /// Switches to AI Coach tab and requests a full 7-day distinct meal+recipe+workout plan
  /// strictly constrained to the user's approved weekly ingredients & budget.
  Future<CoachTurnResult?> generateWeeklyPlanWithIngredients({
    required List<String> approvedIngredients,
    required String budgetLevel,
  }) async {
    setTab(2);
    if (isAiBusy) return null;
    final budgetText = switch (budgetLevel) {
      'ekonomik' => 'Ekonomik',
      'yuksek' => 'Yüksek Protein',
      _ => 'Dengeli',
    };
    final preview = approvedIngredients.take(6).join(', ');
    final more = approvedIngredients.length > 6
        ? ' ve ${approvedIngredients.length - 6} malzeme daha'
        : '';
    return sendCoachMessage(
      'Onayladığım ${approvedIngredients.length} malzeme ($budgetText bütçe: $preview$more) ile Pazartesi\'den Pazar\'a her güne tamamen farklı 5-10 dk pratik karışım yemek tarifli, kalorili ve sporlu 7 günlük program oluştur',
      hintMode: 'weekly',
      approvedIngredients: approvedIngredients,
      budgetLevel: budgetLevel,
    );
  }

  /// Switches to AI Coach tab and requests a full 7-day distinct meal+recipe+workout plan.
  Future<CoachTurnResult?> triggerWeeklyAssistantPlan() async {
    setTab(2);
    if (isAiBusy) return null;
    return sendCoachMessage(
      'Profilime ve günlük kalorime uygun, Pazartesi\'den Pazar\'a her güne tamamen farklı 5-10 dakikalık pratik karışım yemek tarifli, kalorili ve sporlu 7 günlük haftalık program oluştur',
      hintMode: 'weekly',
    );
  }

  Future<CoachTurnResult> sendCoachMessage(
    String message, {
    String? hintMode,
    List<String>? approvedIngredients,
    String? budgetLevel,
  }) async {
    isAiBusy = true;
    final tempId = 'local-${DateTime.now().millisecondsSinceEpoch}';
    chatMessages = [
      ...chatMessages,
      ChatMessageItem(
        id: tempId,
        role: 'user',
        content: message,
        createdAt: DateTime.now(),
      ),
    ];
    notifyListeners();

    try {
      final res = await api.sendCoachMessage(
        message,
        hintMode: hintMode,
        approvedIngredients: approvedIngredients,
        budgetLevel: budgetLevel,
      );
      chatMessages = [
        ...chatMessages.where((m) => m.id != tempId),
        res.userMessage,
        res.assistantMessage,
      ];

      if (res.actionSummary != null && res.actionSummary!.isNotEmpty) {
        messageActionBadges = {
          ...messageActionBadges,
          res.assistantMessage.id: res.actionSummary!,
        };
      }

      if (res.proposal != null) {
        proposals = [
          res.proposal!,
          ...proposals.where((p) => p.id != res.proposal!.id),
        ];
      }

      if (res.tasksChanged) {
        final refreshed = await Future.wait([
          api.getProfile(),
          api.getTasks(),
          api.getStats(),
        ]);
        user = refreshed[0] as UserProfile;
        tasks = refreshed[1] as List<HabitTask>;
        stats = refreshed[2] as StatsData;
        if (res.intent == 'clear_all_tasks') {
          skippedTodayTaskIds = {};
          proposals = proposals
              .map((p) => p.isPending
                  ? ProgramProposal(
                      id: p.id,
                      programType: p.programType,
                      title: p.title,
                      coachMessage: p.coachMessage,
                      items: p.items,
                      status: 'Rejected',
                      isOfflineFallback: p.isOfflineFallback,
                      createdAt: p.createdAt,
                    )
                  : p)
              .toList();
        }
        await _syncNativeReminders();
      }

      notifyListeners();
      return res;
    } catch (e) {
      chatMessages = chatMessages.where((m) => m.id != tempId).toList();
      notifyListeners();
      rethrow;
    } finally {
      isAiBusy = false;
      notifyListeners();
    }
  }

  Future<void> sendChatMessage(String message) async {
    isAiBusy = true;
    final tempId = 'local-${DateTime.now().millisecondsSinceEpoch}';
    chatMessages = [
      ...chatMessages,
      ChatMessageItem(
        id: tempId,
        role: 'user',
        content: message,
        createdAt: DateTime.now(),
      ),
    ];
    notifyListeners();

    try {
      final res = await api.sendChatMessage(message);
      chatMessages = [
        ...chatMessages.where((m) => m.id != tempId),
        res.userMessage,
        res.assistantMessage,
      ];
      notifyListeners();
    } catch (e) {
      chatMessages = chatMessages.where((m) => m.id != tempId).toList();
      notifyListeners();
      rethrow;
    } finally {
      isAiBusy = false;
      notifyListeners();
    }
  }

  Future<void> clearChatHistory() async {
    await api.clearChatHistory();
    chatMessages = [];
    notifyListeners();
  }

  Future<ProgramProposal> requestAiProgram(
      String prompt, String programType) async {
    isAiBusy = true;
    final tempId = 'local-${DateTime.now().millisecondsSinceEpoch}';
    chatMessages = [
      ...chatMessages,
      ChatMessageItem(
        id: tempId,
        role: 'user',
        content: prompt,
        createdAt: DateTime.now(),
      ),
    ];
    notifyListeners();

    try {
      final res = await api.generateProgram(prompt, programType);
      chatMessages = [...chatMessages, res.assistantMessage];
      proposals = [res.proposal, ...proposals];
      appNotifications = [res.notification, ...appNotifications];

      await notifications.showInstant(
        id: 200 + (NotificationService.stableId(res.proposal.id) % 500),
        title: res.notification.title,
        body: res.notification.body,
        payload: 'proposal:${res.proposal.id}',
      );

      notifyListeners();
      return res.proposal;
    } catch (e) {
      chatMessages = chatMessages.where((m) => m.id != tempId).toList();
      notifyListeners();
      rethrow;
    } finally {
      isAiBusy = false;
      notifyListeners();
    }
  }

  Future<int> approveProposal(
    String proposalId, {
    bool replaceExisting = false,
    List<int>? selectedIndices,
  }) async {
    isBusy = true;
    notifyListeners();
    try {
      final res = await api.approveProposal(
        proposalId,
        replaceExisting: replaceExisting,
        selectedIndices: selectedIndices,
      );
      proposals = proposals
          .map((p) => p.id == proposalId ? res.proposal : p)
          .toList();

      tasks = await api.getTasks();
      final chatData = await api.getChatHistory();
      chatMessages = chatData.messages;
      appNotifications = await api.getNotifications();
      await _syncNativeReminders();

      await notifications.showInstant(
        id: 700,
        title: 'Program Onaylandı',
        body:
            '${res.createdTasks.length} görev eklendi ve hatırlatıcıların kuruldu.',
      );

      return res.createdTasks.length;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> rejectProposal(String proposalId) async {
    isBusy = true;
    notifyListeners();
    try {
      final updated = await api.rejectProposal(proposalId);
      proposals =
          proposals.map((p) => p.id == proposalId ? updated : p).toList();
      final chatData = await api.getChatHistory();
      chatMessages = chatData.messages;
      appNotifications = await api.getNotifications();
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> fetchHealthComment() async {
    isAiBusy = true;
    notifyListeners();
    try {
      final res = await api.getHealthComment();
      healthComment = res.comment;
    } finally {
      isAiBusy = false;
      notifyListeners();
    }
  }

  Future<void> markAllNotificationsRead() async {
    await api.markAllNotificationsRead();
    appNotifications = await api.getNotifications();
    notifyListeners();
  }

  Future<void> deleteNotification(String id) async {
    appNotifications = appNotifications.where((n) => n.id != id).toList();
    notifyListeners();
    try {
      await api.deleteNotification(id);
    } catch (_) {}
  }
}
