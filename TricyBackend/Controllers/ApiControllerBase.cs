using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;

namespace TricyBackend.Controllers;

public abstract class ApiControllerBase : ControllerBase
{
    protected Guid CurrentUserId
    {
        get
        {
            var raw = User.FindFirstValue(ClaimTypes.NameIdentifier)
                      ?? User.FindFirstValue("sub");
            return Guid.TryParse(raw, out var id)
                ? id
                : throw new UnauthorizedAccessException("Geçersiz kullanıcı oturumu.");
        }
    }

    protected string CurrentActorName =>
        User.FindFirstValue(ClaimTypes.Name) ?? "unknown";

    protected string CurrentAdminRole =>
        User.FindFirstValue("admin_role") ?? "Viewer";

    protected string ClientIpAddress =>
        HttpContext.Request.Headers["X-Forwarded-For"].FirstOrDefault()?.Split(',')[0].Trim()
        ?? HttpContext.Connection.RemoteIpAddress?.ToString()
        ?? "unknown";

    protected string ClientUserAgent =>
        InputValidatorSafe(HttpContext.Request.Headers.UserAgent.ToString(), 240);

    private static string InputValidatorSafe(string value, int maxLen) =>
        value.Length <= maxLen ? value : value[..maxLen];
}
