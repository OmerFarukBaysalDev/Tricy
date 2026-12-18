using System.ComponentModel.DataAnnotations;

namespace TricyBackend.Models;

public class SystemSetting
{
    [Key, MaxLength(100)]
    public string Key { get; set; } = string.Empty;

    public string Value { get; set; } = string.Empty;
    public bool IsSecret { get; set; } = false;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}
