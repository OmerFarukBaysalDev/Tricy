using System.Globalization;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Models;

namespace TricyBackend.Services;

/// <summary>
/// Source-of-truth streak and progress recalculation from TaskCompletions.
/// Prevents un-toggle streak wipe bugs and handles user timezones cleanly.
/// </summary>
public class HabitProgressService
{
    public async Task RecalculateUserStreaksAsync(AppDbContext db, User user)
    {
        var distinctDateStrings = await db.TaskCompletions
            .Where(c => c.UserId == user.Id)
            .Select(c => c.CompletedDate)
            .Distinct()
            .ToListAsync();

        var parsedDates = distinctDateStrings
            .Select(s => DateTime.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)
                ? d.Date
                : (DateTime?)null)
            .Where(d => d.HasValue)
            .Select(d => d!.Value)
            .Distinct()
            .OrderBy(d => d)
            .ToList();

        user.TotalCompletedDays = parsedDates.Count;

        if (parsedDates.Count == 0)
        {
            user.LastCompletedDate = null;
            user.CurrentStreak = 0;
            return;
        }

        // Compute longest streak across entire history
        var longest = 1;
        var run = 1;
        for (int i = 1; i < parsedDates.Count; i++)
        {
            if ((parsedDates[i] - parsedDates[i - 1]).Days == 1)
            {
                run++;
                if (run > longest) longest = run;
            }
            else
            {
                run = 1;
            }
        }

        var lastDate = parsedDates[^1];
        user.LastCompletedDate = lastDate.ToString("yyyy-MM-dd");

        // Compute streak anchored at lastDate (if lastDate is today or yesterday in user's local timezone)
        var localToday = EvolutionService.GetLocalDate(user.TimeZoneId);
        var gapFromToday = (localToday - lastDate).Days;

        if (gapFromToday <= 1)
        {
            var currentRun = 1;
            for (int i = parsedDates.Count - 2; i >= 0; i--)
            {
                if ((parsedDates[i + 1] - parsedDates[i]).Days == 1)
                    currentRun++;
                else
                    break;
            }
            user.CurrentStreak = currentRun;
        }
        else
        {
            user.CurrentStreak = 0;
        }

        user.LongestStreak = Math.Max(user.LongestStreak, Math.Max(longest, user.CurrentStreak));
    }

    public static string BuildInstantMotivation(User user, HabitTask task, EvolutionDto evo, bool leveledUp)
    {
        if (leveledUp)
            return $"Seviye {evo.Level} açıldı! {evo.StageName} {evo.AnimalType} formun yeni aşamaya yükseldi.";

        if (evo.StreakCycle is 5 or 12 or 30 or 60)
            return $"{evo.StreakCycle}. gün serisi yakalandı — {evo.StreakTierName} aktif!";

        var options = new[]
        {
            $"+{task.XpReward} XP kazanıldı. {evo.StageName} {evo.AnimalType} istikrarınla güçleniyor.",
            $"\"{task.Title}\" tamamlandı. Günlük disiplinin seni zirveye yaklaştırıyor.",
            $"Harika tempo {user.Name}! {evo.StreakCycle}. gün serin güçlü şekilde devam ediyor.",
            $"Bir adım daha yukarı. Sonraki seviyeye {Math.Max(0, evo.NextLevelXp - evo.CurrentLevelXp)} XP kaldı."
        };
        return options[Random.Shared.Next(options.Length)];
    }
}
