using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Models;
using TricyBackend.Services;

namespace TricyBackend.Controllers;

[ApiController]
[Authorize(Roles = "User")]
[Route("api/profile")]
public class ProfileController : ApiControllerBase
{
    private readonly AppDbContext _db;
    private readonly EvolutionService _evolution;

    public ProfileController(AppDbContext db, EvolutionService evolution)
    {
        _db = db;
        _evolution = evolution;
    }

    [HttpGet]
    public async Task<ActionResult<UserProfileDto>> GetProfile()
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        user.LastActiveAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();

        return Ok(_evolution.ToProfileDto(user));
    }

    [HttpPost("onboarding")]
    public async Task<ActionResult<UserProfileDto>> CompleteOnboarding(OnboardingRequest req)
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        user.Gender = InputValidator.NormalizeGender(req.Gender);
        user.Totem = InputValidator.NormalizeTotem(req.Totem, user.Gender);
        user.Age = Math.Clamp(req.Age, 12, 100);
        user.HeightCm = Math.Clamp(req.HeightCm, 100, 240);
        user.WeightKg = Math.Clamp(req.WeightKg, 30, 250);
        user.ActivityLevel = InputValidator.NormalizeActivityLevel(req.ActivityLevel);
        user.PrimaryGoal = string.IsNullOrWhiteSpace(req.PrimaryGoal)
            ? "Sağlıklı rutin oluşturmak"
            : InputValidator.SanitizeText(req.PrimaryGoal, 160);
        user.WakeUpTime = InputValidator.NormalizeTime(req.WakeUpTime, "07:30");
        user.SleepTime = InputValidator.NormalizeTime(req.SleepTime, "23:30");
        user.DailyAvailableMinutes = Math.Clamp(req.DailyAvailableMinutes, 10, 360);
        user.HealthNotes = InputValidator.SanitizeText(req.HealthNotes, 500);
        if (!string.IsNullOrWhiteSpace(req.TimeZoneId))
            user.TimeZoneId = InputValidator.NormalizeTimeZone(req.TimeZoneId);
        if (!string.IsNullOrWhiteSpace(req.DefaultReminderMode))
            user.DefaultReminderMode = InputValidator.NormalizeReminderMode(req.DefaultReminderMode);
        if (req.EscalationMinutes.HasValue)
            user.EscalationMinutes = Math.Clamp(req.EscalationMinutes.Value, 1, 60);

        user.OnboardingCompleted = true;
        user.LastActiveAt = DateTime.UtcNow;
        user.UpdatedAt = DateTime.UtcNow;

        var hasTasks = await _db.HabitTasks.AnyAsync(t => t.UserId == user.Id && t.IsActive);
        if (!hasTasks)
        {
            var water = Math.Round(user.WeightKg * 0.033, 1);
            _db.HabitTasks.AddRange(
                new HabitTask
                {
                    UserId = user.Id,
                    Title = "Sabah su ve günlük planlama",
                    Description = "Uyanınca 1 büyük bardak su iç ve günün 3 önceliğini belirle.",
                    Category = "Sağlık",
                    ScheduledTime = user.WakeUpTime,
                    DaysOfWeek = "1,2,3,4,5,6,7",
                    XpReward = 25,
                    ReminderMode = user.DefaultReminderMode,
                    Source = "Manual",
                    SortOrder = 1
                },
                new HabitTask
                {
                    UserId = user.Id,
                    Title = $"{water:F1} litre su hedefi",
                    Description = "Gün içine dengeli yayarak hidrasyon hedefini tamamla.",
                    Category = "Su",
                    ScheduledTime = "13:30",
                    DaysOfWeek = "1,2,3,4,5,6,7",
                    XpReward = 25,
                    ReminderMode = user.DefaultReminderMode,
                    Source = "Manual",
                    SortOrder = 2
                },
                new HabitTask
                {
                    UserId = user.Id,
                    Title = "25 dk hareket ve yürüyüş",
                    Description = "Günlük temponu korumak için aktif hareket bloğunu tamamla.",
                    Category = "Spor",
                    ScheduledTime = "18:30",
                    DaysOfWeek = "1,2,3,4,5,6,7",
                    XpReward = 30,
                    ReminderMode = user.DefaultReminderMode,
                    Source = "Manual",
                    SortOrder = 3
                }
            );
        }

        await _db.SaveChangesAsync();
        return Ok(_evolution.ToProfileDto(user));
    }

    [HttpPut]
    public async Task<ActionResult<UserProfileDto>> UpdateProfile(UpdateProfileRequest req)
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        if (!string.IsNullOrWhiteSpace(req.Name))
        {
            var clean = InputValidator.SanitizeText(req.Name, 100);
            if (clean.Length < 2) return BadRequest(new { message = "Ad en az 2 karakter olmalıdır." });
            user.Name = clean;
        }
        if (!string.IsNullOrWhiteSpace(req.Gender))
        {
            user.Gender = InputValidator.NormalizeGender(req.Gender);
            if (string.IsNullOrWhiteSpace(req.Totem) && user.Totem is "gorilla" or "flamingo")
                user.Totem = user.Gender == "k" ? "flamingo" : "gorilla";
        }
        if (!string.IsNullOrWhiteSpace(req.Totem))
            user.Totem = InputValidator.NormalizeTotem(req.Totem, user.Gender);
        if (req.Age.HasValue) user.Age = Math.Clamp(req.Age.Value, 12, 100);
        if (req.HeightCm.HasValue) user.HeightCm = Math.Clamp(req.HeightCm.Value, 100, 240);
        if (req.WeightKg.HasValue) user.WeightKg = Math.Clamp(req.WeightKg.Value, 30, 250);
        if (!string.IsNullOrWhiteSpace(req.ActivityLevel))
            user.ActivityLevel = InputValidator.NormalizeActivityLevel(req.ActivityLevel);
        if (!string.IsNullOrWhiteSpace(req.PrimaryGoal))
            user.PrimaryGoal = InputValidator.SanitizeText(req.PrimaryGoal, 160);
        if (!string.IsNullOrWhiteSpace(req.WakeUpTime))
            user.WakeUpTime = InputValidator.NormalizeTime(req.WakeUpTime, user.WakeUpTime);
        if (!string.IsNullOrWhiteSpace(req.SleepTime))
            user.SleepTime = InputValidator.NormalizeTime(req.SleepTime, user.SleepTime);
        if (req.DailyAvailableMinutes.HasValue)
            user.DailyAvailableMinutes = Math.Clamp(req.DailyAvailableMinutes.Value, 10, 360);
        if (req.HealthNotes is not null)
            user.HealthNotes = InputValidator.SanitizeText(req.HealthNotes, 500);
        if (!string.IsNullOrWhiteSpace(req.TimeZoneId))
            user.TimeZoneId = InputValidator.NormalizeTimeZone(req.TimeZoneId);
        if (!string.IsNullOrWhiteSpace(req.DefaultReminderMode))
            user.DefaultReminderMode = InputValidator.NormalizeReminderMode(req.DefaultReminderMode);
        if (req.EscalationMinutes.HasValue)
            user.EscalationMinutes = Math.Clamp(req.EscalationMinutes.Value, 1, 60);

        user.LastActiveAt = DateTime.UtcNow;
        user.UpdatedAt = DateTime.UtcNow;

        await _db.SaveChangesAsync();
        return Ok(_evolution.ToProfileDto(user));
    }
}
