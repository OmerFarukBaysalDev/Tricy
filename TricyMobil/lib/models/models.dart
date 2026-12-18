class EvolutionInfo {
  final int level;
  final int maxLevel;
  final int stage;
  final String stageName;
  final String animalType;
  final String totem;
  final int totalXp;
  final int currentLevelXp;
  final int nextLevelXp;
  final double progressPercent;
  final double growthFactor;
  final int streakCycle;
  final int longestStreak;
  final int streakTier;
  final String streakTierName;
  final int totalCompletedDays;
  final int completedCycles;
  final double bmi;
  final String bmiCategory;

  EvolutionInfo({
    required this.level,
    required this.maxLevel,
    required this.stage,
    required this.stageName,
    required this.animalType,
    required this.totem,
    required this.totalXp,
    required this.currentLevelXp,
    required this.nextLevelXp,
    required this.progressPercent,
    required this.growthFactor,
    required this.streakCycle,
    required this.longestStreak,
    required this.streakTier,
    required this.streakTierName,
    required this.totalCompletedDays,
    required this.completedCycles,
    required this.bmi,
    required this.bmiCategory,
  });

  factory EvolutionInfo.fromJson(Map<String, dynamic> j) => EvolutionInfo(
        level: j['level'] ?? 1,
        maxLevel: j['maxLevel'] ?? 15,
        stage: j['stage'] ?? 0,
        stageName: j['stageName'] ?? 'Yavru',
        animalType: j['animalType'] ?? 'Goril',
        totem: j['totem'] ?? 'gorilla',
        totalXp: j['totalXp'] ?? 0,
        currentLevelXp: j['currentLevelXp'] ?? 0,
        nextLevelXp: j['nextLevelXp'] ?? 100,
        progressPercent: (j['progressPercent'] ?? 0).toDouble(),
        growthFactor: (j['growthFactor'] ?? 0).toDouble(),
        streakCycle: j['streakCycle'] ?? 0,
        longestStreak: j['longestStreak'] ?? 0,
        streakTier: j['streakTier'] ?? 0,
        streakTierName: j['streakTierName'] ?? 'Başlangıç İvmesi',
        totalCompletedDays: j['totalCompletedDays'] ?? 0,
        completedCycles: j['completedCycles'] ?? 0,
        bmi: (j['bmi'] ?? 22.0).toDouble(),
        bmiCategory: j['bmiCategory'] ?? 'Normal',
      );
}

class UserProfile {
  final String id;
  final String name;
  final String email;
  final String gender;
  final String totem;
  final int age;
  final double heightCm;
  final double weightKg;
  final String activityLevel;
  final String primaryGoal;
  final String wakeUpTime;
  final String sleepTime;
  final int dailyAvailableMinutes;
  final String healthNotes;
  final String timeZoneId;
  final String defaultReminderMode; // 'escalate' | 'alarm' | 'notification'
  final int escalationMinutes;
  final bool onboardingCompleted;
  final EvolutionInfo evolution;

  bool get isFemale => gender.toLowerCase() == 'k';

  UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.gender,
    required this.totem,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.primaryGoal,
    required this.wakeUpTime,
    required this.sleepTime,
    required this.dailyAvailableMinutes,
    required this.healthNotes,
    required this.timeZoneId,
    this.defaultReminderMode = 'escalate',
    this.escalationMinutes = 10,
    required this.onboardingCompleted,
    required this.evolution,
  });

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: j['id'] ?? '',
        name: j['name'] ?? '',
        email: j['email'] ?? '',
        gender: j['gender'] ?? 'e',
        totem: j['totem'] ?? ((j['gender'] ?? 'e').toString().toLowerCase() == 'k' ? 'flamingo' : 'gorilla'),
        age: j['age'] ?? 24,
        heightCm: (j['heightCm'] ?? 175).toDouble(),
        weightKg: (j['weightKg'] ?? 72).toDouble(),
        activityLevel: j['activityLevel'] ?? 'orta',
        primaryGoal: j['primaryGoal'] ?? 'Sağlıklı rutin oluşturmak',
        wakeUpTime: j['wakeUpTime'] ?? '07:30',
        sleepTime: j['sleepTime'] ?? '23:30',
        dailyAvailableMinutes: j['dailyAvailableMinutes'] ?? 60,
        healthNotes: j['healthNotes'] ?? '',
        timeZoneId: j['timeZoneId'] ?? 'Europe/Istanbul',
        defaultReminderMode: (j['defaultReminderMode'] ?? 'escalate').toString(),
        escalationMinutes: (j['escalationMinutes'] ?? 10) is int
            ? j['escalationMinutes'] as int
            : int.tryParse('${j['escalationMinutes']}') ?? 10,
        onboardingCompleted: j['onboardingCompleted'] ?? false,
        evolution: EvolutionInfo.fromJson(j['evolution'] ?? {}),
      );

  UserProfile copyWith({
    EvolutionInfo? evolution,
    String? defaultReminderMode,
    int? escalationMinutes,
  }) =>
      UserProfile(
        id: id,
        name: name,
        email: email,
        gender: gender,
        totem: totem,
        age: age,
        heightCm: heightCm,
        weightKg: weightKg,
        activityLevel: activityLevel,
        primaryGoal: primaryGoal,
        wakeUpTime: wakeUpTime,
        sleepTime: sleepTime,
        dailyAvailableMinutes: dailyAvailableMinutes,
        healthNotes: healthNotes,
        timeZoneId: timeZoneId,
        defaultReminderMode: defaultReminderMode ?? this.defaultReminderMode,
        escalationMinutes: escalationMinutes ?? this.escalationMinutes,
        onboardingCompleted: onboardingCompleted,
        evolution: evolution ?? this.evolution,
      );
}

class HabitTask {
  final String id;
  final String title;
  final String? description;
  final String category;
  final int xpReward;
  final String scheduledTime;
  final String daysOfWeek;
  final bool reminderEnabled;
  final String reminderMode; // 'escalate' | 'alarm' | 'notification'
  final String source;
  final bool completedToday;
  final int? calories;
  final int? proteinGrams;
  final String? recipeDetails;

  HabitTask({
    required this.id,
    required this.title,
    this.description,
    required this.category,
    required this.xpReward,
    required this.scheduledTime,
    required this.daysOfWeek,
    required this.reminderEnabled,
    this.reminderMode = 'escalate',
    required this.source,
    required this.completedToday,
    this.calories,
    this.proteinGrams,
    this.recipeDetails,
  });

  bool get hasRecipe => (recipeDetails?.trim().isNotEmpty ?? false);
  bool get hasMacros => calories != null || proteinGrams != null;

  String get macroLabel {
    final parts = <String>[];
    if (calories != null) parts.add('~$calories kcal');
    if (proteinGrams != null) parts.add('${proteinGrams}g P');
    return parts.join(' · ');
  }

  List<int> get dayNumbers => daysOfWeek
      .split(',')
      .map((e) => int.tryParse(e.trim()) ?? 0)
      .where((n) => n >= 1 && n <= 7)
      .toList();

  bool isScheduledForWeekday(int weekday) => dayNumbers.contains(weekday);

  /// True when today is a scheduled day and current local clock has reached or passed scheduledTime.
  bool get isDueNow {
    final now = DateTime.now();
    if (!isScheduledForWeekday(now.weekday)) return false;
    final parts = scheduledTime.split(':');
    if (parts.length < 2) return false;
    final h = int.tryParse(parts[0]) ?? 9;
    final m = int.tryParse(parts[1]) ?? 0;
    final scheduled = DateTime(now.year, now.month, now.day, h, m);
    return !now.isBefore(scheduled);
  }

  String get reminderModeShortLabel {
    switch (reminderMode) {
      case 'alarm':
        return 'Alarm';
      case 'notification':
        return 'Bildirim';
      default:
        return 'Bildirim→Alarm';
    }
  }

