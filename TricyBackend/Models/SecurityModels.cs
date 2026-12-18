using System.ComponentModel.DataAnnotations;

namespace TricyBackend.Models;

public class AdminAccount
{
    public Guid Id { get; set; } = Guid.NewGuid();

    [Required, MaxLength(80)]
    public string Username { get; set; } = string.Empty;

    [Required, MaxLength(120)]
    public string DisplayName { get; set; } = string.Empty;

    [Required]
    public string PasswordHash { get; set; } = string.Empty;

    /// <summary>"SuperAdmin" | "Moderator" | "Viewer"</summary>
    [Required, MaxLength(30)]
    public string Role { get; set; } = "SuperAdmin";

    public bool IsActive { get; set; } = true;
    public bool MustChangePassword { get; set; } = false;
    public int FailedLoginAttempts { get; set; } = 0;
    public DateTime? LockoutUntilUtc { get; set; }
    public int TokenVersion { get; set; } = 1;
    public DateTime? LastLoginAtUtc { get; set; }
    public DateTime CreatedAtUtc { get; set; } = DateTime.UtcNow;
}

public class RefreshToken
{
    public Guid Id { get; set; } = Guid.NewGuid();

    /// <summary>"User" | "Admin"</summary>
    [Required, MaxLength(16)]
    public string SubjectType { get; set; } = "User";

    public Guid SubjectId { get; set; }

    [Required, MaxLength(128)]
    public string TokenHash { get; set; } = string.Empty;

    public DateTime CreatedAtUtc { get; set; } = DateTime.UtcNow;
    public DateTime ExpiresAtUtc { get; set; }
    public DateTime? RevokedAtUtc { get; set; }

    [MaxLength(128)]
    public string? ReplacedByTokenHash { get; set; }

    [MaxLength(64)]
    public string? IpAddress { get; set; }

    [MaxLength(250)]
    public string? UserAgent { get; set; }

    public bool IsActive => RevokedAtUtc is null && DateTime.UtcNow < ExpiresAtUtc;
}

public class AuditLog
{
    public Guid Id { get; set; } = Guid.NewGuid();

    [Required, MaxLength(80)]
    public string ActorUsername { get; set; } = string.Empty;

    [MaxLength(30)]
    public string ActorRole { get; set; } = string.Empty;

    [Required, MaxLength(64)]
    public string Action { get; set; } = string.Empty;

    [MaxLength(40)]
    public string? TargetType { get; set; }

    [MaxLength(80)]
    public string? TargetId { get; set; }

    [MaxLength(500)]
    public string Summary { get; set; } = string.Empty;

    [MaxLength(64)]
    public string? IpAddress { get; set; }

    public DateTime CreatedAtUtc { get; set; } = DateTime.UtcNow;
}
