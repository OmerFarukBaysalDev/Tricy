using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Models;
using TricyBackend.Services;

namespace TricyBackend.Controllers;

[ApiController]
[Route("api/auth")]
public class AuthController : ApiControllerBase
{
    private readonly AppDbContext _db;
    private readonly AuthService _auth;
    private readonly EvolutionService _evolution;

    public AuthController(AppDbContext db, AuthService auth, EvolutionService evolution)
    {
        _db = db;
        _auth = auth;
        _evolution = evolution;
    }

    [HttpPost("register")]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Register(RegisterRequest req)
    {
        var name = InputValidator.SanitizeText(req.Name, 100);
        var email = (req.Email ?? string.Empty).Trim().ToLowerInvariant();

        if (string.IsNullOrWhiteSpace(name) || name.Length < 2)
            return BadRequest(new { message = "Ad en az 2 karakter olmalıdır." });

        if (!InputValidator.IsValidEmail(email))
            return BadRequest(new { message = "Geçerli bir e-posta adresi girin." });

        var (passOk, passErr) = InputValidator.ValidatePassword(req.Password, minLength: 8);
        if (!passOk)
            return BadRequest(new { message = passErr });

        var exists = await _db.Users.AnyAsync(u => u.Email == email);
        if (exists)
            return Conflict(new { message = "Bu e-posta adresi zaten kayıtlı." });

        var user = new User
        {
            Name = name,
            Email = email,
            PasswordHash = _auth.HashPassword(req.Password),
            TimeZoneId = InputValidator.NormalizeTimeZone(req.TimeZoneId),
            OnboardingCompleted = false,
            LastActiveAt = DateTime.UtcNow,
            UpdatedAt = DateTime.UtcNow
        };

        _db.Users.Add(user);

        _db.ChatMessages.Add(new ChatMessage
        {
            UserId = user.Id,
            Role = "assistant",
            Content = $"Hoş geldin {user.Name}. Profil kurulumunu tamamladıktan sonra seninle hem birebir sohbet edebilir hem de günlük veya haftalık kişisel programını saatlik olarak oluşturabilirim."
        });

        var (accessToken, expiresAt) = _auth.GenerateUserToken(user);
        var (rawRefresh, refreshHash) = _auth.CreateRefreshTokenPair();

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "User",
            SubjectId = user.Id,
            TokenHash = refreshHash,
            ExpiresAtUtc = DateTime.UtcNow.AddDays(30),
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        await _db.SaveChangesAsync();
        return Ok(new AuthResponse(accessToken, rawRefresh, expiresAt, _evolution.ToProfileDto(user)));
    }

    [HttpPost("login")]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Login(LoginRequest req)
    {
        var email = (req.Email ?? string.Empty).Trim().ToLowerInvariant();
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrEmpty(req.Password))
            return BadRequest(new { message = "E-posta ve şifre zorunludur." });

        var user = await _db.Users.FirstOrDefaultAsync(u => u.Email == email);
        if (user is null || !_auth.VerifyPassword(req.Password, user.PasswordHash))
            return Unauthorized(new { message = "E-posta veya şifre hatalı." });

        if (user.IsSuspended)
        {
            var reason = string.IsNullOrWhiteSpace(user.SuspendedReason)
                ? "Hesabınız yönetici tarafından askıya alındı."
                : $"Hesabınız askıya alındı: {user.SuspendedReason}";
            return StatusCode(StatusCodes.Status403Forbidden, new { message = reason });
        }

        // Upgrade legacy password hash transparently
        if (_auth.NeedsRehash(user.PasswordHash))
            user.PasswordHash = _auth.HashPassword(req.Password);

        user.LastActiveAt = DateTime.UtcNow;

