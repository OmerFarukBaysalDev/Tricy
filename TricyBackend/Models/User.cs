using System.ComponentModel.DataAnnotations;

namespace TricyBackend.Models;

public class User
{
    public Guid Id { get; set; } = Guid.NewGuid();

    [Required, MaxLength(180)]
    public string Email { get; set; } = string.Empty;

    [Required]
    public string PasswordHash { get; set; } = string.Empty;

    [Required, MaxLength(100)]
    public string Name { get; set; } = string.Empty;

    /// <summary>"k" = Kadın, "e" = Erkek</summary>
    [MaxLength(4)]
    public string Gender { get; set; } = "e";

    /// <summary>"gorilla" | "flamingo" | "summit"</summary>
    [MaxLength(20)]
    public string Totem { get; set; } = "gorilla";

    public int Age { get; set; } = 24;
    public double HeightCm { get; set; } = 175;
    public double WeightKg { get; set; } = 72;

    [MaxLength(40)]
    public string ActivityLevel { get; set; } = "orta";

    [MaxLength(160)]
    public string PrimaryGoal { get; set; } = "Sağlıklı rutin oluşturmak";

    [MaxLength(10)]
    public string WakeUpTime { get; set; } = "07:30";

    [MaxLength(10)]
    public string SleepTime { get; set; } = "23:30";

    public int DailyAvailableMinutes { get; set; } = 60;

    [MaxLength(500)]
    public string HealthNotes { get; set; } = string.Empty;

    [MaxLength(64)]
    public string TimeZoneId { get; set; } = "Europe/Istanbul";

    /// <summary>"escalate" (Bildirim -> 10dk Alarm) | "alarm" (Doğrudan Alarm) | "notification" (Sadece Bildirim)</summary>
    [MaxLength(20)]
    public string DefaultReminderMode { get; set; } = "escalate";

    public int EscalationMinutes { get; set; } = 10;

    public bool OnboardingCompleted { get; set; } = false;

    // Evolution & Gamification
    public int TotalXp { get; set; } = 0;
    public int CurrentStreak { get; set; } = 0;
    public int LongestStreak { get; set; } = 0;
    public int TotalCompletedDays { get; set; } = 0;

    [MaxLength(16)]
    public string? LastCompletedDate { get; set; }

    // Security & Moderation
    public bool IsSuspended { get; set; } = false;

    [MaxLength(300)]
    public string? SuspendedReason { get; set; }

    public int TokenVersion { get; set; } = 1;
    public DateTime? LastActiveAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

    public List<HabitTask> Tasks { get; set; } = new();
    public List<TaskCompletion> Completions { get; set; } = new();
    public List<AiProgramProposal> Proposals { get; set; } = new();
    public List<ChatMessage> ChatMessages { get; set; } = new();
    public List<AppNotification> Notifications { get; set; } = new();
}
