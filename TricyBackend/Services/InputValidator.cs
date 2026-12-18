using System.Net.Mail;
using System.Text.RegularExpressions;

namespace TricyBackend.Services;

public static partial class InputValidator
{
    private static readonly HashSet<string> AllowedCategories = new(StringComparer.OrdinalIgnoreCase)
    {
        "Genel", "Spor", "Su", "Beslenme", "Uyku", "Odak", "Sağlık"
    };

    private static readonly HashSet<string> AllowedActivityLevels = new(StringComparer.OrdinalIgnoreCase)
    {
        "sedanter", "hafif", "orta", "aktif", "cok_aktif"
    };

    private static readonly HashSet<string> AllowedTotems = new(StringComparer.OrdinalIgnoreCase)
    {
        "gorilla", "flamingo", "summit"
    };

    private static readonly HashSet<string> AllowedAdminRoles = new(StringComparer.OrdinalIgnoreCase)
    {
        "SuperAdmin", "Moderator", "Viewer"
    };

    private static readonly HashSet<string> AllowedReminderModes = new(StringComparer.OrdinalIgnoreCase)
    {
        "escalate", "alarm", "notification"
    };

    [GeneratedRegex(@"^([01]\d|2[0-3]):([0-5]\d)$")]
    private static partial Regex TimeRegex();

    public static bool IsValidEmail(string? email)
    {
        if (string.IsNullOrWhiteSpace(email) || email.Length > 180) return false;
        try
        {
            var addr = new MailAddress(email.Trim());
            return string.Equals(addr.Address, email.Trim(), StringComparison.OrdinalIgnoreCase)
                   && addr.Host.Contains('.');
        }
        catch
        {
            return false;
        }
    }

    public static (bool IsValid, string? Error) ValidatePassword(string? password, int minLength = 8)
    {
        if (string.IsNullOrEmpty(password))
            return (false, "Şifre zorunludur.");
        if (password.Length < minLength)
            return (false, $"Şifre en az {minLength} karakter olmalıdır.");
        if (password.Length > 128)
            return (false, "Şifre en fazla 128 karakter olabilir.");
        bool hasLetter = password.Any(char.IsLetter);
        bool hasDigit = password.Any(char.IsDigit);
        if (!hasLetter || !hasDigit)
            return (false, "Şifre en az bir harf ve bir rakam içermelidir.");
        return (true, null);
    }

    public static string NormalizeTime(string? raw, string fallback = "09:00")
    {
        if (string.IsNullOrWhiteSpace(raw)) return fallback;
        var trimmed = raw.Trim();
        if (TimeRegex().IsMatch(trimmed)) return trimmed;

        var parts = trimmed.Split(':');
        if (parts.Length >= 2 && int.TryParse(parts[0], out var h) && int.TryParse(parts[1], out var m))
        {
            return $"{Math.Clamp(h, 0, 23):D2}:{Math.Clamp(m, 0, 59):D2}";
        }
        return fallback;
    }

    public static string NormalizeDays(string? raw, string fallback = "1,2,3,4,5,6,7")
    {
        if (string.IsNullOrWhiteSpace(raw)) return fallback;
        var valid = raw.Split(',', StringSplitOptions.RemoveEmptyEntries)
            .Select(s => int.TryParse(s.Trim(), out var n) ? n : 0)
            .Where(n => n is >= 1 and <= 7)
            .Distinct()
            .OrderBy(n => n)
            .ToList();
        return valid.Count > 0 ? string.Join(",", valid) : fallback;
    }

    public static string NormalizeCategory(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "Genel";
        var match = AllowedCategories.FirstOrDefault(c => c.Equals(raw.Trim(), StringComparison.OrdinalIgnoreCase));
        return match ?? "Genel";
    }

    public static string NormalizeActivityLevel(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "orta";
        var lower = raw.Trim().ToLowerInvariant();
        return AllowedActivityLevels.Contains(lower) ? lower : "orta";
    }

    public static string NormalizeGender(string? raw) =>
        string.Equals(raw?.Trim(), "k", StringComparison.OrdinalIgnoreCase) ? "k" : "e";

    public static string NormalizeTotem(string? raw, string gender = "e")
    {
        if (!string.IsNullOrWhiteSpace(raw))
        {
            var lower = raw.Trim().ToLowerInvariant();
            if (AllowedTotems.Contains(lower)) return lower;
        }
        return NormalizeGender(gender) == "k" ? "flamingo" : "gorilla";
    }

    public static string NormalizeAdminRole(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "Moderator";
        var match = AllowedAdminRoles.FirstOrDefault(r => r.Equals(raw.Trim(), StringComparison.OrdinalIgnoreCase));
        return match ?? "Moderator";
    }

    public static string NormalizeReminderMode(string? raw, string fallback = "escalate")
    {
        if (string.IsNullOrWhiteSpace(raw)) return fallback;
        var lower = raw.Trim().ToLowerInvariant();
        return AllowedReminderModes.Contains(lower) ? lower : fallback;
    }

    public static string NormalizeTimeZone(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "Europe/Istanbul";
        var trimmed = raw.Trim();
        try
        {
            _ = TimeZoneInfo.FindSystemTimeZoneById(trimmed);
            return trimmed;
        }
        catch
        {
            return "Europe/Istanbul";
        }
    }

    public static string SanitizeText(string? raw, int maxLength)
    {
        if (string.IsNullOrWhiteSpace(raw)) return string.Empty;
        var trimmed = raw.Trim();
        return trimmed.Length <= maxLength ? trimmed : trimmed[..maxLength];
    }
}
