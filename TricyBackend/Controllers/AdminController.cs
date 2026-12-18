using System.Diagnostics;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Models;
using TricyBackend.Services;

namespace TricyBackend.Controllers;

public record AdminLoginRequest(string Username, string Password);
public record AdminChangePasswordRequest(string CurrentPassword, string NewPassword);
public record AdminCreateAccountRequest(string Username, string DisplayName, string Password, string Role);
public record AdminUpdateAccountRequest(string? DisplayName, string? Role, bool? IsActive, string? NewPassword);

public record AdminUpdateUserRequest(
    string? Name,
    string? Gender,
    string? Totem,
    int? TotalXp,
    int? CurrentStreak,
    string? PrimaryGoal,
    bool? OnboardingCompleted
);

public record AdminSuspendUserRequest(bool IsSuspended, string? Reason);
public record AdminResetUserPasswordRequest(string NewPassword);

public record AdminCreateTaskRequest(
    Guid UserId,
    string Title,
    string? Description,
    string? Category,
    int XpReward,
    string ScheduledTime,
    string DaysOfWeek
);

public record AdminUpdateTaskRequest(
    string? Title,
    string? Description,
    string? Category,
    int? XpReward,
    string? ScheduledTime,
    string? DaysOfWeek,
    bool? ReminderEnabled
);

public record AdminProposalStatusRequest(string Status, bool ApplyTasks = false);

public record AdminBroadcastRequest(
    Guid? UserId,
    string? Segment,
    string Title,
    string Body,
    string? Type
);

public record AdminAiSettingsRequest(
    string? Provider,
    string? Model,
    string? BaseUrl,
    string? SystemPromptAddon,
    string? ApiKey
);

[ApiController]
[Route("api/admin")]
public class AdminController : ApiControllerBase
{
    private const string RefreshCookieName = "tricy_admin_rt";

    private readonly AppDbContext _db;
    private readonly AuthService _auth;
    private readonly EvolutionService _evolution;
    private readonly AiCoachService _aiCoach;
    private readonly AuditService _audit;
    private readonly IConfiguration _config;

    private static readonly JsonSerializerOptions JsonOpts = new() { PropertyNameCaseInsensitive = true };

    public AdminController(
        AppDbContext db,
        AuthService auth,
        EvolutionService evolution,
        AiCoachService aiCoach,
        AuditService audit,
        IConfiguration config)
    {
        _db = db;
        _auth = auth;
        _evolution = evolution;
        _aiCoach = aiCoach;
        _audit = audit;
        _config = config;
    }

    private CookieOptions BuildRefreshCookieOptions(DateTime expiresUtc) => new()
    {
        HttpOnly = true,
        Secure = Request.IsHttps,
        SameSite = SameSiteMode.Strict,
        Path = "/api/admin",
        Expires = expiresUtc
    };

    // ==================== AUTH ====================

    [HttpPost("login")]
    [EnableRateLimiting("admin-login")]
    public async Task<ActionResult<object>> Login(AdminLoginRequest req)
    {
        var username = (req.Username ?? string.Empty).Trim().ToLowerInvariant();
        if (string.IsNullOrWhiteSpace(username) || string.IsNullOrEmpty(req.Password))
            return BadRequest(new { message = "Kullanıcı adı ve şifre zorunludur." });

        var admin = await _db.AdminAccounts.FirstOrDefaultAsync(a => a.Username == username);
        if (admin is null || !admin.IsActive)
        {
            _audit.Record(_db, username, "Anonymous", "AdminLoginFailed", "Bilinmeyen veya pasif yönetici giriş denemesi.", "AdminAccount", null, ClientIpAddress);
            await _db.SaveChangesAsync();
            return Unauthorized(new { message = "Yönetici kullanıcı adı veya şifre hatalı." });
        }

        if (admin.LockoutUntilUtc.HasValue && admin.LockoutUntilUtc.Value > DateTime.UtcNow)
        {
            var mins = Math.Ceiling((admin.LockoutUntilUtc.Value - DateTime.UtcNow).TotalMinutes);
            return StatusCode(StatusCodes.Status429TooManyRequests, new
            {
                message = $"Çok fazla hatalı giriş denemesi. Hesap {mins:F0} dakika kilitlendi."
            });
        }

        if (!_auth.VerifyPassword(req.Password, admin.PasswordHash))
        {
            admin.FailedLoginAttempts += 1;
            if (admin.FailedLoginAttempts >= 5)
            {
                admin.LockoutUntilUtc = DateTime.UtcNow.AddMinutes(15);
                admin.FailedLoginAttempts = 0;
            }
            _audit.Record(_db, admin.Username, admin.Role, "AdminLoginFailed", "Hatalı şifre ile yönetici giriş denemesi.", "AdminAccount", admin.Id.ToString(), ClientIpAddress);
            await _db.SaveChangesAsync();
            return Unauthorized(new { message = "Yönetici kullanıcı adı veya şifre hatalı." });
        }

        admin.FailedLoginAttempts = 0;
        admin.LockoutUntilUtc = null;
        admin.LastLoginAtUtc = DateTime.UtcNow;
        if (_auth.NeedsRehash(admin.PasswordHash))
            admin.PasswordHash = _auth.HashPassword(req.Password);

        var (accessToken, expiresAt) = _auth.GenerateAdminToken(admin);
        var (rawRefresh, refreshHash) = _auth.CreateRefreshTokenPair();
        var refreshExpiry = DateTime.UtcNow.AddDays(7);

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "Admin",
            SubjectId = admin.Id,
            TokenHash = refreshHash,
            ExpiresAtUtc = refreshExpiry,
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        _audit.Record(_db, admin.Username, admin.Role, "AdminLoginSuccess", "Yönetim paneline giriş yapıldı.", "AdminAccount", admin.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();

        Response.Cookies.Append(RefreshCookieName, rawRefresh, BuildRefreshCookieOptions(refreshExpiry));

        return Ok(new
        {
            token = accessToken,
            expiresAtUtc = expiresAt,
            admin = new
            {
                admin.Id,
                admin.Username,
                admin.DisplayName,
                admin.Role,
                admin.MustChangePassword,
                admin.LastLoginAtUtc
            }
        });
    }

    [HttpPost("refresh")]
    [EnableRateLimiting("admin-login")]
    public async Task<ActionResult<object>> RefreshSession()
    {
        if (!Request.Cookies.TryGetValue(RefreshCookieName, out var rawCookie) || string.IsNullOrWhiteSpace(rawCookie))
            return Unauthorized(new { message = "Aktif oturum bulunamadı." });

        var hash = _auth.HashToken(rawCookie);
        var existing = await _db.RefreshTokens
            .FirstOrDefaultAsync(r => r.TokenHash == hash && r.SubjectType == "Admin");

        if (existing is null || !existing.IsActive)
        {
            Response.Cookies.Delete(RefreshCookieName, new CookieOptions { Path = "/api/admin" });
            return Unauthorized(new { message = "Oturum süresi doldu." });
        }

        var admin = await _db.AdminAccounts.FindAsync(existing.SubjectId);
        if (admin is null || !admin.IsActive)
            return Unauthorized(new { message = "Yönetici hesabı aktif değil." });

        var (newRaw, newHash) = _auth.CreateRefreshTokenPair();
        var refreshExpiry = DateTime.UtcNow.AddDays(7);
        existing.RevokedAtUtc = DateTime.UtcNow;
        existing.ReplacedByTokenHash = newHash;

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "Admin",
            SubjectId = admin.Id,
            TokenHash = newHash,
            ExpiresAtUtc = refreshExpiry,
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        var (accessToken, expiresAt) = _auth.GenerateAdminToken(admin);
        await _db.SaveChangesAsync();

        Response.Cookies.Append(RefreshCookieName, newRaw, BuildRefreshCookieOptions(refreshExpiry));

        return Ok(new
        {
            token = accessToken,
            expiresAtUtc = expiresAt,
            admin = new
            {
                admin.Id,
                admin.Username,
                admin.DisplayName,
                admin.Role,
                admin.MustChangePassword,
                admin.LastLoginAtUtc
            }
        });
    }

    [HttpPost("logout")]
    public async Task<IActionResult> Logout()
    {
        if (Request.Cookies.TryGetValue(RefreshCookieName, out var rawCookie) && !string.IsNullOrWhiteSpace(rawCookie))
        {
            var hash = _auth.HashToken(rawCookie);
            var tokenRow = await _db.RefreshTokens
                .FirstOrDefaultAsync(r => r.TokenHash == hash && r.SubjectType == "Admin");
            if (tokenRow is not null && tokenRow.RevokedAtUtc is null)
            {
                tokenRow.RevokedAtUtc = DateTime.UtcNow;
                await _db.SaveChangesAsync();
            }
        }
        Response.Cookies.Delete(RefreshCookieName, new CookieOptions { Path = "/api/admin" });
        return NoContent();
    }

    [Authorize(Roles = "Admin")]
    [HttpGet("me")]
    public async Task<ActionResult<object>> GetMe()
    {
        var admin = await _db.AdminAccounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == CurrentUserId);
        if (admin is null) return NotFound();

        return Ok(new
        {
            admin.Id,
            admin.Username,
            admin.DisplayName,
            admin.Role,
            admin.MustChangePassword,
            admin.LastLoginAtUtc,
            admin.CreatedAtUtc
        });
    }

