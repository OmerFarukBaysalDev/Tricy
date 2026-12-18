using System.Security.Claims;
using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using TricyBackend.Data;
using TricyBackend.Middleware;
using TricyBackend.Services;

var builder = WebApplication.CreateBuilder(args);

// Database (SQL Server primary)
builder.Services.AddDbContext<AppDbContext>(opt =>
    opt.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")
        ?? "Server=.;Database=Tricy;Trusted_Connection=True;TrustServerCertificate=True;"));

// Data Protection for encrypting sensitive settings (e.g. AI API key)
builder.Services.AddDataProtection();

// Domain & Security Services
builder.Services.AddSingleton<AuthService>();
builder.Services.AddSingleton<EvolutionService>();
builder.Services.AddScoped<HabitProgressService>();
builder.Services.AddScoped<AuditService>();
builder.Services.AddHttpClient<AiCoachService>(client =>
{
    client.Timeout = TimeSpan.FromSeconds(65);
});

// JWT Authentication with live TokenVersion & Suspension enforcement
var jwtKey = builder.Configuration["Jwt:Key"] ?? "TricySuperSecretJwtKey_ChangeInProduction_2026_Min32Chars!";
var jwtIssuer = builder.Configuration["Jwt:Issuer"] ?? "TricyBackend";
var jwtAudience = builder.Configuration["Jwt:Audience"] ?? "TricyMobil";

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ClockSkew = TimeSpan.FromSeconds(30),
            ValidIssuer = jwtIssuer,
            ValidAudience = jwtAudience,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey))
        };

        options.Events = new JwtBearerEvents
        {
            OnTokenValidated = async ctx =>
            {
                var tokenType = ctx.Principal?.FindFirstValue("token_type");
                var subRaw = ctx.Principal?.FindFirstValue(ClaimTypes.NameIdentifier)
                             ?? ctx.Principal?.FindFirstValue("sub");
                var verRaw = ctx.Principal?.FindFirstValue("ver");

                if (!Guid.TryParse(subRaw, out var subjectId) || !int.TryParse(verRaw, out var tokenVer))
                {
                    ctx.Fail("Geçersiz oturum belirteci.");
                    return;
                }

                var db = ctx.HttpContext.RequestServices.GetRequiredService<AppDbContext>();
                if (tokenType == "admin")
                {
                    var admin = await db.AdminAccounts.AsNoTracking()
                        .Where(a => a.Id == subjectId)
                        .Select(a => new { a.IsActive, a.TokenVersion })
                        .FirstOrDefaultAsync();
                    if (admin is null || !admin.IsActive || admin.TokenVersion != tokenVer)
                        ctx.Fail("Yönetici oturumu sonlandırıldı.");
                }
                else if (tokenType == "user")
                {
                    var user = await db.Users.AsNoTracking()
                        .Where(u => u.Id == subjectId)
                        .Select(u => new { u.IsSuspended, u.TokenVersion })
                        .FirstOrDefaultAsync();
                    if (user is null || user.IsSuspended || user.TokenVersion != tokenVer)
                        ctx.Fail("Kullanıcı oturumu geçersiz veya hesap askıya alındı.");
                }
                else
                {
                    ctx.Fail("Bilinmeyen oturum türü.");
                }
            }
        };
    });

builder.Services.AddAuthorization();

// Rate Limiting (built-in .NET 8)
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.OnRejected = async (context, token) =>
    {
        context.HttpContext.Response.ContentType = "application/json; charset=utf-8";
        await context.HttpContext.Response.WriteAsync(
            "{\"message\":\"Çok fazla istek gönderildi. Lütfen kısa bir süre sonra tekrar deneyin.\"}", token);
    };

    static string PartitionByIp(HttpContext ctx) =>
        ctx.Request.Headers["X-Forwarded-For"].FirstOrDefault()?.Split(',')[0].Trim()
        ?? ctx.Connection.RemoteIpAddress?.ToString()
        ?? "global";

    options.AddPolicy("auth", ctx => RateLimitPartition.GetFixedWindowLimiter(
        PartitionByIp(ctx),
        _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 15,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        }));

    options.AddPolicy("admin-login", ctx => RateLimitPartition.GetFixedWindowLimiter(
        PartitionByIp(ctx),
        _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 8,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        }));

    options.AddPolicy("ai", ctx => RateLimitPartition.GetFixedWindowLimiter(
        ctx.User.FindFirstValue(ClaimTypes.NameIdentifier) ?? PartitionByIp(ctx),
        _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 12,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        }));
});

// CORS (configurable allowed origins, credentials-aware)
var allowedOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>();
builder.Services.AddCors(opt =>
{
    opt.AddDefaultPolicy(policy =>
    {
        if (allowedOrigins is { Length: > 0 })
        {
            policy.WithOrigins(allowedOrigins)
                  .AllowAnyHeader()
                  .AllowAnyMethod()
                  .AllowCredentials();
        }
        else
        {
            policy.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod();
        }
    });
});

builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo { Title = "Tricy API", Version = "v2" });
    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Name = "Authorization",
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT",
        In = ParameterLocation.Header,
        Description = "JWT token girin: Bearer {token}"
    });
    c.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme
            {
                Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "Bearer" }
            },
            Array.Empty<string>()
        }
    });
});

var app = builder.Build();

// Initialize DB & apply idempotent schema upgrades + seed SuperAdmin
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    var auth = scope.ServiceProvider.GetRequiredService<AuthService>();
    var logger = scope.ServiceProvider.GetRequiredService<ILogger<Program>>();
    DatabaseInitializer.Initialize(db, auth, app.Configuration, logger);
}

app.UseMiddleware<GlobalExceptionMiddleware>();
app.UseMiddleware<SecurityHeadersMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseDefaultFiles();
app.UseStaticFiles();

app.UseCors();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/", () => Results.Redirect("/admin/index.html"));
app.MapGet("/admin", () => Results.Redirect("/admin/index.html"));
app.MapGet("/api/health", () => Results.Ok(new
{
    status = "ok",
    service = "TricyBackend",
    version = "2.0.0",
    timeUtc = DateTime.UtcNow
}));
app.MapControllers();

app.Run();
