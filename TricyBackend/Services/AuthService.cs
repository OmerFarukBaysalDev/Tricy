using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.IdentityModel.Tokens;
using TricyBackend.Models;

namespace TricyBackend.Services;

public class AuthService
{
    private const int Pbkdf2Iterations = 150_000;
    private const int LegacyIterations = 100_000;

    private readonly IConfiguration _config;
    private readonly IDataProtector _secretProtector;

    public AuthService(IConfiguration config, IDataProtectionProvider dataProtectionProvider)
    {
        _config = config;
        _secretProtector = dataProtectionProvider.CreateProtector("Tricy.SystemSettings.Secrets.v1");
    }

    public string HashPassword(string password)
    {
        var salt = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, Pbkdf2Iterations, HashAlgorithmName.SHA256, 32);
        return $"v2.{Pbkdf2Iterations}.{Convert.ToBase64String(salt)}.{Convert.ToBase64String(hash)}";
    }

    public bool VerifyPassword(string password, string storedHash)
    {
        if (string.IsNullOrWhiteSpace(password) || string.IsNullOrWhiteSpace(storedHash))
            return false;

        try
        {
            var parts = storedHash.Split('.');
            if (parts.Length == 4 && parts[0] == "v2" && int.TryParse(parts[1], out var iterations))
            {
                var salt = Convert.FromBase64String(parts[2]);
                var expected = Convert.FromBase64String(parts[3]);
                var actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, iterations, HashAlgorithmName.SHA256, 32);
                return CryptographicOperations.FixedTimeEquals(expected, actual);
            }

            // Backward compatibility for legacy v1 hashes ("salt.hash" with 100k iterations)
            if (parts.Length == 2)
            {
                var salt = Convert.FromBase64String(parts[0]);
                var expected = Convert.FromBase64String(parts[1]);
                var actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, LegacyIterations, HashAlgorithmName.SHA256, 32);
                return CryptographicOperations.FixedTimeEquals(expected, actual);
            }
        }
        catch
        {
            return false;
        }

        return false;
    }

    public bool NeedsRehash(string storedHash) => !storedHash.StartsWith("v2.", StringComparison.Ordinal);

    public (string Token, DateTime ExpiresAtUtc) GenerateUserToken(User user)
    {
        var key = GetJwtKey();
        var issuer = _config["Jwt:Issuer"] ?? "TricyBackend";
        var audience = _config["Jwt:Audience"] ?? "TricyMobil";
        var expireMinutes = int.TryParse(_config["Jwt:AccessExpireMinutes"], out var m) ? Math.Clamp(m, 15, 1440) : 120;
        var expiresAt = DateTime.UtcNow.AddMinutes(expireMinutes);

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N")),
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.Email, user.Email),
            new Claim(ClaimTypes.Name, user.Name),
            new Claim(ClaimTypes.Role, "User"),
            new Claim("token_type", "user"),
            new Claim("ver", user.TokenVersion.ToString())
        };

        return (WriteJwt(key, issuer, audience, claims, expiresAt), expiresAt);
    }

    public (string Token, DateTime ExpiresAtUtc) GenerateAdminToken(AdminAccount admin)
    {
        var key = GetJwtKey();
        var issuer = _config["Jwt:Issuer"] ?? "TricyBackend";
        var audience = _config["Jwt:Audience"] ?? "TricyMobil";
        var expireMinutes = int.TryParse(_config["Jwt:AdminAccessExpireMinutes"], out var m) ? Math.Clamp(m, 10, 240) : 30;
        var expiresAt = DateTime.UtcNow.AddMinutes(expireMinutes);

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, admin.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N")),
            new Claim(ClaimTypes.NameIdentifier, admin.Id.ToString()),
            new Claim(ClaimTypes.Name, admin.Username),
            new Claim("display_name", admin.DisplayName),
            new Claim(ClaimTypes.Role, "Admin"),
            new Claim(ClaimTypes.Role, admin.Role),
            new Claim("admin_role", admin.Role),
            new Claim("token_type", "admin"),
            new Claim("ver", admin.TokenVersion.ToString())
        };

        return (WriteJwt(key, issuer, audience, claims, expiresAt), expiresAt);
    }

    public (string RawToken, string TokenHash) CreateRefreshTokenPair()
    {
        var bytes = RandomNumberGenerator.GetBytes(48);
        var raw = Convert.ToBase64String(bytes)
            .Replace('+', '-')
            .Replace('/', '_')
            .TrimEnd('=');
        return (raw, HashToken(raw));
    }

    public string HashToken(string rawToken)
    {
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(rawToken));
        return Convert.ToHexString(hash);
    }

    public string ProtectSecret(string plainText) => _secretProtector.Protect(plainText);

    public string? UnprotectSecret(string protectedText)
    {
        try
        {
            return _secretProtector.Unprotect(protectedText);
        }
        catch
        {
            return null;
        }
    }

    public string GetJwtKey() =>
        _config["Jwt:Key"] ?? "TricySuperSecretJwtKey_ChangeInProduction_2026_Min32Chars!";

    private static string WriteJwt(string key, string issuer, string audience, IEnumerable<Claim> claims, DateTime expiresAt)
    {
        var creds = new SigningCredentials(
            new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)),
            SecurityAlgorithms.HmacSha256);

        var token = new JwtSecurityToken(
            issuer: issuer,
            audience: audience,
            claims: claims,
            notBefore: DateTime.UtcNow.AddSeconds(-5),
            expires: expiresAt,
            signingCredentials: creds);

        return new JwtSecurityTokenHandler().WriteToken(token);
    }
}
