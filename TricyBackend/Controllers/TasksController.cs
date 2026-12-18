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
[Route("api/tasks")]
public class TasksController : ApiControllerBase
{
    private readonly AppDbContext _db;
    private readonly EvolutionService _evolution;
    private readonly HabitProgressService _progress;

    public TasksController(AppDbContext db, EvolutionService evolution, HabitProgressService progress)
    {
        _db = db;
        _evolution = evolution;
        _progress = progress;
    }

    [HttpGet]
    public async Task<ActionResult<List<HabitTaskDto>>> GetTasks()
    {
        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == CurrentUserId);
        if (user is null) return NotFound();

        var today = EvolutionService.GetTodayKey(user.TimeZoneId);
        var tasks = await _db.HabitTasks
            .AsNoTracking()
            .Where(t => t.UserId == CurrentUserId && t.IsActive)
            .OrderBy(t => t.ScheduledTime)
            .ThenBy(t => t.SortOrder)
            .ThenBy(t => t.CreatedAt)
            .ToListAsync();

        var completedIds = (await _db.TaskCompletions
            .AsNoTracking()
            .Where(c => c.UserId == CurrentUserId && c.CompletedDate == today)
            .Select(c => c.HabitTaskId)
            .ToListAsync()).ToHashSet();

        return Ok(tasks.Select(t => new HabitTaskDto(
            t.Id, t.Title, t.Description, t.Category, t.XpReward,
            t.ScheduledTime, t.DaysOfWeek, t.ReminderEnabled,
            InputValidator.NormalizeReminderMode(t.ReminderMode), t.Source,
            completedIds.Contains(t.Id),
            t.Calories, t.ProteinGrams, t.RecipeDetails
        )).ToList());
    }

    [HttpPost]
    public async Task<ActionResult<HabitTaskDto>> CreateTask(CreateTaskRequest req)
    {
        var title = InputValidator.SanitizeText(req.Title, 180);
        if (string.IsNullOrWhiteSpace(title))
            return BadRequest(new { message = "Görev başlığı boş olamaz." });

        var activeCount = await _db.HabitTasks.CountAsync(t => t.UserId == CurrentUserId && t.IsActive);
        if (activeCount >= 100)
            return BadRequest(new { message = "En fazla 100 aktif görev oluşturabilirsiniz." });

        var userDefaultMode = await _db.Users.AsNoTracking()
            .Where(u => u.Id == CurrentUserId)
            .Select(u => u.DefaultReminderMode)
            .FirstOrDefaultAsync() ?? "escalate";

        var task = new HabitTask
        {
            UserId = CurrentUserId,
            Title = title,
            Description = string.IsNullOrWhiteSpace(req.Description) ? null : InputValidator.SanitizeText(req.Description, 400),
            Category = InputValidator.NormalizeCategory(req.Category),
            XpReward = Math.Clamp(req.XpReward ?? 25, 5, 200),
            ScheduledTime = InputValidator.NormalizeTime(req.ScheduledTime, "09:00"),
            DaysOfWeek = InputValidator.NormalizeDays(req.DaysOfWeek, "1,2,3,4,5,6,7"),
            ReminderEnabled = req.ReminderEnabled ?? true,
            ReminderMode = InputValidator.NormalizeReminderMode(req.ReminderMode, userDefaultMode),
            Calories = req.Calories.HasValue && req.Calories.Value > 0 ? Math.Clamp(req.Calories.Value, 10, 5000) : null,
            ProteinGrams = req.ProteinGrams.HasValue && req.ProteinGrams.Value > 0 ? Math.Clamp(req.ProteinGrams.Value, 1, 300) : null,
            RecipeDetails = string.IsNullOrWhiteSpace(req.RecipeDetails) ? null : InputValidator.SanitizeText(req.RecipeDetails, 1200),
            Source = "Manual",
            SortOrder = activeCount + 1,
            UpdatedAt = DateTime.UtcNow
        };

        _db.HabitTasks.Add(task);
        await _db.SaveChangesAsync();

        return Ok(new HabitTaskDto(
            task.Id, task.Title, task.Description, task.Category, task.XpReward,
            task.ScheduledTime, task.DaysOfWeek, task.ReminderEnabled, task.ReminderMode, task.Source, false,
            task.Calories, task.ProteinGrams, task.RecipeDetails));
    }

    [HttpPut("{id:guid}")]
    public async Task<ActionResult<HabitTaskDto>> UpdateTask(Guid id, UpdateTaskRequest req)
    {
        var task = await _db.HabitTasks.FirstOrDefaultAsync(t => t.Id == id && t.UserId == CurrentUserId);
        if (task is null) return NotFound();

        if (!string.IsNullOrWhiteSpace(req.Title))
            task.Title = InputValidator.SanitizeText(req.Title, 180);
        if (req.Description is not null)
            task.Description = string.IsNullOrWhiteSpace(req.Description) ? null : InputValidator.SanitizeText(req.Description, 400);
        if (!string.IsNullOrWhiteSpace(req.Category))
            task.Category = InputValidator.NormalizeCategory(req.Category);
        if (req.XpReward.HasValue)
            task.XpReward = Math.Clamp(req.XpReward.Value, 5, 200);
        if (!string.IsNullOrWhiteSpace(req.ScheduledTime))
            task.ScheduledTime = InputValidator.NormalizeTime(req.ScheduledTime, task.ScheduledTime);
        if (!string.IsNullOrWhiteSpace(req.DaysOfWeek))
            task.DaysOfWeek = InputValidator.NormalizeDays(req.DaysOfWeek, task.DaysOfWeek);
        if (req.ReminderEnabled.HasValue)
            task.ReminderEnabled = req.ReminderEnabled.Value;
        if (!string.IsNullOrWhiteSpace(req.ReminderMode))
            task.ReminderMode = InputValidator.NormalizeReminderMode(req.ReminderMode, task.ReminderMode);
        if (req.IsActive.HasValue)
            task.IsActive = req.IsActive.Value;
        if (req.Calories.HasValue)
            task.Calories = req.Calories.Value > 0 ? Math.Clamp(req.Calories.Value, 10, 5000) : null;
        if (req.ProteinGrams.HasValue)
            task.ProteinGrams = req.ProteinGrams.Value > 0 ? Math.Clamp(req.ProteinGrams.Value, 1, 300) : null;
        if (req.RecipeDetails is not null)
            task.RecipeDetails = string.IsNullOrWhiteSpace(req.RecipeDetails) ? null : InputValidator.SanitizeText(req.RecipeDetails, 1200);

        task.UpdatedAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();

        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == CurrentUserId);
        var today = EvolutionService.GetTodayKey(user?.TimeZoneId);
        var done = await _db.TaskCompletions.AnyAsync(c => c.UserId == CurrentUserId && c.HabitTaskId == id && c.CompletedDate == today);

        return Ok(new HabitTaskDto(
            task.Id, task.Title, task.Description, task.Category, task.XpReward,
            task.ScheduledTime, task.DaysOfWeek, task.ReminderEnabled, task.ReminderMode, task.Source, done,
            task.Calories, task.ProteinGrams, task.RecipeDetails));
    }

    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> DeleteTask(Guid id)
    {
        var task = await _db.HabitTasks.FirstOrDefaultAsync(t => t.Id == id && t.UserId == CurrentUserId);
        if (task is null) return NotFound();

        task.IsActive = false;
        task.UpdatedAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("{id:guid}/toggle")]
    public async Task<ActionResult<ToggleTaskResponse>> ToggleTask(Guid id)
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        var task = await _db.HabitTasks.FirstOrDefaultAsync(t => t.Id == id && t.UserId == CurrentUserId && t.IsActive);
        if (task is null) return NotFound();

        var today = EvolutionService.GetTodayKey(user.TimeZoneId);
        var prevEvo = _evolution.Calculate(user);

        var existing = await _db.TaskCompletions.FirstOrDefaultAsync(
            c => c.UserId == CurrentUserId && c.HabitTaskId == id && c.CompletedDate == today);

        bool completedToday;
        int xpDelta;

        if (existing is not null)
        {
            _db.TaskCompletions.Remove(existing);
            user.TotalXp = Math.Max(0, user.TotalXp - existing.XpEarned);
            xpDelta = -existing.XpEarned;
            completedToday = false;
        }
        else
        {
            _db.TaskCompletions.Add(new TaskCompletion
            {
                UserId = CurrentUserId,
                HabitTaskId = task.Id,
                CompletedDate = today,
                XpEarned = task.XpReward
            });
            user.TotalXp += task.XpReward;
            xpDelta = task.XpReward;
            completedToday = true;
        }

        user.LastActiveAt = DateTime.UtcNow;
        user.UpdatedAt = DateTime.UtcNow;

        try
        {
            await _db.SaveChangesAsync();
        }
        catch (DbUpdateException)
        {
            // Concurrency guard against rapid double-tap on unique completion index
            return Conflict(new { message = "İşlem çakışması oluştu, lütfen tekrar deneyin." });
        }

        // Source-of-truth streak recomputation (never corrupts streak on un-toggle!)
        await _progress.RecalculateUserStreaksAsync(_db, user);

        var updatedEvo = _evolution.Calculate(user);
        var leveledUp = completedToday && updatedEvo.Level > prevEvo.Level;

        if (leveledUp)
        {
            _db.AppNotifications.Add(new AppNotification
            {
                UserId = user.Id,
                Title = $"Seviye {updatedEvo.Level} Açıldı",
                Body = $"{updatedEvo.StageName} {updatedEvo.AnimalType} formun yeni aşamaya ulaştı.",
                Type = "LevelUp"
            });
        }

        await _db.SaveChangesAsync();

        var motivation = completedToday
            ? HabitProgressService.BuildInstantMotivation(user, task, updatedEvo, leveledUp)
            : null;

        return Ok(new ToggleTaskResponse(
            CompletedToday: completedToday,
            XpDelta: xpDelta,
            LeveledUp: leveledUp,
            PreviousLevel: prevEvo.Level,
            Evolution: updatedEvo,
            MotivationMessage: motivation
        ));
    }

    /// <summary>Idempotent completion used by notification/alarm 'Yaptım' buttons so tapping twice never unchecks.</summary>
    [HttpPost("{id:guid}/complete")]
    public async Task<ActionResult<ToggleTaskResponse>> CompleteTask(Guid id)
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        var task = await _db.HabitTasks.FirstOrDefaultAsync(t => t.Id == id && t.UserId == CurrentUserId && t.IsActive);
        if (task is null) return NotFound();

        var today = EvolutionService.GetTodayKey(user.TimeZoneId);
        var prevEvo = _evolution.Calculate(user);

        var existing = await _db.TaskCompletions.FirstOrDefaultAsync(
            c => c.UserId == CurrentUserId && c.HabitTaskId == id && c.CompletedDate == today);

        if (existing is not null)
        {
            return Ok(new ToggleTaskResponse(
                CompletedToday: true,
                XpDelta: 0,
                LeveledUp: false,
                PreviousLevel: prevEvo.Level,
                Evolution: prevEvo,
                MotivationMessage: $"\"{task.Title}\" bugün zaten tamamlandı."
            ));
        }

        _db.TaskCompletions.Add(new TaskCompletion
        {
            UserId = CurrentUserId,
            HabitTaskId = task.Id,
            CompletedDate = today,
            XpEarned = task.XpReward
        });
        user.TotalXp += task.XpReward;
        user.LastActiveAt = DateTime.UtcNow;
        user.UpdatedAt = DateTime.UtcNow;

        try
        {
            await _db.SaveChangesAsync();
        }
        catch (DbUpdateException)
        {
            return Ok(new ToggleTaskResponse(true, 0, false, prevEvo.Level, _evolution.Calculate(user), null));
        }

        await _progress.RecalculateUserStreaksAsync(_db, user);
        var updatedEvo = _evolution.Calculate(user);
        var leveledUp = updatedEvo.Level > prevEvo.Level;

        if (leveledUp)
        {
            _db.AppNotifications.Add(new AppNotification
            {
                UserId = user.Id,
                Title = $"Seviye {updatedEvo.Level} Açıldı",
                Body = $"{updatedEvo.StageName} {updatedEvo.AnimalType} formun yeni aşamaya ulaştı.",
                Type = "LevelUp"
            });
        }

        await _db.SaveChangesAsync();

        return Ok(new ToggleTaskResponse(
            CompletedToday: true,
            XpDelta: task.XpReward,
            LeveledUp: leveledUp,
            PreviousLevel: prevEvo.Level,
            Evolution: updatedEvo,
            MotivationMessage: HabitProgressService.BuildInstantMotivation(user, task, updatedEvo, leveledUp)
        ));
    }
}
