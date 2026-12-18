using Microsoft.EntityFrameworkCore;
using TricyBackend.Models;

namespace TricyBackend.Data;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }

    public DbSet<User> Users => Set<User>();
    public DbSet<HabitTask> HabitTasks => Set<HabitTask>();
    public DbSet<TaskCompletion> TaskCompletions => Set<TaskCompletion>();
    public DbSet<AiProgramProposal> AiProgramProposals => Set<AiProgramProposal>();
    public DbSet<ChatMessage> ChatMessages => Set<ChatMessage>();
    public DbSet<AppNotification> AppNotifications => Set<AppNotification>();
    public DbSet<SystemSetting> SystemSettings => Set<SystemSetting>();
    public DbSet<AdminAccount> AdminAccounts => Set<AdminAccount>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<AuditLog> AuditLogs => Set<AuditLog>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<User>()
            .HasIndex(u => u.Email)
            .IsUnique();

        modelBuilder.Entity<AdminAccount>()
            .HasIndex(a => a.Username)
            .IsUnique();

        modelBuilder.Entity<RefreshToken>()
            .HasIndex(r => r.TokenHash)
            .IsUnique();

        modelBuilder.Entity<RefreshToken>()
            .HasIndex(r => new { r.SubjectType, r.SubjectId });

        modelBuilder.Entity<AuditLog>()
            .HasIndex(a => a.CreatedAtUtc);

        modelBuilder.Entity<TaskCompletion>()
            .HasIndex(tc => new { tc.UserId, tc.HabitTaskId, tc.CompletedDate })
            .IsUnique();

        modelBuilder.Entity<HabitTask>()
            .HasOne(t => t.User)
            .WithMany(u => u.Tasks)
            .HasForeignKey(t => t.UserId)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<TaskCompletion>()
            .HasOne(c => c.User)
            .WithMany(u => u.Completions)
            .HasForeignKey(c => c.UserId)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<TaskCompletion>()
            .HasOne(c => c.HabitTask)
            .WithMany()
            .HasForeignKey(c => c.HabitTaskId)
            .OnDelete(DeleteBehavior.NoAction);
    }
}
