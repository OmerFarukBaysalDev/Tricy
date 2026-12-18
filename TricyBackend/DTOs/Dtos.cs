namespace TricyBackend.DTOs;

// Auth
public record RegisterRequest(string Name, string Email, string Password, string? TimeZoneId = null);
public record LoginRequest(string Email, string Password);
public record RefreshTokenRequest(string RefreshToken);
public record ChangePasswordRequest(string CurrentPassword, string NewPassword);

public record AuthResponse(string Token, string RefreshToken, DateTime ExpiresAtUtc, UserProfileDto User);

// Onboarding & Profile
public record OnboardingRequest(
    string Gender,
    int Age,
    double HeightCm,
    double WeightKg,
    string ActivityLevel,
    string PrimaryGoal,
    string WakeUpTime,
    string SleepTime,
    int DailyAvailableMinutes,
    string? HealthNotes,
    string? Totem = null,
    string? TimeZoneId = null,
    string? DefaultReminderMode = null,
    int? EscalationMinutes = null
);

public record UpdateProfileRequest(
    string? Name,
    string? Gender,
    string? Totem,
    int? Age,
    double? HeightCm,
    double? WeightKg,
    string? ActivityLevel,
    string? PrimaryGoal,
    string? WakeUpTime,
    string? SleepTime,
    int? DailyAvailableMinutes,
    string? HealthNotes,
    string? TimeZoneId,
    string? DefaultReminderMode = null,
    int? EscalationMinutes = null
);

public record EvolutionDto(
    int Level,
    int MaxLevel,
    int Stage,
    string StageName,
    string AnimalType,
    string Totem,
    int TotalXp,
    int CurrentLevelXp,
    int NextLevelXp,
    double ProgressPercent,
    double GrowthFactor,
    int StreakCycle,
    int LongestStreak,
    int StreakTier,
    string StreakTierName,
    int TotalCompletedDays,
    int CompletedCycles,
    double Bmi,
    string BmiCategory
);

public record UserProfileDto(
    Guid Id,
    string Name,
    string Email,
    string Gender,
    string Totem,
    int Age,
    double HeightCm,
    double WeightKg,
    string ActivityLevel,
    string PrimaryGoal,
    string WakeUpTime,
    string SleepTime,
    int DailyAvailableMinutes,
    string HealthNotes,
    string TimeZoneId,
    string DefaultReminderMode,
    int EscalationMinutes,
    bool OnboardingCompleted,
    EvolutionDto Evolution
);

// Tasks
public record CreateTaskRequest(
    string Title,
    string? Description,
    string? Category,
    int? XpReward,
    string? ScheduledTime,
    string? DaysOfWeek,
    bool? ReminderEnabled,
    string? ReminderMode = null,
    int? Calories = null,
    int? ProteinGrams = null,
    string? RecipeDetails = null
);

public record UpdateTaskRequest(
    string? Title,
    string? Description,
    string? Category,
    int? XpReward,
    string? ScheduledTime,
    string? DaysOfWeek,
    bool? ReminderEnabled,
    string? ReminderMode,
    bool? IsActive,
    int? Calories = null,
    int? ProteinGrams = null,
    string? RecipeDetails = null
);

public record HabitTaskDto(
    Guid Id,
    string Title,
    string? Description,
    string Category,
    int XpReward,
    string ScheduledTime,
    string DaysOfWeek,
    bool ReminderEnabled,
    string ReminderMode,
    string Source,
    bool CompletedToday,
    int? Calories = null,
    int? ProteinGrams = null,
    string? RecipeDetails = null
);

public record ToggleTaskResponse(
    bool CompletedToday,
    int XpDelta,
    bool LeveledUp,
    int PreviousLevel,
    EvolutionDto Evolution,
    string? MotivationMessage
);

// AI Coach
public record ProposedTaskItem(
    string Title,
    string Description,
    string Category,
    string ScheduledTime,
    string DaysOfWeek,
    int XpReward,
    string ReminderMode = "escalate",
    int? Calories = null,
    int? ProteinGrams = null,
    string? RecipeDetails = null
);

public record ChatPromptRequest(string Message);

public record IngredientOptionDto(
    string Id,
    string Name,
    string Category,
    string WeeklyAmount,
    List<string> AmountOptions,
    string BudgetTier,
    bool RecommendedByDefault,
    string? Note = null
);

public record SuggestIngredientsRequest(
    string? BudgetLevel = null,
    string? Notes = null
);

public record SuggestIngredientsResponse(
    string BudgetLevel,
    int EstimatedDailyKcal,
    int EstimatedDailyProtein,
    string CoachIntro,
    List<IngredientOptionDto> Ingredients
);

public record CoachMessageRequest(
    string Message,
    string? HintMode = null,
    List<string>? ApprovedIngredients = null,
    string? BudgetLevel = null
);

public record CoachMessageResponse(
    ChatMessageDto UserMessage,
    ChatMessageDto AssistantMessage,
    ProposalDto? Proposal,
    string Intent,
    string? ActionSummary,
    bool TasksChanged,
    bool ReplaceSuggested,
    bool IsOfflineFallback,
    long LatencyMs
);

public record ChatPromptResponse(
    ChatMessageDto UserMessage,
    ChatMessageDto AssistantMessage,
    bool IsOfflineFallback
);

public record GenerateProgramRequest(
    string Prompt,
    string ProgramType // "daily" | "weekly"
);

public record ApproveProposalRequest(
    bool ReplaceExisting = false,
    List<int>? SelectedIndices = null
);

public record ProposalDto(
    Guid Id,
    string ProgramType,
    string Title,
    string CoachMessage,
    List<ProposedTaskItem> Items,
    string Status,
    bool IsOfflineFallback,
    DateTime CreatedAt
);

public record ChatMessageDto(
    Guid Id,
    string Role,
    string Content,
    Guid? ProposalId,
    DateTime CreatedAt
);

public record GenerateProgramResponse(
    ChatMessageDto AssistantMessage,
    ProposalDto Proposal,
    NotificationDto Notification
);

public record NotificationDto(
    Guid Id,
    string Title,
    string Body,
    string Type,
    Guid? ReferenceId,
    bool IsRead,
    DateTime CreatedAt
);

// Stats
public record DailyXpPoint(string Date, string DayLabel, int Xp, int CompletedCount, bool IsToday);
public record HeatmapDay(string Date, int CompletedCount, int Xp, int Intensity);
public record CategoryStatItem(string Category, int CompletedCount, int Xp);
public record TaskStatItem(Guid TaskId, string Title, string Category, int CompletedLast7Days, int ScheduledLast7Days, int Percent);

public record StatsResponse(
    int TotalCompletedDays,
    int StreakCycle,
    int LongestStreak,
    int CompletedCycles,
    int WeeklyXp,
    int PreviousWeekXp,
    int WeeklyDeltaPercent,
    int DailyAverageXp,
    int BestDayXp,
    List<DailyXpPoint> Last7Days,
    List<HeatmapDay> Heatmap30Days,
    List<CategoryStatItem> CategoryStats,
    List<TaskStatItem> TaskStats
);
