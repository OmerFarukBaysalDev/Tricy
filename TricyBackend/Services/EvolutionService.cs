using TricyBackend.DTOs;
using TricyBackend.Models;

namespace TricyBackend.Services;

public class EvolutionService
{
    public const int MaxLevel = 15;

    public static int XpNeededForLevel(int level) => 100 + (level - 1) * 75;

    public static DateTime GetLocalDate(string? timeZoneId)
    {
        var tzId = string.IsNullOrWhiteSpace(timeZoneId) ? "Europe/Istanbul" : timeZoneId;
        try
        {
            var tz = TimeZoneInfo.FindSystemTimeZoneById(tzId);
            return TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, tz).Date;
        }
        catch
        {
            // Fallback for Windows timezone name if IANA mapping fails on minimal OS
            try
            {
                var tz = TimeZoneInfo.FindSystemTimeZoneById("Turkey Standard Time");
                return TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, tz).Date;
            }
            catch
            {
                return DateTime.UtcNow.AddHours(3).Date;
            }
        }
    }

    public static string GetTodayKey(string? timeZoneId) => GetLocalDate(timeZoneId).ToString("yyyy-MM-dd");

    public EvolutionDto Calculate(User user)
    {
        var remaining = Math.Max(0, user.TotalXp);
        var level = 1;

        while (level < MaxLevel && remaining >= XpNeededForLevel(level))
        {
            remaining -= XpNeededForLevel(level);
            level++;
        }

        var nextXp = level < MaxLevel ? XpNeededForLevel(level) : 0;
        var progressPercent = level >= MaxLevel ? 100.0 : Math.Round((double)remaining / nextXp * 100.0, 1);

        var continuousLevel = (level - 1) + (level >= MaxLevel ? 0.0 : (double)remaining / nextXp);
        var growthFactor = Math.Clamp(continuousLevel / (MaxLevel - 1), 0.0, 1.0);

        var stage = level < 5 ? 0 : level < 10 ? 1 : 2;
        var totem = InputValidator.NormalizeTotem(user.Totem, user.Gender);

        var (animalType, stageName) = (totem, stage) switch
        {
            ("flamingo", 0) => ("Flamingo", "Yavru"),
            ("flamingo", 1) => ("Flamingo", "Genç"),
            ("flamingo", _) => ("Flamingo", "Süzül"),
            ("summit", 0) => ("Zirve", "Kaşif"),
            ("summit", 1) => ("Zirve", "Tırmanıcı"),
            ("summit", _) => ("Zirve", "Zirve"),
            (_, 0) => ("Goril", "Yavru"),
            (_, 1) => ("Goril", "Genç"),
            _ => ("Goril", "Gümüşsırt")
        };

        // Effective streak: if user hasn't completed anything today OR yesterday, live streak has expired to 0
        var localToday = GetLocalDate(user.TimeZoneId);
        var todayKey = localToday.ToString("yyyy-MM-dd");
        var yesterdayKey = localToday.AddDays(-1).ToString("yyyy-MM-dd");

        var effectiveRawStreak = (user.LastCompletedDate == todayKey || user.LastCompletedDate == yesterdayKey)
            ? Math.Max(0, user.CurrentStreak)
            : 0;

        var streakCycle = effectiveRawStreak > 0 ? ((effectiveRawStreak - 1) % 60) + 1 : 0;
        var completedCycles = effectiveRawStreak > 0 ? (effectiveRawStreak - 1) / 60 : 0;
        var streakTier = streakCycle < 5 ? 0 : streakCycle < 12 ? 1 : streakCycle < 30 ? 2 : 3;
        var streakTierName = streakTier switch
        {
            0 => "Başlangıç İvmesi",
            1 => "Kararlı Ritim",
            2 => "Yüksek Tempo",
            _ => "Zirve Disiplini"
        };

        var heightM = Math.Max(0.5, user.HeightCm / 100.0);
        var bmi = Math.Round(user.WeightKg / (heightM * heightM), 1);
        var bmiCategory = bmi switch
        {
            < 18.5 => "Zayıf",
            < 25.0 => "Normal",
            < 30.0 => "Fazla kilolu",
            _ => "Yüksek VKİ"
        };

        return new EvolutionDto(
            Level: level,
            MaxLevel: MaxLevel,
            Stage: stage,
            StageName: stageName,
            AnimalType: animalType,
            Totem: totem,
            TotalXp: user.TotalXp,
            CurrentLevelXp: remaining,
            NextLevelXp: nextXp,
            ProgressPercent: progressPercent,
            GrowthFactor: Math.Round(growthFactor, 4),
            StreakCycle: streakCycle,
            LongestStreak: Math.Max(user.LongestStreak, effectiveRawStreak),
            StreakTier: streakTier,
            StreakTierName: streakTierName,
            TotalCompletedDays: user.TotalCompletedDays,
            CompletedCycles: completedCycles,
            Bmi: bmi,
            BmiCategory: bmiCategory
        );
    }

    public UserProfileDto ToProfileDto(User user)
    {
        var totem = InputValidator.NormalizeTotem(user.Totem, user.Gender);
        return new UserProfileDto(
            Id: user.Id,
            Name: user.Name,
            Email: user.Email,
            Gender: user.Gender,
            Totem: totem,
            Age: user.Age,
            HeightCm: user.HeightCm,
            WeightKg: user.WeightKg,
            ActivityLevel: user.ActivityLevel,
            PrimaryGoal: user.PrimaryGoal,
            WakeUpTime: user.WakeUpTime,
            SleepTime: user.SleepTime,
            DailyAvailableMinutes: user.DailyAvailableMinutes,
            HealthNotes: user.HealthNotes,
            TimeZoneId: user.TimeZoneId,
            DefaultReminderMode: InputValidator.NormalizeReminderMode(user.DefaultReminderMode),
            EscalationMinutes: Math.Clamp(user.EscalationMinutes, 1, 60),
            OnboardingCompleted: user.OnboardingCompleted,
            Evolution: Calculate(user)
        );
    }
}
