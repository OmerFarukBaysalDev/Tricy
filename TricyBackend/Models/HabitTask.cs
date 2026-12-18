using System.ComponentModel.DataAnnotations;

namespace TricyBackend.Models;

public class HabitTask
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public User? User { get; set; }

    [Required, MaxLength(180)]
    public string Title { get; set; } = string.Empty;

    [MaxLength(400)]
    public string? Description { get; set; }

    [MaxLength(40)]
    public string Category { get; set; } = "Genel";

    public int XpReward { get; set; } = 25;

    [MaxLength(10)]
    public string ScheduledTime { get; set; } = "09:00";

    [MaxLength(30)]
    public string DaysOfWeek { get; set; } = "1,2,3,4,5,6,7";

    public bool ReminderEnabled { get; set; } = true;

    /// <summary>"escalate" | "alarm" | "notification"</summary>
    [MaxLength(20)]
    public string ReminderMode { get; set; } = "escalate";

    public int? Calories { get; set; }
    public int? ProteinGrams { get; set; }

    [MaxLength(1200)]
    public string? RecipeDetails { get; set; }

    public bool IsActive { get; set; } = true;
    public int SortOrder { get; set; } = 0;

    [MaxLength(20)]
    public string Source { get; set; } = "Manual"; // Manual | AI | Admin

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

public class TaskCompletion
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public User? User { get; set; }

    public Guid HabitTaskId { get; set; }
    public HabitTask? HabitTask { get; set; }

    [Required, MaxLength(16)]
    public string CompletedDate { get; set; } = string.Empty;

    public int XpEarned { get; set; } = 25;
    public DateTime CompletedAt { get; set; } = DateTime.UtcNow;
}
