using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;

namespace TricyBackend.Controllers;

[ApiController]
[Authorize(Roles = "User")]
[Route("api/notifications")]
public class NotificationsController : ApiControllerBase
{
    private readonly AppDbContext _db;

    public NotificationsController(AppDbContext db)
    {
        _db = db;
    }

    [HttpGet]
    public async Task<ActionResult<List<NotificationDto>>> GetNotifications()
    {
        var list = await _db.AppNotifications
            .AsNoTracking()
            .Where(n => n.UserId == CurrentUserId)
            .OrderByDescending(n => n.CreatedAt)
            .Take(50)
            .Select(n => new NotificationDto(n.Id, n.Title, n.Body, n.Type, n.ReferenceId, n.IsRead, n.CreatedAt))
            .ToListAsync();

        return Ok(list);
    }

    [HttpPost("{id:guid}/read")]
    public async Task<IActionResult> MarkRead(Guid id)
    {
        var notif = await _db.AppNotifications
            .FirstOrDefaultAsync(n => n.Id == id && n.UserId == CurrentUserId);
        if (notif is null) return NotFound();

        notif.IsRead = true;
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("read-all")]
    public async Task<IActionResult> MarkAllRead()
    {
        var unread = await _db.AppNotifications
            .Where(n => n.UserId == CurrentUserId && !n.IsRead)
            .ToListAsync();
        foreach (var n in unread) n.IsRead = true;

        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> DeleteNotification(Guid id)
    {
        var notif = await _db.AppNotifications
            .FirstOrDefaultAsync(n => n.Id == id && n.UserId == CurrentUserId);
        if (notif is null) return NotFound();

        _db.AppNotifications.Remove(notif);
        await _db.SaveChangesAsync();
        return NoContent();
    }
}
