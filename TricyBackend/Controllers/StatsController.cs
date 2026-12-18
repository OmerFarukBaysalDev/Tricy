using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Services;

namespace TricyBackend.Controllers;

[ApiController]
[Authorize(Roles = "User")]
[Route("api/stats")]
public class StatsController : ApiControllerBase
{
    private readonly AppDbContext _db;
    private readonly EvolutionService _evolution;
    private static readonly string[] DayLabels = ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"];

    public StatsController(AppDbContext db, EvolutionService evolution)
    {
        _db = db;
        _evolution = evolution;
    }

    private static int ToIsoWeekday(DayOfWeek dow) => dow == DayOfWeek.Sunday ? 7 : (int)dow;

    [HttpGet]
    public async Task<ActionResult<StatsResponse>> GetStats()
    {
        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == CurrentUserId);
        if (user is null) return NotFound();

        var evo = _evolution.Calculate(user);
        var today = EvolutionService.GetLocalDate(user.TimeZoneId);

        // 30-day window (includes last 7 days + previous 7 days for trend delta)
        var dates30 = Enumerable.Range(0, 30).Select(i => today.AddDays(-29 + i)).ToList();
        var keys30 = dates30.Select(d => d.ToString("yyyy-MM-dd")).ToList();

        var completions30 = await _db.TaskCompletions
            .AsNoTracking()
            .Include(c => c.HabitTask)
            .Where(c => c.UserId == CurrentUserId && keys30.Contains(c.CompletedDate))
            .ToListAsync();

        var dates7 = dates30.Skip(23).ToList();
        var keys7 = dates7.Select(d => d.ToString("yyyy-MM-dd")).ToHashSet();
        var prevKeys7 = dates30.Skip(16).Take(7).Select(d => d.ToString("yyyy-MM-dd")).ToHashSet();

        var last7Days = dates7.Select((d, idx) =>
        {
            var key = d.ToString("yyyy-MM-dd");
            var dayItems = completions30.Where(c => c.CompletedDate == key).ToList();
            return new DailyXpPoint(
                Date: key,
                DayLabel: DayLabels[(int)d.DayOfWeek],
                Xp: dayItems.Sum(x => x.XpEarned),
                CompletedCount: dayItems.Count,
                IsToday: idx == 6
            );
        }).ToList();

        var weeklyXp = last7Days.Sum(x => x.Xp);
        var previousWeekXp = completions30.Where(c => prevKeys7.Contains(c.CompletedDate)).Sum(c => c.XpEarned);
        var weeklyDeltaPercent = previousWeekXp == 0
            ? (weeklyXp > 0 ? 100 : 0)
            : (int)Math.Round((weeklyXp - previousWeekXp) / (double)previousWeekXp * 100.0);

        var dailyAvg = (int)Math.Round(weeklyXp / 7.0);
        var bestDay = last7Days.Max(x => x.Xp);

        // 30-day intensity heatmap (0..4)
        var maxCount30 = Math.Max(1, dates30.Max(d =>
            completions30.Count(c => c.CompletedDate == d.ToString("yyyy-MM-dd"))));

        var heatmap30 = dates30.Select(d =>
        {
            var key = d.ToString("yyyy-MM-dd");
            var items = completions30.Where(c => c.CompletedDate == key).ToList();
            var count = items.Count;
            var intensity = count == 0 ? 0 : Math.Clamp((int)Math.Ceiling(count / (double)maxCount30 * 4.0), 1, 4);
            return new HeatmapDay(key, count, items.Sum(x => x.XpEarned), intensity);
        }).ToList();

        // Category breakdown (30 days)
        var categoryStats = completions30
            .GroupBy(c => c.HabitTask?.Category ?? "Genel")
            .Select(g => new CategoryStatItem(g.Key, g.Count(), g.Sum(x => x.XpEarned)))
            .OrderByDescending(x => x.Xp)
            .ToList();

        // Schedule-accurate adherence for each active task over last 7 days
        var activeTasks = await _db.HabitTasks
            .AsNoTracking()
            .Where(t => t.UserId == CurrentUserId && t.IsActive)
            .OrderBy(t => t.ScheduledTime)
            .Take(12)
            .ToListAsync();

        var taskStats = activeTasks.Select(t =>
        {
            var scheduledDaysSet = t.DaysOfWeek.Split(',', StringSplitOptions.RemoveEmptyEntries)
                .Select(s => int.TryParse(s.Trim(), out var n) ? n : 0)
                .Where(n => n is >= 1 and <= 7)
                .ToHashSet();

            var scheduledCount = dates7.Count(d => scheduledDaysSet.Contains(ToIsoWeekday(d.DayOfWeek)));
            if (scheduledCount == 0) scheduledCount = 1;

            var completedCount = completions30.Count(c => c.HabitTaskId == t.Id && keys7.Contains(c.CompletedDate));
            var pct = Math.Clamp((int)Math.Round(completedCount / (double)scheduledCount * 100.0), 0, 100);
            return new TaskStatItem(t.Id, t.Title, t.Category, completedCount, scheduledCount, pct);
        }).OrderByDescending(x => x.Percent).ToList();

        return Ok(new StatsResponse(
            TotalCompletedDays: evo.TotalCompletedDays,
            StreakCycle: evo.StreakCycle,
            LongestStreak: evo.LongestStreak,
            CompletedCycles: evo.CompletedCycles,
            WeeklyXp: weeklyXp,
            PreviousWeekXp: previousWeekXp,
            WeeklyDeltaPercent: weeklyDeltaPercent,
            DailyAverageXp: dailyAvg,
            BestDayXp: bestDay,
            Last7Days: last7Days,
            Heatmap30Days: heatmap30,
            CategoryStats: categoryStats,
            TaskStats: taskStats
        ));
    }
}