    [Authorize(Roles = "Admin")]
    [HttpPost("change-password")]
    public async Task<ActionResult<object>> ChangePassword(AdminChangePasswordRequest req)
    {
        var admin = await _db.AdminAccounts.FindAsync(CurrentUserId);
        if (admin is null) return NotFound();

        if (!_auth.VerifyPassword(req.CurrentPassword, admin.PasswordHash))
            return BadRequest(new { message = "Mevcut şifre hatalı." });

        var (ok, err) = InputValidator.ValidatePassword(req.NewPassword, minLength: 10);
        if (!ok) return BadRequest(new { message = err });

        admin.PasswordHash = _auth.HashPassword(req.NewPassword);
        admin.MustChangePassword = false;
        admin.TokenVersion += 1;

        var activeTokens = await _db.RefreshTokens
            .Where(r => r.SubjectType == "Admin" && r.SubjectId == admin.Id && r.RevokedAtUtc == null)
            .ToListAsync();
        foreach (var t in activeTokens) t.RevokedAtUtc = DateTime.UtcNow;

        var (accessToken, expiresAt) = _auth.GenerateAdminToken(admin);
        var (rawRefresh, refreshHash) = _auth.CreateRefreshTokenPair();
        var refreshExpiry = DateTime.UtcNow.AddDays(7);

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "Admin",
            SubjectId = admin.Id,
            TokenHash = refreshHash,
            ExpiresAtUtc = refreshExpiry,
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        _audit.Record(_db, admin.Username, admin.Role, "AdminPasswordChanged", "Yönetici şifresi değiştirildi, eski oturumlar iptal edildi.", "AdminAccount", admin.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();

        Response.Cookies.Append(RefreshCookieName, rawRefresh, BuildRefreshCookieOptions(refreshExpiry));
        return Ok(new { message = "Şifreniz güvenle güncellendi.", token = accessToken, expiresAtUtc = expiresAt });
    }

    // ==================== DASHBOARD ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("dashboard")]
    public async Task<ActionResult<object>> GetDashboard()
    {
        var localToday = EvolutionService.GetLocalDate("Europe/Istanbul");
        var todayKey = localToday.ToString("yyyy-MM-dd");
        var sevenDaysAgoUtc = DateTime.UtcNow.AddDays(-7);

        var users = await _db.Users.AsNoTracking().ToListAsync();
        var activeTasks = await _db.HabitTasks.AsNoTracking().Where(t => t.IsActive).ToListAsync();
        var totalCompletions = await _db.TaskCompletions.CountAsync();
        var todayCompletions = await _db.TaskCompletions.CountAsync(c => c.CompletedDate == todayKey);
        var proposals = await _db.AiProgramProposals.AsNoTracking().ToListAsync();
        var totalNotifications = await _db.AppNotifications.CountAsync();

        var last14Dates = Enumerable.Range(0, 14).Select(i => localToday.AddDays(-13 + i)).ToList();
        var dateKeys = last14Dates.Select(d => d.ToString("yyyy-MM-dd")).ToList();
        var recentCompletions = await _db.TaskCompletions
            .AsNoTracking()
            .Where(c => dateKeys.Contains(c.CompletedDate))
            .ToListAsync();

        var activity14Days = last14Dates.Select(d =>
        {
            var key = d.ToString("yyyy-MM-dd");
            var items = recentCompletions.Where(c => c.CompletedDate == key).ToList();
            return new
            {
                date = key,
                label = d.ToString("dd.MM"),
                completions = items.Count,
                xp = items.Sum(x => x.XpEarned),
                uniqueUsers = items.Select(x => x.UserId).Distinct().Count()
            };
        }).ToList();

        var categoryBreakdown = activeTasks
            .GroupBy(t => t.Category)
            .Select(g => new { category = g.Key, count = g.Count() })
            .OrderByDescending(x => x.count)
            .ToList();

        var topUsers = users
            .OrderByDescending(u => u.TotalXp)
            .Take(8)
            .Select(u =>
            {
                var evo = _evolution.Calculate(u);
                return new
                {
                    u.Id,
                    u.Name,
                    u.Email,
                    u.IsSuspended,
                    evo.Level,
                    evo.Totem,
                    evo.AnimalType,
                    evo.StageName,
                    u.TotalXp,
                    streak = evo.StreakCycle,
                    u.LastActiveAt
                };
            }).ToList();

        var recentAudits = await _db.AuditLogs
            .AsNoTracking()
            .OrderByDescending(a => a.CreatedAtUtc)
            .Take(6)
            .Select(a => new
            {
                a.Id,
                a.ActorUsername,
                a.ActorRole,
                a.Action,
                a.Summary,
                a.IpAddress,
                a.CreatedAtUtc
            })
            .ToListAsync();

        var approvedCount = proposals.Count(p => p.Status == "Approved");
        var pendingCount = proposals.Count(p => p.Status == "Pending");
        var rejectedCount = proposals.Count(p => p.Status == "Rejected");
        var decidedCount = approvedCount + rejectedCount;
        var approvalRate = decidedCount > 0 ? Math.Round(approvedCount / (double)decidedCount * 100.0, 1) : 0;

        return Ok(new
        {
            totalUsers = users.Count,
            activeUsers7d = users.Count(u => u.LastActiveAt >= sevenDaysAgoUtc && !u.IsSuspended),
            suspendedUsers = users.Count(u => u.IsSuspended),
            onboardedUsers = users.Count(u => u.OnboardingCompleted),
            totalActiveTasks = activeTasks.Count,
            aiGeneratedTasks = activeTasks.Count(t => t.Source == "AI"),
            totalCompletions,
            todayCompletions,
            totalXpDistributed = users.Sum(u => u.TotalXp),
            pendingProposals = pendingCount,
            approvedProposals = approvedCount,
            rejectedProposals = rejectedCount,
            proposalApprovalRate = approvalRate,
            totalNotifications,
            aiModel = await GetSettingAsync("AiSettings:Model", _config["AiSettings:Model"] ?? "gemini-3-flash-preview"),
            aiProvider = await GetSettingAsync("AiSettings:Provider", _config["AiSettings:Provider"] ?? "GeminiInteractions"),
            activity14Days,
            categoryBreakdown,
            topUsers,
            recentAudits
        });
    }

    // ==================== USERS ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("users")]
    public async Task<ActionResult<object>> GetUsers(
        [FromQuery] string? q,
        [FromQuery] string? status,
        [FromQuery] string? totem,
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 25)
    {
        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 5, 100);

        var query = _db.Users.AsNoTracking().AsQueryable();

        if (!string.IsNullOrWhiteSpace(q))
        {
            var term = q.Trim().ToLower();
            query = query.Where(u => u.Name.ToLower().Contains(term) || u.Email.ToLower().Contains(term));
        }

        if (string.Equals(status, "active", StringComparison.OrdinalIgnoreCase))
            query = query.Where(u => !u.IsSuspended);
        else if (string.Equals(status, "suspended", StringComparison.OrdinalIgnoreCase))
            query = query.Where(u => u.IsSuspended);
        else if (string.Equals(status, "pending_onboarding", StringComparison.OrdinalIgnoreCase))
            query = query.Where(u => !u.OnboardingCompleted);

        if (!string.IsNullOrWhiteSpace(totem))
        {
            var t = totem.Trim().ToLower();
            query = query.Where(u => u.Totem == t);
        }

        var totalCount = await query.CountAsync();
        var users = await query
            .OrderByDescending(u => u.CreatedAt)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ToListAsync();

        var userIds = users.Select(u => u.Id).ToList();
        var taskCounts = await _db.HabitTasks
            .AsNoTracking()
            .Where(t => t.IsActive && userIds.Contains(t.UserId))
            .GroupBy(t => t.UserId)
            .Select(g => new { UserId = g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.UserId, x => x.Count);

        var items = users.Select(u =>
        {
            var evo = _evolution.Calculate(u);
            return new
            {
                u.Id,
                u.Name,
                u.Email,
                u.Gender,
                totem = evo.Totem,
                u.Age,
                u.HeightCm,
                u.WeightKg,
                u.ActivityLevel,
                u.PrimaryGoal,
                u.WakeUpTime,
                u.SleepTime,
                u.OnboardingCompleted,
                u.IsSuspended,
                u.SuspendedReason,
                u.TotalXp,
                currentStreak = evo.StreakCycle,
                longestStreak = evo.LongestStreak,
                u.TotalCompletedDays,
                u.LastActiveAt,
                u.CreatedAt,
                activeTaskCount = taskCounts.GetValueOrDefault(u.Id, 0),
                level = evo.Level,
                animalType = evo.AnimalType,
                stageName = evo.StageName,
                bmi = evo.Bmi
            };
        }).ToList();

        return Ok(new
        {
            totalCount,
            page,
            pageSize,
            totalPages = (int)Math.Ceiling(totalCount / (double)pageSize),
            items
        });
    }

    [Authorize(Roles = "Admin")]
    [HttpGet("users/{id:guid}")]
    public async Task<ActionResult<object>> GetUserDetail(Guid id)
    {
        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == id);
        if (user is null) return NotFound();

        var evo = _evolution.Calculate(user);
        var tasks = await _db.HabitTasks
            .AsNoTracking()
            .Where(t => t.UserId == id && t.IsActive)
            .OrderBy(t => t.ScheduledTime)
            .Select(t => new { t.Id, t.Title, t.Description, t.Category, t.XpReward, t.ScheduledTime, t.DaysOfWeek, t.Source, t.ReminderEnabled })
            .ToListAsync();

        var recentCompletions = await _db.TaskCompletions
            .AsNoTracking()
            .Include(c => c.HabitTask)
            .Where(c => c.UserId == id)
            .OrderByDescending(c => c.CompletedAt)
            .Take(20)
            .Select(c => new
            {
                c.Id,
                taskTitle = c.HabitTask != null ? c.HabitTask.Title : "Silinmiş Görev",
                c.CompletedDate,
                c.XpEarned,
                c.CompletedAt
            })
            .ToListAsync();

        var proposals = await _db.AiProgramProposals
            .AsNoTracking()
            .Where(p => p.UserId == id)
            .OrderByDescending(p => p.CreatedAt)
            .Take(10)
            .Select(p => new { p.Id, p.Title, p.ProgramType, p.Status, p.IsOfflineFallback, p.CreatedAt })
            .ToListAsync();

        var activeSessions = await _db.RefreshTokens
            .CountAsync(r => r.SubjectType == "User" && r.SubjectId == id && r.RevokedAtUtc == null && r.ExpiresAtUtc > DateTime.UtcNow);

        return Ok(new
        {
            user = new
            {
                user.Id,
                user.Name,
                user.Email,
                user.Gender,
                totem = evo.Totem,
                user.Age,
                user.HeightCm,
                user.WeightKg,
                user.ActivityLevel,
                user.PrimaryGoal,
                user.WakeUpTime,
                user.SleepTime,
                user.DailyAvailableMinutes,
                user.HealthNotes,
                user.TimeZoneId,
                user.OnboardingCompleted,
                user.IsSuspended,
                user.SuspendedReason,
                user.TotalXp,
                user.CurrentStreak,
                user.LongestStreak,
                user.TotalCompletedDays,
                user.LastCompletedDate,
                user.LastActiveAt,
                user.CreatedAt
            },
            evolution = evo,
            activeSessions,
            tasks,
            recentCompletions,
            proposals
        });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPut("users/{id:guid}")]
    public async Task<IActionResult> UpdateUser(Guid id, AdminUpdateUserRequest req)
    {
        var user = await _db.Users.FindAsync(id);
        if (user is null) return NotFound();

        if (!string.IsNullOrWhiteSpace(req.Name)) user.Name = InputValidator.SanitizeText(req.Name, 100);
        if (!string.IsNullOrWhiteSpace(req.Gender)) user.Gender = InputValidator.NormalizeGender(req.Gender);
        if (!string.IsNullOrWhiteSpace(req.Totem)) user.Totem = InputValidator.NormalizeTotem(req.Totem, user.Gender);
        if (req.TotalXp.HasValue) user.TotalXp = Math.Max(0, req.TotalXp.Value);
        if (req.CurrentStreak.HasValue)
        {
            user.CurrentStreak = Math.Max(0, req.CurrentStreak.Value);
            user.LongestStreak = Math.Max(user.LongestStreak, user.CurrentStreak);
            if (user.CurrentStreak > 0 && string.IsNullOrWhiteSpace(user.LastCompletedDate))
                user.LastCompletedDate = EvolutionService.GetTodayKey(user.TimeZoneId);
        }
        if (req.PrimaryGoal is not null) user.PrimaryGoal = InputValidator.SanitizeText(req.PrimaryGoal, 160);
        if (req.OnboardingCompleted.HasValue) user.OnboardingCompleted = req.OnboardingCompleted.Value;
        user.UpdatedAt = DateTime.UtcNow;

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "UserUpdated",
            $"Kullanıcı güncellendi: {user.Email} (XP: {user.TotalXp}, Seri: {user.CurrentStreak})",
            "User", user.Id.ToString(), ClientIpAddress);