        var (accessToken, expiresAt) = _auth.GenerateUserToken(user);
        var (rawRefresh, refreshHash) = _auth.CreateRefreshTokenPair();

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "User",
            SubjectId = user.Id,
            TokenHash = refreshHash,
            ExpiresAtUtc = DateTime.UtcNow.AddDays(30),
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        await _db.SaveChangesAsync();
        return Ok(new AuthResponse(accessToken, rawRefresh, expiresAt, _evolution.ToProfileDto(user)));
    }

    [HttpPost("refresh")]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Refresh(RefreshTokenRequest req)
    {
        if (string.IsNullOrWhiteSpace(req.RefreshToken))
            return BadRequest(new { message = "Yenileme anahtarı eksik." });

        var hash = _auth.HashToken(req.RefreshToken.Trim());
        var existing = await _db.RefreshTokens
            .FirstOrDefaultAsync(r => r.TokenHash == hash && r.SubjectType == "User");

        if (existing is null || !existing.IsActive)
            return Unauthorized(new { message = "Oturum süresi doldu, lütfen yeniden giriş yapın." });

        var user = await _db.Users.FindAsync(existing.SubjectId);
        if (user is null || user.IsSuspended)
            return Unauthorized(new { message = "Hesap erişimi aktif değil." });

        // Rotate refresh token
        var (newRaw, newHash) = _auth.CreateRefreshTokenPair();
        existing.RevokedAtUtc = DateTime.UtcNow;
        existing.ReplacedByTokenHash = newHash;

        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "User",
            SubjectId = user.Id,
            TokenHash = newHash,
            ExpiresAtUtc = DateTime.UtcNow.AddDays(30),
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        user.LastActiveAt = DateTime.UtcNow;
        var (accessToken, expiresAt) = _auth.GenerateUserToken(user);
        await _db.SaveChangesAsync();

        return Ok(new AuthResponse(accessToken, newRaw, expiresAt, _evolution.ToProfileDto(user)));
    }

    [Authorize(Roles = "User")]
    [HttpPost("logout")]
    public async Task<IActionResult> Logout([FromBody] RefreshTokenRequest? req)
    {
        if (!string.IsNullOrWhiteSpace(req?.RefreshToken))
        {
            var hash = _auth.HashToken(req.RefreshToken.Trim());
            var tokenRow = await _db.RefreshTokens
                .FirstOrDefaultAsync(r => r.TokenHash == hash && r.SubjectId == CurrentUserId && r.SubjectType == "User");
            if (tokenRow is not null && tokenRow.RevokedAtUtc is null)
            {
                tokenRow.RevokedAtUtc = DateTime.UtcNow;
                await _db.SaveChangesAsync();
            }
        }
        return NoContent();
    }

    [Authorize(Roles = "User")]
    [HttpPost("change-password")]
    public async Task<ActionResult<object>> ChangePassword(ChangePasswordRequest req)
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        if (!_auth.VerifyPassword(req.CurrentPassword, user.PasswordHash))
            return BadRequest(new { message = "Mevcut şifreniz hatalı." });

        var (ok, err) = InputValidator.ValidatePassword(req.NewPassword, minLength: 8);
        if (!ok) return BadRequest(new { message = err });

        user.PasswordHash = _auth.HashPassword(req.NewPassword);
        user.TokenVersion += 1;
        user.UpdatedAt = DateTime.UtcNow;

        // Revoke all previous refresh tokens
        var activeTokens = await _db.RefreshTokens
            .Where(r => r.SubjectType == "User" && r.SubjectId == user.Id && r.RevokedAtUtc == null)
            .ToListAsync();
        foreach (var t in activeTokens) t.RevokedAtUtc = DateTime.UtcNow;

        var (accessToken, expiresAt) = _auth.GenerateUserToken(user);
        var (rawRefresh, refreshHash) = _auth.CreateRefreshTokenPair();
        _db.RefreshTokens.Add(new RefreshToken
        {
            SubjectType = "User",
            SubjectId = user.Id,
            TokenHash = refreshHash,
            ExpiresAtUtc = DateTime.UtcNow.AddDays(30),
            IpAddress = ClientIpAddress,
            UserAgent = ClientUserAgent
        });

        await _db.SaveChangesAsync();
        return Ok(new
        {
            message = "Şifreniz güncellendi ve diğer cihazlardaki oturumlar kapatıldı.",
            token = accessToken,
            refreshToken = rawRefresh,
            expiresAtUtc = expiresAt
        });
    }
}
