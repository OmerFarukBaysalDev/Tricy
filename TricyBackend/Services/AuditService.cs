using TricyBackend.Data;
using TricyBackend.Models;

namespace TricyBackend.Services;

public class AuditService
{
    public void Record(
        AppDbContext db,
        string actorUsername,
        string actorRole,
        string action,
        string summary,
        string? targetType = null,
        string? targetId = null,
        string? ipAddress = null)
    {
        db.AuditLogs.Add(new AuditLog
        {
            ActorUsername = InputValidator.SanitizeText(actorUsername, 80),
            ActorRole = InputValidator.SanitizeText(actorRole, 30),
            Action = InputValidator.SanitizeText(action, 64),
            TargetType = targetType is null ? null : InputValidator.SanitizeText(targetType, 40),
            TargetId = targetId is null ? null : InputValidator.SanitizeText(targetId, 80),
            Summary = InputValidator.SanitizeText(summary, 500),
            IpAddress = ipAddress is null ? null : InputValidator.SanitizeText(ipAddress, 64),
            CreatedAtUtc = DateTime.UtcNow
        });
    }
}