  Map<String, dynamic> toNativeJson() => {
        'id': id,
        'title': title,
        'description': description ?? '',
        'category': category,
        'scheduledTime': scheduledTime,
        'daysOfWeek': daysOfWeek,
        'xpReward': xpReward,
        'reminderEnabled': reminderEnabled,
        'reminderMode': reminderMode,
        'completedToday': completedToday,
      };

  String get daysSummary {
    final days = dayNumbers;
    if (days.length == 7) return 'Her gün';
    if (days.length == 5 && !days.contains(6) && !days.contains(7)) return 'Hafta içi';
    if (days.length == 2 && days.contains(6) && days.contains(7)) return 'Hafta sonu';
    const names = {1: 'Pzt', 2: 'Sal', 3: 'Çar', 4: 'Per', 5: 'Cum', 6: 'Cmt', 7: 'Paz'};
    return days.map((d) => names[d] ?? '').join(', ');
  }

  factory HabitTask.fromJson(Map<String, dynamic> j) => HabitTask(
        id: j['id'] ?? '',
        title: j['title'] ?? '',
        description: j['description'],
        category: j['category'] ?? 'Genel',
        xpReward: j['xpReward'] ?? 25,
        scheduledTime: j['scheduledTime'] ?? '09:00',
        daysOfWeek: j['daysOfWeek'] ?? '1,2,3,4,5,6,7',
        reminderEnabled: j['reminderEnabled'] ?? true,
        reminderMode: (j['reminderMode'] ?? 'escalate').toString(),
        source: j['source'] ?? 'Manual',
        completedToday: j['completedToday'] ?? false,
        calories: j['calories'] is int
            ? j['calories'] as int
            : int.tryParse('${j['calories']}'),
        proteinGrams: j['proteinGrams'] is int
            ? j['proteinGrams'] as int
            : int.tryParse('${j['proteinGrams']}'),
        recipeDetails: j['recipeDetails']?.toString(),
      );

  HabitTask copyWith({
    bool? completedToday,
    bool? reminderEnabled,
    String? reminderMode,
    int? calories,
    int? proteinGrams,
    String? recipeDetails,
  }) =>
      HabitTask(
        id: id,
        title: title,
        description: description,
        category: category,
        xpReward: xpReward,
        scheduledTime: scheduledTime,
        daysOfWeek: daysOfWeek,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderMode: reminderMode ?? this.reminderMode,
        source: source,
        completedToday: completedToday ?? this.completedToday,
        calories: calories ?? this.calories,
        proteinGrams: proteinGrams ?? this.proteinGrams,
        recipeDetails: recipeDetails ?? this.recipeDetails,
      );
}

class ToggleTaskResult {
  final bool completedToday;
  final int xpDelta;
  final bool leveledUp;
  final int previousLevel;
  final EvolutionInfo evolution;
  final String? motivationMessage;

  ToggleTaskResult({
    required this.completedToday,
    required this.xpDelta,
    required this.leveledUp,
    required this.previousLevel,
    required this.evolution,
    this.motivationMessage,
  });

  factory ToggleTaskResult.fromJson(Map<String, dynamic> j) => ToggleTaskResult(
        completedToday: j['completedToday'] ?? false,
        xpDelta: j['xpDelta'] ?? 0,
        leveledUp: j['leveledUp'] ?? false,
        previousLevel: j['previousLevel'] ?? 1,
        evolution: EvolutionInfo.fromJson(j['evolution'] ?? {}),
        motivationMessage: j['motivationMessage'],
      );
}

class ProposedTaskItem {
  final String title;
  final String description;
  final String category;
  final String scheduledTime;
  final String daysOfWeek;
  final int xpReward;
  final String reminderMode;
  final int? calories;
  final int? proteinGrams;
  final String? recipeDetails;

  ProposedTaskItem({
    required this.title,
    required this.description,
    required this.category,
    required this.scheduledTime,
    required this.daysOfWeek,
    required this.xpReward,
    this.reminderMode = 'escalate',
    this.calories,
    this.proteinGrams,
    this.recipeDetails,
  });

