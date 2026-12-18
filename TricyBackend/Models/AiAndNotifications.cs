using System.ComponentModel.DataAnnotations;

namespace TricyBackend.Models;

public class AiProgramProposal
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public User? User { get; set; }

    /// <summary>"daily" veya "weekly"</summary>
    [MaxLength(20)]
    public string ProgramType { get; set; } = "daily";

    [MaxLength(180)]
    public string Title { get; set; } = string.Empty;

    public string CoachMessage { get; set; } = string.Empty;

    /// <summary>ProposedTaskItem listesinin JSON hali</summary>
    public string ItemsJson { get; set; } = "[]";

    /// <summary>"Pending" | "Approved" | "Rejected"</summary>
    [MaxLength(20)]
    public string Status { get; set; } = "Pending";

    public bool IsOfflineFallback { get; set; } = false;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? RespondedAt { get; set; }
}

public class ChatMessage
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public User? User { get; set; }

    [MaxLength(20)]
    public string Role { get; set; } = "assistant"; // user | assistant

    public string Content { get; set; } = string.Empty;
    public Guid? ProposalId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public class AppNotification
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public User? User { get; set; }

    [MaxLength(160)]
    public string Title { get; set; } = string.Empty;

    [MaxLength(500)]
    public string Body { get; set; } = string.Empty;

    /// <summary>"ProgramApproval" | "TaskReminder" | "LevelUp" | "Motivation"</summary>
    [MaxLength(40)]
    public string Type { get; set; } = "Motivation";

    public Guid? ReferenceId { get; set; }
    public bool IsRead { get; set; } = false;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
