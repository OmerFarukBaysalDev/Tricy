using System.Text.Json;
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
[Authorize(Roles = "User")]
[Route("api/ai")]
public class AiController : ApiControllerBase
{
    private readonly AppDbContext _db;
    private readonly AiCoachService _ai;
    private readonly HabitProgressService _progress;

    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        PropertyNameCaseInsensitive = true
    };

    public AiController(AppDbContext db, AiCoachService ai, HabitProgressService progress)
    {
        _db = db;
        _ai = ai;
        _progress = progress;
    }

    private static ProposalDto ToProposalDto(AiProgramProposal p)
    {
        var items = JsonSerializer.Deserialize<List<ProposedTaskItem>>(p.ItemsJson, JsonOpts) ?? new();
        return new ProposalDto(p.Id, p.ProgramType, p.Title, p.CoachMessage, items, p.Status, p.IsOfflineFallback, p.CreatedAt);
    }

    [HttpGet("chat")]
    public async Task<ActionResult<object>> GetChatHistory()
    {
        var messages = await _db.ChatMessages
            .AsNoTracking()
            .Where(m => m.UserId == CurrentUserId)
            .OrderByDescending(m => m.CreatedAt)
            .Take(60)
            .OrderBy(m => m.CreatedAt)
            .Select(m => new ChatMessageDto(m.Id, m.Role, m.Content, m.ProposalId, m.CreatedAt))
            .ToListAsync();

        var proposals = await _db.AiProgramProposals
            .AsNoTracking()
            .Where(p => p.UserId == CurrentUserId)
            .OrderByDescending(p => p.CreatedAt)
            .Take(15)
            .ToListAsync();

        return Ok(new
        {
            messages,
            proposals = proposals.Select(ToProposalDto).ToList()
        });
    }

    /// <summary>
    /// Returns a budget-aware, realistic Turkish weekly shopping / pantry checklist
    /// tailored to the user's BMI, daily calorie & protein targets so the user can approve
    /// exact ingredients and quantities before generating a 7-day meal & workout plan.
    /// </summary>
    [HttpPost("suggest-ingredients")]
    public async Task<ActionResult<SuggestIngredientsResponse>> SuggestIngredients([FromBody] SuggestIngredientsRequest? req)
    {
        var user = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == CurrentUserId);
        if (user is null) return NotFound();

        var budget = (req?.BudgetLevel ?? "dengeli").Trim().ToLowerInvariant();
        if (budget is not ("ekonomik" or "dengeli" or "yuksek"))
            budget = "dengeli";

        return Ok(_ai.BuildSuggestedIngredients(user, budget));
    }

    /// <summary>
    /// Unified intelligent AI Coach endpoint: automatically understands chat, daily/weekly plan proposals
    /// (including strict pantry/budget-approved 7-day meal & workout plans),
    /// adding/updating/deleting tasks, clearing all tasks, or completing tasks.
    /// </summary>
    [HttpPost("coach")]
    [EnableRateLimiting("ai")]
    public async Task<ActionResult<CoachMessageResponse>> Coach(CoachMessageRequest req)
    {
        var text = InputValidator.SanitizeText(req.Message, 1000);
        if (string.IsNullOrWhiteSpace(text))
            return BadRequest(new { message = "Mesaj boş olamaz." });

        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        var todayKey = EvolutionService.GetTodayKey(user.TimeZoneId);
        var existingTasks = await _db.HabitTasks
            .Where(t => t.UserId == CurrentUserId && t.IsActive)
            .OrderBy(t => t.ScheduledTime)
            .ToListAsync();

        var completedTodayIds = (await _db.TaskCompletions
            .AsNoTracking()
            .Where(c => c.UserId == CurrentUserId && c.CompletedDate == todayKey)
            .Select(c => c.HabitTaskId)
            .ToListAsync()).ToHashSet();

        var recentHistory = await _db.ChatMessages
            .AsNoTracking()
            .Where(m => m.UserId == CurrentUserId)
            .OrderByDescending(m => m.CreatedAt)
            .Take(8)
            .OrderBy(m => m.CreatedAt)
            .ToListAsync();

        var userMsg = new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "user",
            Content = text
        };
        _db.ChatMessages.Add(userMsg);

        var decision = await _ai.ProcessCoachMessageAsync(
            user,
            existingTasks,
            completedTodayIds,
            recentHistory,
            text,
            req.HintMode,
            req.ApprovedIngredients,
            req.BudgetLevel);

        ProposalDto? proposalDto = null;
        Guid? proposalId = null;
        string? actionSummary = null;
        bool tasksChanged = false;

        switch (decision.Intent)
        {
            case "clear_all_tasks":
                if (existingTasks.Count > 0)
                {
                    foreach (var t in existingTasks)
                    {
                        t.IsActive = false;
                        t.UpdatedAt = DateTime.UtcNow;
                    }
                    tasksChanged = true;
                }
                var pendingProps = await _db.AiProgramProposals
                    .Where(p => p.UserId == CurrentUserId && p.Status == "Pending")
                    .ToListAsync();
                foreach (var p in pendingProps)
                {
                    p.Status = "Rejected";
                    p.RespondedAt = DateTime.UtcNow;
                }
                actionSummary = existingTasks.Count > 0
                    ? $"{existingTasks.Count} aktif görev temizlendi"
                    : "Aktif görev bulunmuyordu";
                break;

            case "delete_tasks":
                var toDelete = existingTasks.Where(t => decision.DeleteTaskIds.Contains(t.Id)).ToList();
                foreach (var t in toDelete)
                {
                    t.IsActive = false;
                    t.UpdatedAt = DateTime.UtcNow;
                }
                if (toDelete.Count > 0)
                {
                    tasksChanged = true;
                    actionSummary = $"{toDelete.Count} görev kaldırıldı";
                }
                break;

            case "add_tasks":
                var sortBase = existingTasks.Count;
                var addedCount = 0;
                foreach (var item in decision.Tasks.Take(6))
                {
                    _db.HabitTasks.Add(new HabitTask
                    {
                        UserId = CurrentUserId,
                        Title = item.Title,
                        Description = string.IsNullOrWhiteSpace(item.Description) ? null : item.Description,
                        Category = item.Category,
                        ScheduledTime = item.ScheduledTime,
                        DaysOfWeek = item.DaysOfWeek,
                        XpReward = item.XpReward,
                        ReminderEnabled = true,
                        ReminderMode = InputValidator.NormalizeReminderMode(item.ReminderMode, user.DefaultReminderMode),
                        Calories = item.Calories,
                        ProteinGrams = item.ProteinGrams,
                        RecipeDetails = string.IsNullOrWhiteSpace(item.RecipeDetails) ? null : InputValidator.SanitizeText(item.RecipeDetails, 1200),
                        Source = "AI",
                        SortOrder = ++sortBase,
                        UpdatedAt = DateTime.UtcNow
                    });
                    addedCount++;
                }
                if (addedCount > 0)
                {
                    tasksChanged = true;
                    actionSummary = $"{addedCount} görev doğrudan eklendi";
                }
                break;

            case "update_tasks":
                var updatedCount = 0;
                foreach (var u in decision.Updates)
                {
                    var target = existingTasks.FirstOrDefault(t => t.Id == u.TaskId);
                    if (target is null) continue;
                    if (!string.IsNullOrWhiteSpace(u.Title)) target.Title = InputValidator.SanitizeText(u.Title, 180);
                    if (u.Description is not null) target.Description = InputValidator.SanitizeText(u.Description, 400);
                    if (!string.IsNullOrWhiteSpace(u.Category)) target.Category = InputValidator.NormalizeCategory(u.Category);
                    if (!string.IsNullOrWhiteSpace(u.ScheduledTime)) target.ScheduledTime = InputValidator.NormalizeTime(u.ScheduledTime, target.ScheduledTime);
                    if (!string.IsNullOrWhiteSpace(u.DaysOfWeek)) target.DaysOfWeek = InputValidator.NormalizeDays(u.DaysOfWeek, target.DaysOfWeek);
                    if (u.XpReward.HasValue) target.XpReward = Math.Clamp(u.XpReward.Value, 10, 200);
                    if (!string.IsNullOrWhiteSpace(u.ReminderMode)) target.ReminderMode = InputValidator.NormalizeReminderMode(u.ReminderMode, target.ReminderMode);
                    if (u.ReminderEnabled.HasValue) target.ReminderEnabled = u.ReminderEnabled.Value;
                    if (u.Calories.HasValue) target.Calories = u.Calories.Value > 0 ? Math.Clamp(u.Calories.Value, 10, 5000) : null;
                    if (u.ProteinGrams.HasValue) target.ProteinGrams = u.ProteinGrams.Value > 0 ? Math.Clamp(u.ProteinGrams.Value, 1, 300) : null;
                    if (u.RecipeDetails is not null) target.RecipeDetails = string.IsNullOrWhiteSpace(u.RecipeDetails) ? null : InputValidator.SanitizeText(u.RecipeDetails, 1200);
                    target.UpdatedAt = DateTime.UtcNow;
                    updatedCount++;
                }
                if (updatedCount > 0)
                {
                    tasksChanged = true;
                    actionSummary = $"{updatedCount} görev güncellendi";
                }
                break;

            case "complete_tasks":
                var completedNow = 0;
                foreach (var cid in decision.CompleteTaskIds.Distinct())
                {
                    var target = existingTasks.FirstOrDefault(t => t.Id == cid);
                    if (target is null || completedTodayIds.Contains(cid)) continue;
                    _db.TaskCompletions.Add(new TaskCompletion
                    {
                        UserId = CurrentUserId,
                        HabitTaskId = target.Id,
                        CompletedDate = todayKey,
                        XpEarned = target.XpReward
                    });
                    user.TotalXp += target.XpReward;
                    completedTodayIds.Add(cid);
                    completedNow++;
                }
                if (completedNow > 0)
                {
                    await _db.SaveChangesAsync();
                    await _progress.RecalculateUserStreaksAsync(_db, user);
                    tasksChanged = true;
                    actionSummary = $"{completedNow} görev tamamlandı olarak işaretlendi";
                }
                break;

            case "propose_program":
                if (decision.Tasks.Count > 0)
                {
                    var proposal = new AiProgramProposal
                    {
                        UserId = CurrentUserId,
                        ProgramType = decision.ProgramType,
                        Title = string.IsNullOrWhiteSpace(decision.ProgramTitle)
                            ? (decision.ProgramType == "weekly" ? "Haftalık Kişisel Program" : "Günlük Kişisel Program")
                            : decision.ProgramTitle,
                        CoachMessage = decision.Reply,
                        ItemsJson = JsonSerializer.Serialize(decision.Tasks),
                        Status = "Pending",
                        IsOfflineFallback = decision.IsOfflineFallback
                    };
                    _db.AiProgramProposals.Add(proposal);
                    proposalId = proposal.Id;
                    proposalDto = ToProposalDto(proposal);
                    actionSummary = $"{decision.Tasks.Count} görevlik {(decision.ProgramType == "weekly" ? "haftalık" : "günlük")} öneri hazır";
                }
                break;
        }

        var assistantMsg = new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "assistant",
            Content = decision.Reply,
            ProposalId = proposalId
        };
        _db.ChatMessages.Add(assistantMsg);
        user.LastActiveAt = DateTime.UtcNow;

        await _db.SaveChangesAsync();

        return Ok(new CoachMessageResponse(
            UserMessage: new ChatMessageDto(userMsg.Id, userMsg.Role, userMsg.Content, userMsg.ProposalId, userMsg.CreatedAt),
            AssistantMessage: new ChatMessageDto(assistantMsg.Id, assistantMsg.Role, assistantMsg.Content, assistantMsg.ProposalId, assistantMsg.CreatedAt),
            Proposal: proposalDto,
            Intent: decision.Intent,
            ActionSummary: actionSummary,
            TasksChanged: tasksChanged,
            ReplaceSuggested: decision.ReplaceExisting,
            IsOfflineFallback: decision.IsOfflineFallback,
            LatencyMs: decision.LatencyMs
        ));
    }

    // Backward-compatible chat endpoint forwarding to unified coach engine
    [HttpPost("chat")]
    [EnableRateLimiting("ai")]
    public async Task<ActionResult<ChatPromptResponse>> SendChatMessage(ChatPromptRequest req)
    {
        var result = await Coach(new CoachMessageRequest(req.Message, null));
        if (result.Result is not OkObjectResult ok || ok.Value is not CoachMessageResponse body)
            return result.Result!;

        return Ok(new ChatPromptResponse(body.UserMessage, body.AssistantMessage, body.IsOfflineFallback));
    }

    [HttpDelete("chat")]
    public async Task<IActionResult> ClearChatHistory()
    {
        var messages = await _db.ChatMessages.Where(m => m.UserId == CurrentUserId).ToListAsync();
        _db.ChatMessages.RemoveRange(messages);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpGet("proposals/pending")]
    public async Task<ActionResult<List<ProposalDto>>> GetPendingProposals()
    {
        var list = await _db.AiProgramProposals
            .AsNoTracking()
            .Where(p => p.UserId == CurrentUserId && p.Status == "Pending")
            .OrderByDescending(p => p.CreatedAt)
            .ToListAsync();

        return Ok(list.Select(ToProposalDto).ToList());
    }

    [HttpPost("generate-program")]
    [EnableRateLimiting("ai")]
    public async Task<ActionResult<GenerateProgramResponse>> GenerateProgram(GenerateProgramRequest req)
    {
        var prompt = InputValidator.SanitizeText(req.Prompt, 1000);
        if (string.IsNullOrWhiteSpace(prompt))
            return BadRequest(new { message = "Lütfen AI koçuna hedefini veya isteğini yaz." });

        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        var existingTasks = await _db.HabitTasks
            .AsNoTracking()
            .Where(t => t.UserId == CurrentUserId && t.IsActive)
            .ToListAsync();

        var programType = string.Equals(req.ProgramType, "weekly", StringComparison.OrdinalIgnoreCase)
            ? "weekly"
            : "daily";

        _db.ChatMessages.Add(new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "user",
            Content = prompt
        });

        var generated = await _ai.GenerateProgramAsync(user, existingTasks, prompt, programType);

        var proposal = new AiProgramProposal
        {
            UserId = CurrentUserId,
            ProgramType = programType,
            Title = generated.ProgramTitle,
            CoachMessage = generated.Reply,
            ItemsJson = JsonSerializer.Serialize(generated.Tasks),
            Status = "Pending",
            IsOfflineFallback = generated.IsOfflineFallback
        };
        _db.AiProgramProposals.Add(proposal);

        var assistantMsg = new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "assistant",
            Content = generated.Reply,
            ProposalId = proposal.Id
        };
        _db.ChatMessages.Add(assistantMsg);

        var typeLabel = programType == "weekly" ? "Haftalık" : "Günlük";
        var notification = new AppNotification
        {
            UserId = CurrentUserId,
            Title = $"Yeni {typeLabel} Program Hazır",
            Body = $"\"{proposal.Title}\" ({generated.Tasks.Count} görev). İnceleyip onaylayabilirsin.",
            Type = "ProgramApproval",
            ReferenceId = proposal.Id
        };
        _db.AppNotifications.Add(notification);
        user.LastActiveAt = DateTime.UtcNow;

        await _db.SaveChangesAsync();

        return Ok(new GenerateProgramResponse(
            AssistantMessage: new ChatMessageDto(assistantMsg.Id, assistantMsg.Role, assistantMsg.Content, assistantMsg.ProposalId, assistantMsg.CreatedAt),
            Proposal: ToProposalDto(proposal),
            Notification: new NotificationDto(notification.Id, notification.Title, notification.Body, notification.Type, notification.ReferenceId, notification.IsRead, notification.CreatedAt)
        ));
    }

    [HttpPost("proposals/{id:guid}/approve")]
    public async Task<ActionResult<object>> ApproveProposal(Guid id, [FromBody] ApproveProposalRequest? req)
    {
        var proposal = await _db.AiProgramProposals
            .FirstOrDefaultAsync(p => p.Id == id && p.UserId == CurrentUserId);
        if (proposal is null) return NotFound();

        if (proposal.Status != "Pending")
            return BadRequest(new { message = "Bu program önerisi zaten yanıtlandı." });

        var replaceExisting = req?.ReplaceExisting ?? false;
        if (replaceExisting)
        {
            var oldTasks = await _db.HabitTasks
                .Where(t => t.UserId == CurrentUserId && t.IsActive)
                .ToListAsync();
            foreach (var old in oldTasks)
            {
                old.IsActive = false;
                old.UpdatedAt = DateTime.UtcNow;
            }
        }

        var items = JsonSerializer.Deserialize<List<ProposedTaskItem>>(proposal.ItemsJson, JsonOpts) ?? new();
        var selectedIndices = req?.SelectedIndices is { Count: > 0 }
            ? req.SelectedIndices.ToHashSet()
            : null;

        var userDefaultMode = await _db.Users.AsNoTracking()
            .Where(u => u.Id == CurrentUserId)
            .Select(u => u.DefaultReminderMode)
            .FirstOrDefaultAsync() ?? "escalate";

        var createdTasks = new List<HabitTask>();
        for (int i = 0; i < items.Count; i++)
        {
            if (selectedIndices is not null && !selectedIndices.Contains(i))
                continue;

            var item = items[i];
            var task = new HabitTask
            {
                UserId = CurrentUserId,
                Title = InputValidator.SanitizeText(item.Title, 180),
                Description = InputValidator.SanitizeText(item.Description, 400),
                Category = InputValidator.NormalizeCategory(item.Category),
                ScheduledTime = InputValidator.NormalizeTime(item.ScheduledTime),
                DaysOfWeek = InputValidator.NormalizeDays(item.DaysOfWeek),
                XpReward = Math.Clamp(item.XpReward, 10, 100),
                ReminderEnabled = true,
                ReminderMode = InputValidator.NormalizeReminderMode(item.ReminderMode, userDefaultMode),
                Calories = item.Calories.HasValue && item.Calories.Value > 0 ? Math.Clamp(item.Calories.Value, 10, 5000) : null,
                ProteinGrams = item.ProteinGrams.HasValue && item.ProteinGrams.Value > 0 ? Math.Clamp(item.ProteinGrams.Value, 1, 300) : null,
                RecipeDetails = string.IsNullOrWhiteSpace(item.RecipeDetails) ? null : InputValidator.SanitizeText(item.RecipeDetails, 1200),
                Source = "AI",
                SortOrder = i + 1,
                UpdatedAt = DateTime.UtcNow
            };
            _db.HabitTasks.Add(task);
            createdTasks.Add(task);
        }

        if (createdTasks.Count == 0)
            return BadRequest(new { message = "Onaylamak için en az bir görev seçmelisiniz." });

        proposal.Status = "Approved";
        proposal.RespondedAt = DateTime.UtcNow;

        var relatedNotifs = await _db.AppNotifications
            .Where(n => n.UserId == CurrentUserId && n.ReferenceId == proposal.Id)
            .ToListAsync();
        foreach (var n in relatedNotifs) n.IsRead = true;

        _db.ChatMessages.Add(new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "assistant",
            Content = $"\"{proposal.Title}\" onaylandı. Seçilen {createdTasks.Count} görev hatırlatıcılarıyla birlikte programına eklendi."
        });

        await _db.SaveChangesAsync();

        var taskDtos = createdTasks.Select(t => new HabitTaskDto(
            t.Id, t.Title, t.Description, t.Category, t.XpReward,
            t.ScheduledTime, t.DaysOfWeek, t.ReminderEnabled, t.ReminderMode, t.Source, false,
            t.Calories, t.ProteinGrams, t.RecipeDetails)).ToList();

        return Ok(new
        {
            proposal = ToProposalDto(proposal),
            createdTasks = taskDtos
        });
    }

    [HttpPost("proposals/{id:guid}/reject")]
    public async Task<ActionResult<ProposalDto>> RejectProposal(Guid id)
    {
        var proposal = await _db.AiProgramProposals
            .FirstOrDefaultAsync(p => p.Id == id && p.UserId == CurrentUserId);
        if (proposal is null) return NotFound();

        if (proposal.Status != "Pending")
            return BadRequest(new { message = "Bu program önerisi zaten yanıtlandı." });

        proposal.Status = "Rejected";
        proposal.RespondedAt = DateTime.UtcNow;

        var relatedNotifs = await _db.AppNotifications
            .Where(n => n.UserId == CurrentUserId && n.ReferenceId == proposal.Id)
            .ToListAsync();
        foreach (var n in relatedNotifs) n.IsRead = true;

        _db.ChatMessages.Add(new ChatMessage
        {
            UserId = CurrentUserId,
            Role = "assistant",
            Content = "Öneriyi iptal ettim. İstediğin değişikliği yaz, yeni bir plan çıkaralım."
        });

        await _db.SaveChangesAsync();
        return Ok(ToProposalDto(proposal));
    }

    [HttpPost("health-comment")]
    [EnableRateLimiting("ai")]
    public async Task<ActionResult<object>> GetHealthComment()
    {
        var user = await _db.Users.FindAsync(CurrentUserId);
        if (user is null) return NotFound();

        var (comment, isOffline) = await _ai.GetHealthCommentAsync(user);
        return Ok(new { comment, isOfflineFallback = isOffline });
    }
}