  bool get hasRecipe => (recipeDetails?.trim().isNotEmpty ?? false);
  bool get hasMacros => calories != null || proteinGrams != null;

  String get macroLabel {
    final parts = <String>[];
    if (calories != null) parts.add('~$calories kcal');
    if (proteinGrams != null) parts.add('${proteinGrams}g P');
    return parts.join(' · ');
  }

  List<int> get dayNumbers => daysOfWeek
      .split(',')
      .map((e) => int.tryParse(e.trim()) ?? 0)
      .where((n) => n >= 1 && n <= 7)
      .toList();

  bool isScheduledForWeekday(int weekday) => dayNumbers.contains(weekday);

  String get daysSummary {
    final days = dayNumbers;
    if (days.length == 7) return 'Her gün';
    const names = {1: 'Pzt', 2: 'Sal', 3: 'Çar', 4: 'Per', 5: 'Cum', 6: 'Cmt', 7: 'Paz'};
    return days.map((d) => names[d] ?? '').join(', ');
  }

  factory ProposedTaskItem.fromJson(Map<String, dynamic> j) => ProposedTaskItem(
        title: j['title'] ?? '',
        description: j['description'] ?? '',
        category: j['category'] ?? 'Genel',
        scheduledTime: j['scheduledTime'] ?? '09:00',
        daysOfWeek: j['daysOfWeek'] ?? '1,2,3,4,5,6,7',
        xpReward: j['xpReward'] ?? 25,
        reminderMode: (j['reminderMode'] ?? 'escalate').toString(),
        calories: j['calories'] is int
            ? j['calories'] as int
            : int.tryParse('${j['calories']}'),
        proteinGrams: j['proteinGrams'] is int
            ? j['proteinGrams'] as int
            : int.tryParse('${j['proteinGrams']}'),
        recipeDetails: j['recipeDetails']?.toString(),
      );
}

class IngredientOption {
  final String id;
  final String name;
  final String category;
  final String weeklyAmount;
  final List<String> amountOptions;
  final String budgetTier;
  final bool recommendedByDefault;
  final String? note;

  IngredientOption({
    required this.id,
    required this.name,
    required this.category,
    required this.weeklyAmount,
    required this.amountOptions,
    required this.budgetTier,
    required this.recommendedByDefault,
    this.note,
  });

