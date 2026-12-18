using Microsoft.EntityFrameworkCore;
using TricyBackend.Models;
using TricyBackend.Services;

namespace TricyBackend.Data;

public static class DatabaseInitializer
{
    public static void Initialize(AppDbContext db, AuthService auth, IConfiguration config, ILogger logger)
    {
        db.Database.EnsureCreated();

        // Idempotent SQL Server schema upgrades for existing databases
        if (db.Database.IsSqlServer())
        {
            var statements = new[]
            {
                """
                IF OBJECT_ID('SystemSettings', 'U') IS NULL
                BEGIN
                    CREATE TABLE [SystemSettings] (
                        [Key] nvarchar(100) NOT NULL PRIMARY KEY,
                        [Value] nvarchar(max) NOT NULL,
                        [IsSecret] bit NOT NULL DEFAULT 0,
                        [UpdatedAt] datetime2 NOT NULL
                    );
                END
                """,
                "IF COL_LENGTH('SystemSettings', 'IsSecret') IS NULL ALTER TABLE [SystemSettings] ADD [IsSecret] bit NOT NULL DEFAULT 0;",

                "IF COL_LENGTH('Users', 'Totem') IS NULL ALTER TABLE [Users] ADD [Totem] nvarchar(20) NOT NULL DEFAULT 'gorilla';",
                "IF COL_LENGTH('Users', 'TimeZoneId') IS NULL ALTER TABLE [Users] ADD [TimeZoneId] nvarchar(64) NOT NULL DEFAULT 'Europe/Istanbul';",
                "IF COL_LENGTH('Users', 'DefaultReminderMode') IS NULL ALTER TABLE [Users] ADD [DefaultReminderMode] nvarchar(20) NOT NULL DEFAULT 'escalate';",
                "IF COL_LENGTH('Users', 'EscalationMinutes') IS NULL ALTER TABLE [Users] ADD [EscalationMinutes] int NOT NULL DEFAULT 10;",
                "IF COL_LENGTH('Users', 'LongestStreak') IS NULL ALTER TABLE [Users] ADD [LongestStreak] int NOT NULL DEFAULT 0;",
                "IF COL_LENGTH('Users', 'IsSuspended') IS NULL ALTER TABLE [Users] ADD [IsSuspended] bit NOT NULL DEFAULT 0;",
                "IF COL_LENGTH('Users', 'SuspendedReason') IS NULL ALTER TABLE [Users] ADD [SuspendedReason] nvarchar(300) NULL;",
                "IF COL_LENGTH('Users', 'TokenVersion') IS NULL ALTER TABLE [Users] ADD [TokenVersion] int NOT NULL DEFAULT 1;",
                "IF COL_LENGTH('Users', 'LastActiveAt') IS NULL ALTER TABLE [Users] ADD [LastActiveAt] datetime2 NULL;",
                "IF COL_LENGTH('Users', 'UpdatedAt') IS NULL ALTER TABLE [Users] ADD [UpdatedAt] datetime2 NOT NULL DEFAULT GETUTCDATE();",

                "IF COL_LENGTH('HabitTasks', 'ReminderMode') IS NULL ALTER TABLE [HabitTasks] ADD [ReminderMode] nvarchar(20) NOT NULL DEFAULT 'escalate';",
                "IF COL_LENGTH('HabitTasks', 'Calories') IS NULL ALTER TABLE [HabitTasks] ADD [Calories] int NULL;",
                "IF COL_LENGTH('HabitTasks', 'ProteinGrams') IS NULL ALTER TABLE [HabitTasks] ADD [ProteinGrams] int NULL;",
                "IF COL_LENGTH('HabitTasks', 'RecipeDetails') IS NULL ALTER TABLE [HabitTasks] ADD [RecipeDetails] nvarchar(1200) NULL;",
                "IF COL_LENGTH('HabitTasks', 'SortOrder') IS NULL ALTER TABLE [HabitTasks] ADD [SortOrder] int NOT NULL DEFAULT 0;",
                "IF COL_LENGTH('HabitTasks', 'UpdatedAt') IS NULL ALTER TABLE [HabitTasks] ADD [UpdatedAt] datetime2 NOT NULL DEFAULT GETUTCDATE();",

                """
                IF OBJECT_ID('AdminAccounts', 'U') IS NULL
                BEGIN
                    CREATE TABLE [AdminAccounts] (
                        [Id] uniqueidentifier NOT NULL PRIMARY KEY,
                        [Username] nvarchar(80) NOT NULL,
                        [DisplayName] nvarchar(120) NOT NULL,
                        [PasswordHash] nvarchar(max) NOT NULL,
                        [Role] nvarchar(30) NOT NULL,
                        [IsActive] bit NOT NULL DEFAULT 1,
                        [MustChangePassword] bit NOT NULL DEFAULT 0,
                        [FailedLoginAttempts] int NOT NULL DEFAULT 0,
                        [LockoutUntilUtc] datetime2 NULL,
                        [TokenVersion] int NOT NULL DEFAULT 1,
                        [LastLoginAtUtc] datetime2 NULL,
                        [CreatedAtUtc] datetime2 NOT NULL
                    );
                    CREATE UNIQUE INDEX [IX_AdminAccounts_Username] ON [AdminAccounts] ([Username]);
                END
                """,
                """
                IF OBJECT_ID('RefreshTokens', 'U') IS NULL
                BEGIN
                    CREATE TABLE [RefreshTokens] (
                        [Id] uniqueidentifier NOT NULL PRIMARY KEY,
                        [SubjectType] nvarchar(16) NOT NULL,
                        [SubjectId] uniqueidentifier NOT NULL,
                        [TokenHash] nvarchar(128) NOT NULL,
                        [CreatedAtUtc] datetime2 NOT NULL,
                        [ExpiresAtUtc] datetime2 NOT NULL,
                        [RevokedAtUtc] datetime2 NULL,
                        [ReplacedByTokenHash] nvarchar(128) NULL,
                        [IpAddress] nvarchar(64) NULL,
                        [UserAgent] nvarchar(250) NULL
                    );
                    CREATE UNIQUE INDEX [IX_RefreshTokens_TokenHash] ON [RefreshTokens] ([TokenHash]);
                    CREATE INDEX [IX_RefreshTokens_SubjectType_SubjectId] ON [RefreshTokens] ([SubjectType], [SubjectId]);
                END
                """,
                """
                IF OBJECT_ID('AuditLogs', 'U') IS NULL
                BEGIN
                    CREATE TABLE [AuditLogs] (
                        [Id] uniqueidentifier NOT NULL PRIMARY KEY,
                        [ActorUsername] nvarchar(80) NOT NULL,
                        [ActorRole] nvarchar(30) NOT NULL,
                        [Action] nvarchar(64) NOT NULL,
                        [TargetType] nvarchar(40) NULL,
                        [TargetId] nvarchar(80) NULL,
                        [Summary] nvarchar(500) NOT NULL,
                        [IpAddress] nvarchar(64) NULL,
                        [CreatedAtUtc] datetime2 NOT NULL
                    );
                    CREATE INDEX [IX_AuditLogs_CreatedAtUtc] ON [AuditLogs] ([CreatedAtUtc]);
                END
                """,
                // Sync existing users' Totem from Gender if still default
                "UPDATE [Users] SET [Totem] = 'flamingo' WHERE LOWER([Gender]) = 'k' AND [Totem] = 'gorilla';",
                "UPDATE [Users] SET [LongestStreak] = [CurrentStreak] WHERE [LongestStreak] < [CurrentStreak];"
            };

            foreach (var sql in statements)
            {
                db.Database.ExecuteSqlRaw(sql);
            }
        }

        // Seed initial SuperAdmin account securely (PBKDF2 hashed) if table is empty
        if (!db.AdminAccounts.Any())
        {
            var initialUser = (config["AdminSettings:Username"] ?? "admin").Trim().ToLowerInvariant();
            var initialPass = config["AdminSettings:Password"] ?? "TricyAdmin2026!";

            db.AdminAccounts.Add(new AdminAccount
            {
                Username = initialUser,
                DisplayName = "Sistem Yöneticisi",
                PasswordHash = auth.HashPassword(initialPass),
                Role = "SuperAdmin",
                IsActive = true,
                MustChangePassword = false
            });
            db.SaveChanges();
            logger.LogInformation("Initial SuperAdmin account '{Username}' seeded securely.", initialUser);
        }
    }
}