        await _db.SaveChangesAsync();
        return Ok(new { message = "Kullanıcı güncellendi.", evolution = _evolution.Calculate(user) });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("users/{id:guid}/suspend")]
    public async Task<IActionResult> ToggleSuspendUser(Guid id, AdminSuspendUserRequest req)
    {
        var user = await _db.Users.FindAsync(id);
        if (user is null) return NotFound();

        user.IsSuspended = req.IsSuspended;
        user.SuspendedReason = req.IsSuspended ? InputValidator.SanitizeText(req.Reason, 300) : null;
        if (req.IsSuspended)
        {
            user.TokenVersion += 1;
            var tokens = await _db.RefreshTokens
                .Where(r => r.SubjectType == "User" && r.SubjectId == id && r.RevokedAtUtc == null)
                .ToListAsync();
            foreach (var t in tokens) t.RevokedAtUtc = DateTime.UtcNow;
        }
        user.UpdatedAt = DateTime.UtcNow;

        _audit.Record(_db, CurrentActorName, CurrentAdminRole,
            req.IsSuspended ? "UserSuspended" : "UserUnsuspended",
            $"{user.Email} {(req.IsSuspended ? "askıya alındı" : "askısı kaldırıldı")}. {(string.IsNullOrWhiteSpace(req.Reason) ? "" : "Neden: " + req.Reason)}",
            "User", user.Id.ToString(), ClientIpAddress);

        await _db.SaveChangesAsync();
        return Ok(new { message = req.IsSuspended ? "Kullanıcı askıya alındı ve aktif oturumları kapatıldı." : "Kullanıcı hesabı tekrar aktifleştirildi." });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("users/{id:guid}/revoke-sessions")]
    public async Task<IActionResult> RevokeUserSessions(Guid id)
    {
        var user = await _db.Users.FindAsync(id);
        if (user is null) return NotFound();

        user.TokenVersion += 1;
        var tokens = await _db.RefreshTokens
            .Where(r => r.SubjectType == "User" && r.SubjectId == id && r.RevokedAtUtc == null)
            .ToListAsync();
        foreach (var t in tokens) t.RevokedAtUtc = DateTime.UtcNow;

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "UserSessionsRevoked",
            $"{user.Email} kullanıcısının tüm oturumları sonlandırıldı.", "User", user.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "Tüm kullanıcı oturumları sonlandırıldı." });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("users/{id:guid}/reset-password")]
    public async Task<IActionResult> ResetUserPassword(Guid id, AdminResetUserPasswordRequest req)
    {
        var user = await _db.Users.FindAsync(id);
        if (user is null) return NotFound();

        var (ok, err) = InputValidator.ValidatePassword(req.NewPassword, minLength: 8);
        if (!ok) return BadRequest(new { message = err });

        user.PasswordHash = _auth.HashPassword(req.NewPassword);
        user.TokenVersion += 1;
        user.UpdatedAt = DateTime.UtcNow;

        var tokens = await _db.RefreshTokens
            .Where(r => r.SubjectType == "User" && r.SubjectId == id && r.RevokedAtUtc == null)
            .ToListAsync();
        foreach (var t in tokens) t.RevokedAtUtc = DateTime.UtcNow;

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "UserPasswordReset",
            $"{user.Email} kullanıcısının şifresi sıfırlandı.", "User", user.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "Kullanıcı şifresi sıfırlandı ve eski oturumlar kapatıldı." });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpDelete("users/{id:guid}")]
    public async Task<IActionResult> DeleteUser(Guid id)
    {
        var user = await _db.Users.FindAsync(id);
        if (user is null) return NotFound();

        var email = user.Email;
        var completions = await _db.TaskCompletions.Where(c => c.UserId == id).ToListAsync();
        var tokens = await _db.RefreshTokens.Where(r => r.SubjectType == "User" && r.SubjectId == id).ToListAsync();
        _db.TaskCompletions.RemoveRange(completions);
        _db.RefreshTokens.RemoveRange(tokens);
        _db.Users.Remove(user);

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "UserDeleted",
            $"Kullanıcı ve tüm verileri silindi: {email}", "User", id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [Authorize(Roles = "Admin")]
    [HttpGet("users/export")]
    public async Task<IActionResult> ExportUsersCsv()
    {
        var users = await _db.Users.AsNoTracking().OrderByDescending(u => u.CreatedAt).ToListAsync();
        var sb = new StringBuilder();
        sb.AppendLine("Id,Ad,Eposta,Durum,Totem,Seviye,ToplamXP,GuncelSeri,EnUzunSeri,VKI,Hedef,KayitTarihi");

        static string CsvSafe(string? raw)
        {
            var s = (raw ?? string.Empty).Replace("\"", "\"\"");
            if (s.StartsWith('=') || s.StartsWith('+') || s.StartsWith('-') || s.StartsWith('@'))
                s = "'" + s;
            return $"\"{s}\"";
        }

        foreach (var u in users)
        {
            var evo = _evolution.Calculate(u);
            sb.AppendLine(string.Join(",",
                u.Id,
                CsvSafe(u.Name),
                CsvSafe(u.Email),
                u.IsSuspended ? "Askida" : "Aktif",
                evo.AnimalType,
                evo.Level,
                u.TotalXp,
                evo.StreakCycle,
                evo.LongestStreak,
                evo.Bmi.ToString("F1"),
                CsvSafe(u.PrimaryGoal),
                u.CreatedAt.ToString("yyyy-MM-dd HH:mm")));
        }

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "UsersExported",
            $"{users.Count} kullanıcı CSV olarak dışa aktarıldı.", "User", null, ClientIpAddress);
        await _db.SaveChangesAsync();

        var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
        return File(bytes, "text/csv; charset=utf-8", $"tricy-kullanicilar-{DateTime.UtcNow:yyyyMMdd}.csv");
    }

    // ==================== TASKS ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("tasks")]
    public async Task<ActionResult<object>> GetTasks([FromQuery] string? q, [FromQuery] string? source, [FromQuery] string? category)
    {
        var query = _db.HabitTasks
            .AsNoTracking()
            .Include(t => t.User)
            .Where(t => t.IsActive);

        if (!string.IsNullOrWhiteSpace(q))
        {
            var term = q.Trim().ToLower();
            query = query.Where(t => t.Title.ToLower().Contains(term) || (t.User != null && t.User.Name.ToLower().Contains(term)));
        }
        if (!string.IsNullOrWhiteSpace(source))
            query = query.Where(t => t.Source == source);
        if (!string.IsNullOrWhiteSpace(category))
            query = query.Where(t => t.Category == category);

        var tasks = await query
            .OrderByDescending(t => t.CreatedAt)
            .Take(250)
            .Select(t => new
            {
                t.Id,
                t.UserId,
                userName = t.User != null ? t.User.Name : "-",
                userEmail = t.User != null ? t.User.Email : "-",
                t.Title,
                t.Description,
                t.Category,
                t.XpReward,
                t.ScheduledTime,
                t.DaysOfWeek,
                t.ReminderEnabled,
                t.Source,
                t.CreatedAt
            })
            .ToListAsync();

        return Ok(tasks);
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("tasks")]
    public async Task<ActionResult<object>> CreateTask(AdminCreateTaskRequest req)
    {
        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == req.UserId);
        if (user is null) return BadRequest(new { message = "Kullanıcı bulunamadı." });

        var title = InputValidator.SanitizeText(req.Title, 180);
        if (string.IsNullOrWhiteSpace(title)) return BadRequest(new { message = "Görev başlığı zorunludur." });

        var task = new HabitTask
        {
            UserId = req.UserId,
            Title = title,
            Description = string.IsNullOrWhiteSpace(req.Description) ? null : InputValidator.SanitizeText(req.Description, 400),
            Category = InputValidator.NormalizeCategory(req.Category),
            XpReward = Math.Clamp(req.XpReward, 5, 500),
            ScheduledTime = InputValidator.NormalizeTime(req.ScheduledTime, "09:00"),
            DaysOfWeek = InputValidator.NormalizeDays(req.DaysOfWeek, "1,2,3,4,5,6,7"),
            ReminderEnabled = true,
            Source = "Admin",
            UpdatedAt = DateTime.UtcNow
        };

        _db.HabitTasks.Add(task);
        _db.AppNotifications.Add(new AppNotification
        {
            UserId = req.UserId,
            Title = "Yeni Görev Atandı",
            Body = $"\"{task.Title}\" ({task.ScheduledTime}, +{task.XpReward} XP) programına eklendi.",
            Type = "TaskReminder",
            ReferenceId = task.Id
        });

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "TaskAssigned",
            $"{user.Email} kullanıcısına görev atandı: {task.Title}", "HabitTask", task.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { task.Id, task.Title });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPut("tasks/{id:guid}")]
    public async Task<IActionResult> UpdateTask(Guid id, AdminUpdateTaskRequest req)
    {
        var task = await _db.HabitTasks.FindAsync(id);
        if (task is null) return NotFound();

        if (!string.IsNullOrWhiteSpace(req.Title)) task.Title = InputValidator.SanitizeText(req.Title, 180);
        if (req.Description is not null) task.Description = InputValidator.SanitizeText(req.Description, 400);
        if (!string.IsNullOrWhiteSpace(req.Category)) task.Category = InputValidator.NormalizeCategory(req.Category);
        if (req.XpReward.HasValue) task.XpReward = Math.Clamp(req.XpReward.Value, 5, 500);
        if (!string.IsNullOrWhiteSpace(req.ScheduledTime)) task.ScheduledTime = InputValidator.NormalizeTime(req.ScheduledTime, task.ScheduledTime);
        if (!string.IsNullOrWhiteSpace(req.DaysOfWeek)) task.DaysOfWeek = InputValidator.NormalizeDays(req.DaysOfWeek, task.DaysOfWeek);
        if (req.ReminderEnabled.HasValue) task.ReminderEnabled = req.ReminderEnabled.Value;
        task.UpdatedAt = DateTime.UtcNow;

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "TaskUpdated",
            $"Görev güncellendi: {task.Title}", "HabitTask", task.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "Görev güncellendi." });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpDelete("tasks/{id:guid}")]
    public async Task<IActionResult> DeleteTask(Guid id)
    {
        var task = await _db.HabitTasks.FindAsync(id);
        if (task is null) return NotFound();

        task.IsActive = false;
        task.UpdatedAt = DateTime.UtcNow;
        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "TaskRemoved",
            $"Görev pasifleştirildi: {task.Title}", "HabitTask", task.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    // ==================== PROPOSALS ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("proposals")]
    public async Task<ActionResult<object>> GetProposals([FromQuery] string? status)
    {
        var query = _db.AiProgramProposals
            .AsNoTracking()
            .Include(p => p.User)
            .AsQueryable();

        if (!string.IsNullOrWhiteSpace(status))
            query = query.Where(p => p.Status == status);

        var list = await query
            .OrderByDescending(p => p.CreatedAt)
            .Take(120)
            .ToListAsync();

        var result = list.Select(p => new
        {
            p.Id,
            p.UserId,
            userName = p.User?.Name ?? "-",
            userEmail = p.User?.Email ?? "-",
            p.ProgramType,
            p.Title,
            p.CoachMessage,
            p.Status,
            p.IsOfflineFallback,
            p.CreatedAt,
            p.RespondedAt,
            items = JsonSerializer.Deserialize<List<ProposedTaskItem>>(p.ItemsJson, JsonOpts) ?? new()
        }).ToList();

        return Ok(result);
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("proposals/{id:guid}/status")]
    public async Task<IActionResult> ModerateProposal(Guid id, AdminProposalStatusRequest req)
    {
        var proposal = await _db.AiProgramProposals.FindAsync(id);
        if (proposal is null) return NotFound();

        var target = req.Status is "Approved" or "Rejected" ? req.Status : null;
        if (target is null) return BadRequest(new { message = "Geçersiz durum. 'Approved' veya 'Rejected' olmalıdır." });

        proposal.Status = target;
        proposal.RespondedAt = DateTime.UtcNow;

        if (target == "Approved" && req.ApplyTasks)
        {
            var items = JsonSerializer.Deserialize<List<ProposedTaskItem>>(proposal.ItemsJson, JsonOpts) ?? new();
            foreach (var item in items)
            {
                _db.HabitTasks.Add(new HabitTask
                {
                    UserId = proposal.UserId,
                    Title = InputValidator.SanitizeText(item.Title, 180),
                    Description = InputValidator.SanitizeText(item.Description, 400),
                    Category = InputValidator.NormalizeCategory(item.Category),
                    ScheduledTime = InputValidator.NormalizeTime(item.ScheduledTime),
                    DaysOfWeek = InputValidator.NormalizeDays(item.DaysOfWeek),
                    XpReward = Math.Clamp(item.XpReward, 10, 100),
                    ReminderEnabled = true,
                    ReminderMode = InputValidator.NormalizeReminderMode(item.ReminderMode),
                    Calories = item.Calories,
                    ProteinGrams = item.ProteinGrams,
                    RecipeDetails = string.IsNullOrWhiteSpace(item.RecipeDetails) ? null : InputValidator.SanitizeText(item.RecipeDetails, 1200),
                    Source = "AI"
                });
            }
        }

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "ProposalModerated",
            $"AI önerisi '{target}' olarak işaretlendi: {proposal.Title}", "AiProgramProposal", proposal.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "Öneri durumu güncellendi." });
    }

    // ==================== NOTIFICATIONS ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("notifications")]
    public async Task<ActionResult<object>> GetNotifications()
    {
        var list = await _db.AppNotifications
            .AsNoTracking()
            .Include(n => n.User)
            .OrderByDescending(n => n.CreatedAt)
            .Take(120)
            .Select(n => new
            {
                n.Id,
                n.UserId,
                userName = n.User != null ? n.User.Name : "-",
                n.Title,
                n.Body,
                n.Type,
                n.IsRead,
                n.CreatedAt
            })
            .ToListAsync();

        return Ok(list);
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("notifications/broadcast")]
    public async Task<ActionResult<object>> SendNotification(AdminBroadcastRequest req)
    {
        var title = InputValidator.SanitizeText(req.Title, 160);
        var body = InputValidator.SanitizeText(req.Body, 500);
        if (string.IsNullOrWhiteSpace(title) || string.IsNullOrWhiteSpace(body))
            return BadRequest(new { message = "Başlık ve içerik zorunludur." });

        List<Guid> targetIds;
        string segmentDesc;

        if (req.UserId.HasValue)
        {
            var exists = await _db.Users.AnyAsync(u => u.Id == req.UserId.Value);
            if (!exists) return BadRequest(new { message = "Kullanıcı bulunamadı." });
            targetIds = [req.UserId.Value];
            segmentDesc = $"Tekil kullanıcı ({req.UserId.Value})";
        }
        else
        {
            var cutoff7d = DateTime.UtcNow.AddDays(-7);
            var query = _db.Users.AsNoTracking().Where(u => !u.IsSuspended);
            switch ((req.Segment ?? "all").Trim().ToLowerInvariant())
            {
                case "active7d":
                    query = query.Where(u => u.LastActiveAt >= cutoff7d);
                    segmentDesc = "Son 7 günde aktif kullanıcılar";
                    break;
                case "inactive7d":
                    query = query.Where(u => u.LastActiveAt == null || u.LastActiveAt < cutoff7d);
                    segmentDesc = "Son 7 günde pasif kullanıcılar";
                    break;
                case "onboarding_incomplete":
                    query = query.Where(u => !u.OnboardingCompleted);
                    segmentDesc = "Kurulumu tamamlamayan kullanıcılar";
                    break;
                default:
                    segmentDesc = "Tüm aktif kullanıcılar";
                    break;
            }
            targetIds = await query.Select(u => u.Id).ToListAsync();
        }

        var notifType = string.IsNullOrWhiteSpace(req.Type) ? "Motivation" : InputValidator.SanitizeText(req.Type, 40);
        foreach (var uid in targetIds)
        {
            _db.AppNotifications.Add(new AppNotification
            {
                UserId = uid,
                Title = title,
                Body = body,
                Type = notifType
            });
        }

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "NotificationBroadcast",
            $"\"{title}\" bildirimi gönderildi ({targetIds.Count} kişi · {segmentDesc})",
            "AppNotification", null, ClientIpAddress);
        await _db.SaveChangesAsync();

        return Ok(new { sentCount = targetIds.Count, message = $"{targetIds.Count} kullanıcıya bildirim gönderildi." });
    }

    // ==================== AI & SYSTEM SETTINGS ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("ai-settings")]
    public async Task<ActionResult<object>> GetAiSettings()
    {
        var apiKey = await _aiCoach.GetEffectiveApiKeyAsync();
        var maskedKey = apiKey.Length > 8 ? $"{apiKey[..4]}••••••••{apiKey[^4..]}" : (apiKey.Length > 0 ? "••••" : "Tanımlı değil");
        var keyRow = await _db.SystemSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == "AiSettings:ApiKey");

        return Ok(new
        {
            provider = await GetSettingAsync("AiSettings:Provider", _config["AiSettings:Provider"] ?? "GeminiInteractions"),
            model = await GetSettingAsync("AiSettings:Model", _config["AiSettings:Model"] ?? "gemini-3-flash-preview"),
            baseUrl = await GetSettingAsync("AiSettings:BaseUrl", _config["AiSettings:BaseUrl"] ?? ""),
            systemPromptAddon = await GetSettingAsync("AiSettings:SystemPromptAddon", _config["AiSettings:SystemPromptAddon"] ?? ""),
            maskedApiKey = maskedKey,
            apiKeySource = keyRow is not null ? "Veritabanı (Şifreli)" : "appsettings.json"
        });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPut("ai-settings")]
    public async Task<IActionResult> UpdateAiSettings(AdminAiSettingsRequest req)
    {
        if (!string.IsNullOrWhiteSpace(req.Provider))
            await SetSettingAsync("AiSettings:Provider", req.Provider.Trim(), false);
        if (!string.IsNullOrWhiteSpace(req.Model))
            await SetSettingAsync("AiSettings:Model", req.Model.Trim(), false);
        if (!string.IsNullOrWhiteSpace(req.BaseUrl))
        {
            if (!Uri.TryCreate(req.BaseUrl.Trim(), UriKind.Absolute, out var uri) || (uri.Scheme != "https" && uri.Scheme != "http"))
                return BadRequest(new { message = "Geçerli bir HTTP/HTTPS Base URL girin." });
            await SetSettingAsync("AiSettings:BaseUrl", req.BaseUrl.Trim(), false);
        }
        if (req.SystemPromptAddon is not null)
            await SetSettingAsync("AiSettings:SystemPromptAddon", req.SystemPromptAddon.Trim(), false);

        var keyUpdated = false;
        if (!string.IsNullOrWhiteSpace(req.ApiKey))
        {
            var encrypted = _auth.ProtectSecret(req.ApiKey.Trim());
            await SetSettingAsync("AiSettings:ApiKey", encrypted, true);
            keyUpdated = true;
        }

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "AiSettingsUpdated",
            $"AI ayarları güncellendi (Model: {req.Model ?? "-"}, API Anahtarı: {(keyUpdated ? "Yenilendi" : "Değişmedi")}).",
            "SystemSetting", null, ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "AI ayarları güvenle kaydedildi." });
    }

    [Authorize(Roles = "SuperAdmin,Moderator")]
    [HttpPost("ai-settings/test")]
    public async Task<ActionResult<AiConnectionTestResult>> TestAiConnection()
    {
        var result = await _aiCoach.TestConnectionAsync();
        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "AiConnectionTested",
            $"AI bağlantı testi: {(result.Success ? "Başarılı" : "Başarısız")} ({result.Model}, {result.LatencyMs} ms)",
            "SystemSetting", null, ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(result);
    }

    // ==================== ADMIN ACCOUNTS (SuperAdmin) ====================

    [Authorize(Roles = "SuperAdmin")]
    [HttpGet("admins")]
    public async Task<ActionResult<object>> GetAdminAccounts()
    {
        var list = await _db.AdminAccounts
            .AsNoTracking()
            .OrderBy(a => a.CreatedAtUtc)
            .Select(a => new
            {
                a.Id,
                a.Username,
                a.DisplayName,
                a.Role,
                a.IsActive,
                a.FailedLoginAttempts,
                a.LockoutUntilUtc,
                a.LastLoginAtUtc,
                a.CreatedAtUtc
            })
            .ToListAsync();
        return Ok(list);
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("admins")]
    public async Task<ActionResult<object>> CreateAdminAccount(AdminCreateAccountRequest req)
    {
        var username = InputValidator.SanitizeText(req.Username, 80).ToLowerInvariant();
        var displayName = InputValidator.SanitizeText(req.DisplayName, 120);
        if (username.Length < 3 || username.Any(char.IsWhiteSpace))
            return BadRequest(new { message = "Kullanıcı adı boşluksuz ve en az 3 karakter olmalıdır." });
        if (displayName.Length < 2)
            return BadRequest(new { message = "Görünen ad en az 2 karakter olmalıdır." });

        var (ok, err) = InputValidator.ValidatePassword(req.Password, minLength: 10);
        if (!ok) return BadRequest(new { message = err });

        var exists = await _db.AdminAccounts.AnyAsync(a => a.Username == username);
        if (exists) return Conflict(new { message = "Bu yönetici kullanıcı adı zaten mevcut." });

        var role = InputValidator.NormalizeAdminRole(req.Role);
        var account = new AdminAccount
        {
            Username = username,
            DisplayName = displayName,
            PasswordHash = _auth.HashPassword(req.Password),
            Role = role,
            IsActive = true
        };

        _db.AdminAccounts.Add(account);
        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "AdminCreated",
            $"Yeni yönetici eklendi: {username} ({role})", "AdminAccount", account.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();

        return Ok(new { account.Id, account.Username, account.DisplayName, account.Role });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPut("admins/{id:guid}")]
    public async Task<IActionResult> UpdateAdminAccount(Guid id, AdminUpdateAccountRequest req)
    {
        var account = await _db.AdminAccounts.FindAsync(id);
        if (account is null) return NotFound();

        if (account.Id == CurrentUserId && req.IsActive == false)
            return BadRequest(new { message = "Kendi yönetici hesabınızı pasifleştiremezsiniz." });

        if (!string.IsNullOrWhiteSpace(req.DisplayName))
            account.DisplayName = InputValidator.SanitizeText(req.DisplayName, 120);

        if (!string.IsNullOrWhiteSpace(req.Role))
        {
            var newRole = InputValidator.NormalizeAdminRole(req.Role);
            if (account.Id == CurrentUserId && newRole != "SuperAdmin")
                return BadRequest(new { message = "Kendi SuperAdmin yetkinizi kaldıramazsınız." });
            account.Role = newRole;
            account.TokenVersion += 1;
        }

        if (req.IsActive.HasValue)
        {
            account.IsActive = req.IsActive.Value;
            if (!req.IsActive.Value) account.TokenVersion += 1;
        }

        if (!string.IsNullOrWhiteSpace(req.NewPassword))
        {
            var (ok, err) = InputValidator.ValidatePassword(req.NewPassword, minLength: 10);
            if (!ok) return BadRequest(new { message = err });
            account.PasswordHash = _auth.HashPassword(req.NewPassword);
            account.TokenVersion += 1;
        }

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "AdminUpdated",
            $"Yönetici hesabı güncellendi: {account.Username} ({account.Role}, Aktif: {account.IsActive})",
            "AdminAccount", account.Id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return Ok(new { message = "Yönetici hesabı güncellendi." });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpDelete("admins/{id:guid}")]
    public async Task<IActionResult> DeleteAdminAccount(Guid id)
    {
        if (id == CurrentUserId)
            return BadRequest(new { message = "Kendi yönetici hesabınızı silemezsiniz." });

        var account = await _db.AdminAccounts.FindAsync(id);
        if (account is null) return NotFound();

        var username = account.Username;
        var tokens = await _db.RefreshTokens.Where(r => r.SubjectType == "Admin" && r.SubjectId == id).ToListAsync();
        _db.RefreshTokens.RemoveRange(tokens);
        _db.AdminAccounts.Remove(account);

        _audit.Record(_db, CurrentActorName, CurrentAdminRole, "AdminDeleted",
            $"Yönetici hesabı silindi: {username}", "AdminAccount", id.ToString(), ClientIpAddress);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    // ==================== AUDIT LOGS & SYSTEM ====================

    [Authorize(Roles = "Admin")]
    [HttpGet("audit-logs")]
    public async Task<ActionResult<object>> GetAuditLogs(
        [FromQuery] string? q,
        [FromQuery] string? action,
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 30)
    {
        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 10, 100);

        var query = _db.AuditLogs.AsNoTracking().AsQueryable();
        if (!string.IsNullOrWhiteSpace(q))
        {
            var term = q.Trim().ToLower();
            query = query.Where(a => a.ActorUsername.ToLower().Contains(term)
                                     || a.Summary.ToLower().Contains(term)
                                     || a.Action.ToLower().Contains(term));
        }
        if (!string.IsNullOrWhiteSpace(action))
            query = query.Where(a => a.Action == action);

        var totalCount = await query.CountAsync();
        var items = await query
            .OrderByDescending(a => a.CreatedAtUtc)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ToListAsync();

        return Ok(new
        {
            totalCount,
            page,
            pageSize,
            totalPages = (int)Math.Ceiling(totalCount / (double)pageSize),
            items
        });
    }

    [Authorize(Roles = "Admin")]
    [HttpGet("system/health")]
    public async Task<ActionResult<object>> GetSystemHealth()
    {
        var sw = Stopwatch.StartNew();
        var dbReachable = await _db.Database.CanConnectAsync();
        sw.Stop();

        var proc = Process.GetCurrentProcess();
        return Ok(new
        {
            status = dbReachable ? "Healthy" : "Degraded",
            database = new
            {
                reachable = dbReachable,
                latencyMs = sw.ElapsedMilliseconds,
                provider = _db.Database.ProviderName
            },
            counts = new
            {
                users = await _db.Users.CountAsync(),
                tasks = await _db.HabitTasks.CountAsync(),
                completions = await _db.TaskCompletions.CountAsync(),
                proposals = await _db.AiProgramProposals.CountAsync(),
                notifications = await _db.AppNotifications.CountAsync(),
                admins = await _db.AdminAccounts.CountAsync(),
                auditLogs = await _db.AuditLogs.CountAsync(),
                activeRefreshTokens = await _db.RefreshTokens.CountAsync(r => r.RevokedAtUtc == null && r.ExpiresAtUtc > DateTime.UtcNow)
            },
            runtime = new
            {
                dotnetVersion = Environment.Version.ToString(),
                workingSetMb = Math.Round(proc.WorkingSet64 / (1024.0 * 1024.0), 1),
                uptimeSeconds = Math.Round((DateTime.UtcNow - proc.StartTime.ToUniversalTime()).TotalSeconds),
                serverTimeUtc = DateTime.UtcNow
            }
        });
    }

    private async Task<string> GetSettingAsync(string key, string fallback)
    {
        var item = await _db.SystemSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == key);
        return item is not null && !item.IsSecret ? item.Value : fallback;
    }

    private async Task SetSettingAsync(string key, string value, bool isSecret)
    {
        var existing = await _db.SystemSettings.FindAsync(key);
        if (existing is null)
        {
            _db.SystemSettings.Add(new SystemSetting { Key = key, Value = value, IsSecret = isSecret, UpdatedAt = DateTime.UtcNow });
        }
        else
        {
            existing.Value = value;
            existing.IsSecret = isSecret;
            existing.UpdatedAt = DateTime.UtcNow;
        }
    }
}