  factory IngredientOption.fromJson(Map<String, dynamic> j) => IngredientOption(
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        category: j['category']?.toString() ?? 'Diğer',
        weeklyAmount: j['weeklyAmount']?.toString() ?? '500 g',
        amountOptions: (j['amountOptions'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        budgetTier: j['budgetTier']?.toString() ?? 'dengeli',
        recommendedByDefault: j['recommendedByDefault'] == true,
        note: j['note']?.toString(),
      );
}

class IngredientSuggestionBundle {
  final String budgetLevel;
  final int estimatedDailyKcal;
  final int estimatedDailyProtein;
  final String coachIntro;
  final List<IngredientOption> ingredients;

  IngredientSuggestionBundle({
    required this.budgetLevel,
    required this.estimatedDailyKcal,
    required this.estimatedDailyProtein,
    required this.coachIntro,
    required this.ingredients,
  });

  factory IngredientSuggestionBundle.fromJson(Map<String, dynamic> j) =>
      IngredientSuggestionBundle(
        budgetLevel: j['budgetLevel']?.toString() ?? 'dengeli',
        estimatedDailyKcal: j['estimatedDailyKcal'] is int
            ? j['estimatedDailyKcal'] as int
            : int.tryParse('${j['estimatedDailyKcal']}') ?? 2000,
        estimatedDailyProtein: j['estimatedDailyProtein'] is int
            ? j['estimatedDailyProtein'] as int
            : int.tryParse('${j['estimatedDailyProtein']}') ?? 130,
        coachIntro: j['coachIntro']?.toString() ?? '',
        ingredients: (j['ingredients'] as List? ?? [])
            .map((e) => IngredientOption.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class CoachTurnResult {
  final ChatMessageItem userMessage;
  final ChatMessageItem assistantMessage;
  final ProgramProposal? proposal;
  final String intent;
  final String? actionSummary;
  final bool tasksChanged;
  final bool replaceSuggested;
  final bool isOfflineFallback;
  final int latencyMs;

  CoachTurnResult({
    required this.userMessage,
    required this.assistantMessage,
    this.proposal,
    required this.intent,
    this.actionSummary,
    required this.tasksChanged,
    required this.replaceSuggested,
    required this.isOfflineFallback,
    required this.latencyMs,
  });

  factory CoachTurnResult.fromJson(Map<String, dynamic> j) => CoachTurnResult(
        userMessage:
            ChatMessageItem.fromJson(j['userMessage'] as Map<String, dynamic>),
        assistantMessage: ChatMessageItem.fromJson(
            j['assistantMessage'] as Map<String, dynamic>),
        proposal: j['proposal'] != null
            ? ProgramProposal.fromJson(j['proposal'] as Map<String, dynamic>)
            : null,
        intent: j['intent']?.toString() ?? 'chat',
        actionSummary: j['actionSummary']?.toString(),
        tasksChanged: j['tasksChanged'] == true,
        replaceSuggested: j['replaceSuggested'] == true,
        isOfflineFallback: j['isOfflineFallback'] == true,
        latencyMs: j['latencyMs'] is int ? j['latencyMs'] as int : 0,
      );
}

class ProgramProposal {
  final String id;
  final String programType;
  final String title;
  final String coachMessage;
  final List<ProposedTaskItem> items;
  final String status;
  final bool isOfflineFallback;
  final DateTime createdAt;

  bool get isPending => status == 'Pending';
  bool get isWeekly => programType == 'weekly';

  ProgramProposal({
    required this.id,
    required this.programType,
    required this.title,
    required this.coachMessage,
    required this.items,
    required this.status,
    required this.isOfflineFallback,
    required this.createdAt,
  });

  factory ProgramProposal.fromJson(Map<String, dynamic> j) => ProgramProposal(
        id: j['id'] ?? '',
        programType: j['programType'] ?? 'daily',
        title: j['title'] ?? 'AI Programı',
        coachMessage: j['coachMessage'] ?? '',
        items: (j['items'] as List? ?? [])
            .map((e) => ProposedTaskItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        status: j['status'] ?? 'Pending',
        isOfflineFallback: j['isOfflineFallback'] ?? false,
        createdAt: DateTime.tryParse(j['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class ChatMessageItem {
  final String id;
  final String role;
  final String content;
  final String? proposalId;
  final DateTime createdAt;

  bool get isAssistant => role == 'assistant';

  ChatMessageItem({
    required this.id,
    required this.role,
    required this.content,
    this.proposalId,
    required this.createdAt,
  });

  factory ChatMessageItem.fromJson(Map<String, dynamic> j) => ChatMessageItem(
        id: j['id'] ?? '',
        role: j['role'] ?? 'assistant',
        content: j['content'] ?? '',
        proposalId: j['proposalId'],
        createdAt: DateTime.tryParse(j['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class AppNotificationItem {
  final String id;
  final String title;
  final String body;
  final String type;
  final String? referenceId;
  final bool isRead;
  final DateTime createdAt;

  AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.referenceId,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotificationItem.fromJson(Map<String, dynamic> j) => AppNotificationItem(
        id: j['id'] ?? '',
        title: j['title'] ?? '',
        body: j['body'] ?? '',
        type: j['type'] ?? 'Motivation',
        referenceId: j['referenceId'],
        isRead: j['isRead'] ?? false,
        createdAt: DateTime.tryParse(j['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class DailyXpPoint {
  final String date;
  final String dayLabel;
  final int xp;
  final int completedCount;
  final bool isToday;

  DailyXpPoint({
    required this.date,
    required this.dayLabel,
    required this.xp,
    required this.completedCount,
    required this.isToday,
  });

  factory DailyXpPoint.fromJson(Map<String, dynamic> j) => DailyXpPoint(
        date: j['date'] ?? '',
        dayLabel: j['dayLabel'] ?? '',
        xp: j['xp'] ?? 0,
        completedCount: j['completedCount'] ?? 0,
        isToday: j['isToday'] ?? false,
      );
}

class HeatmapDay {
  final String date;
  final int completedCount;
  final int xp;
  final int intensity; // 0..4

  HeatmapDay({
    required this.date,
    required this.completedCount,
    required this.xp,
    required this.intensity,
  });

  factory HeatmapDay.fromJson(Map<String, dynamic> j) => HeatmapDay(
        date: j['date'] ?? '',
        completedCount: j['completedCount'] ?? 0,
        xp: j['xp'] ?? 0,
        intensity: j['intensity'] ?? 0,
      );
}

class CategoryStatItem {
  final String category;
  final int completedCount;
  final int xp;

  CategoryStatItem({
    required this.category,
    required this.completedCount,
    required this.xp,
  });

  factory CategoryStatItem.fromJson(Map<String, dynamic> j) => CategoryStatItem(
        category: j['category'] ?? 'Genel',
        completedCount: j['completedCount'] ?? 0,
        xp: j['xp'] ?? 0,
      );
}

class TaskStatItem {
  final String taskId;
  final String title;
  final String category;
  final int completedLast7Days;
  final int scheduledLast7Days;
  final int percent;

  TaskStatItem({
    required this.taskId,
    required this.title,
    required this.category,
    required this.completedLast7Days,
    required this.scheduledLast7Days,
    required this.percent,
  });

  factory TaskStatItem.fromJson(Map<String, dynamic> j) => TaskStatItem(
        taskId: j['taskId'] ?? '',
        title: j['title'] ?? '',
        category: j['category'] ?? 'Genel',
        completedLast7Days: j['completedLast7Days'] ?? 0,
        scheduledLast7Days: j['scheduledLast7Days'] ?? 7,
        percent: j['percent'] ?? 0,
      );
}

class StatsData {
  final int totalCompletedDays;
  final int streakCycle;
  final int longestStreak;
  final int completedCycles;
  final int weeklyXp;
  final int previousWeekXp;
  final int weeklyDeltaPercent;
  final int dailyAverageXp;
  final int bestDayXp;
  final List<DailyXpPoint> last7Days;
  final List<HeatmapDay> heatmap30Days;
  final List<CategoryStatItem> categoryStats;
  final List<TaskStatItem> taskStats;

  StatsData({
    required this.totalCompletedDays,
    required this.streakCycle,
    required this.longestStreak,
    required this.completedCycles,
    required this.weeklyXp,
    required this.previousWeekXp,
    required this.weeklyDeltaPercent,
    required this.dailyAverageXp,
    required this.bestDayXp,
    required this.last7Days,
    required this.heatmap30Days,
    required this.categoryStats,
    required this.taskStats,
  });

  factory StatsData.fromJson(Map<String, dynamic> j) => StatsData(
        totalCompletedDays: j['totalCompletedDays'] ?? 0,
        streakCycle: j['streakCycle'] ?? 0,
        longestStreak: j['longestStreak'] ?? 0,
        completedCycles: j['completedCycles'] ?? 0,
        weeklyXp: j['weeklyXp'] ?? 0,
        previousWeekXp: j['previousWeekXp'] ?? 0,
        weeklyDeltaPercent: j['weeklyDeltaPercent'] ?? 0,
        dailyAverageXp: j['dailyAverageXp'] ?? 0,
        bestDayXp: j['bestDayXp'] ?? 0,
        last7Days: (j['last7Days'] as List? ?? [])
            .map((e) => DailyXpPoint.fromJson(e as Map<String, dynamic>))
            .toList(),
        heatmap30Days: (j['heatmap30Days'] as List? ?? [])
            .map((e) => HeatmapDay.fromJson(e as Map<String, dynamic>))
            .toList(),
        categoryStats: (j['categoryStats'] as List? ?? [])
            .map((e) => CategoryStatItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        taskStats: (j['taskStats'] as List? ?? [])
            .map((e) => TaskStatItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
