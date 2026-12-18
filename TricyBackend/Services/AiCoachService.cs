using System.Diagnostics;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using TricyBackend.Data;
using TricyBackend.DTOs;
using TricyBackend.Models;

namespace TricyBackend.Services;

public record AiProgramGenerationResult(
    string Reply,
    string ProgramTitle,
    List<ProposedTaskItem> Tasks,
    bool IsOfflineFallback
);

public record AiTaskUpdateInstruction(
    Guid TaskId,
    string? Title,
    string? Description,
    string? Category,
    string? ScheduledTime,
    string? DaysOfWeek,
    int? XpReward,
    string? ReminderMode,
    bool? ReminderEnabled,
    int? Calories = null,
    int? ProteinGrams = null,
    string? RecipeDetails = null
);

public record AiCoachDecision(
    string Intent, // chat | propose_program | add_tasks | update_tasks | delete_tasks | clear_all_tasks | complete_tasks
    string Reply,
    string ProgramType,
    string ProgramTitle,
    bool ReplaceExisting,
    List<ProposedTaskItem> Tasks,
    List<AiTaskUpdateInstruction> Updates,
    List<Guid> DeleteTaskIds,
    List<Guid> CompleteTaskIds,
    bool IsOfflineFallback,
    long LatencyMs
);

public record AiConnectionTestResult(
    bool Success,
    string Provider,
    string Model,
    long LatencyMs,
    string Message
);

public class AiCoachService
{
    private static readonly string[] FastFallbackModels =
    [
        "gemini-3-flash-preview",
        "gemini-3.5-flash-lite",
        "gemini-flash-lite-latest"
    ];

    private readonly HttpClient _http;
    private readonly IConfiguration _config;
    private readonly EvolutionService _evolution;
    private readonly AuthService _auth;
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<AiCoachService> _logger;

    public AiCoachService(
        HttpClient http,
        IConfiguration config,
        EvolutionService evolution,
        AuthService auth,
        IServiceScopeFactory scopeFactory,
        ILogger<AiCoachService> logger)
    {
        _http = http;
        _config = config;
        _evolution = evolution;
        _auth = auth;
        _scopeFactory = scopeFactory;
        _logger = logger;
    }

    private async Task<string> GetEffectiveSettingAsync(string key, string fallback)
    {
        try
        {
            using var scope = _scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var row = await db.SystemSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == key);
            if (row is not null && !string.IsNullOrWhiteSpace(row.Value))
            {
                if (row.IsSecret)
                {
                    var plain = _auth.UnprotectSecret(row.Value);
                    if (!string.IsNullOrWhiteSpace(plain)) return plain;
                }
                else
                {
                    return row.Value;
                }
            }
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "SystemSettings okunamadı: {Key}", key);
        }
        return _config[key] ?? fallback;
    }

    public async Task<string> GetEffectiveApiKeyAsync() =>
        await GetEffectiveSettingAsync("AiSettings:ApiKey", string.Empty);

    private static (int DailyKcal, int ProteinGrams) EstimateDailyTargets(User user)
    {
        var weight = Math.Clamp(user.WeightKg, 40, 200);
        var height = Math.Clamp(user.HeightCm, 135, 220);
        var age = Math.Clamp(user.Age, 14, 90);
        var bmr = user.Gender == "k"
            ? (10 * weight + 6.25 * height - 5 * age - 161)
            : (10 * weight + 6.25 * height - 5 * age + 5);

        var act = (user.ActivityLevel ?? "orta").ToLowerInvariant();
        var factor = act.Contains("yüksek") || act.Contains("yuksek") ? 1.65
            : act.Contains("düşük") || act.Contains("dusuk") ? 1.32
            : 1.48;

        var tdee = bmr * factor;
        var goal = (user.PrimaryGoal ?? "").ToLowerInvariant();
        double targetKcal = tdee;
        double proteinPerKg = 1.65;

        if (goal.Contains("kilo ver") || goal.Contains("zayıf") || goal.Contains("yağ yak") || goal.Contains("incel"))
        {
            targetKcal = Math.Max(1400, tdee - 380);
            proteinPerKg = 1.85;
        }
        else if (goal.Contains("kas") || goal.Contains("kilo al") || goal.Contains("hacim") || goal.Contains("kütle"))
        {
            targetKcal = tdee + 280;
            proteinPerKg = 1.95;
        }

        var kcal = (int)(Math.Round(targetKcal / 50.0) * 50);
        var protein = Math.Clamp((int)Math.Round(weight * proteinPerKg), 75, 220);
        return (kcal, protein);
    }

    private string BuildUserContext(User user, List<HabitTask> existingTasks, HashSet<Guid>? completedTodayIds = null)
    {
        var evo = _evolution.Calculate(user);
        var (targetKcal, targetProtein) = EstimateDailyTargets(user);
        var genderText = user.Gender == "k" ? "Kadın" : "Erkek";
        var nowLocal = EvolutionService.GetLocalDate(user.TimeZoneId);

        var tasksBlock = existingTasks.Count == 0
            ? "Aktif görev yok."
            : string.Join("\n", existingTasks.Take(40).Select(t =>
            {
                var doneTag = completedTodayIds?.Contains(t.Id) == true ? " [BUGÜN TAMAMLANDI]" : "";
                var macroTag = t.Calories.HasValue ? $" | ~{t.Calories}kcal" : "";
                return $"- id:{t.Id} | {t.ScheduledTime} | {t.Title} | cat:{t.Category} | günler:{t.DaysOfWeek} | mod:{t.ReminderMode}{macroTag} | +{t.XpReward}XP{doneTag}";
            }));

        return $"""
        KULLANICI:
        Ad: {user.Name} ({genderText}, {user.Age} yaş, {user.HeightCm}cm, {user.WeightKg}kg, VKİ:{evo.Bmi:F1} {evo.BmiCategory})
        Aktivite: {user.ActivityLevel} | Hedef: {user.PrimaryGoal}
        Günlük Beslenme Hedefi: Ortalama ~{targetKcal} kcal | ~{targetProtein}g protein
        Saatler: Uyanma {user.WakeUpTime}, Uyku {user.SleepTime}, Günlük süre {user.DailyAvailableMinutes} dk, Varsayılan hatırlatma: {user.DefaultReminderMode}
        Notlar: {(string.IsNullOrWhiteSpace(user.HealthNotes) ? "Yok" : user.HealthNotes)}
        Durum: Seviye {evo.Level}/{evo.MaxLevel} ({evo.StageName} {evo.AnimalType}), {evo.TotalXp} XP, Seri {evo.StreakCycle}/60 gün, Bugün {nowLocal:yyyy-MM-dd} (Haftanın {(int)nowLocal.DayOfWeek switch { 0 => 7, var d => d }}. günü)

        AKTİF GÖREVLER ({existingTasks.Count}):
        {tasksBlock}
        """;
    }

    private static bool IsWeeklyPlanRequest(string message, string? hintMode)
    {
        if (string.Equals(hintMode, "weekly", StringComparison.OrdinalIgnoreCase))
            return true;
        var q = message.ToLowerInvariant();
        return q.Contains("haftalık") || q.Contains("haftalik")
            || q.Contains("7 gün") || q.Contains("7 gun")
            || q.Contains("her güne farklı") || q.Contains("her gune farkli")
            || q.Contains("gün gün") || q.Contains("gun gun");
    }

    public SuggestIngredientsResponse BuildSuggestedIngredients(User user, string budgetLevel)
    {
        var (targetKcal, targetProtein) = EstimateDailyTargets(user);
        var tier = (budgetLevel ?? "dengeli").Trim().ToLowerInvariant();
        if (tier is not ("ekonomik" or "dengeli" or "yuksek")) tier = "dengeli";

        bool isEcon = tier == "ekonomik";
        bool isHigh = tier == "yuksek";

        var items = new List<IngredientOptionDto>
        {
            // Protein
            new("egg", "Yumurta", "Protein", isHigh ? "30 adet" : "15 adet", ["10 adet", "15 adet", "30 adet"], "ekonomik", true, "Hafta boyu kahvaltı ve pratik omletler için"),
            new("chicken", "Tavuk göğsü", "Protein", isEcon ? "500 g" : (isHigh ? "1,5 kg" : "1 kg"), ["500 g", "1 kg", "1,5 kg"], "ekonomik", true, "Haftada 4-6 öğün tava veya haşlama kase"),
            new("mince", "Dana kıyma (yağsız)", "Protein", isHigh ? "500 g" : "250 g", ["250 g", "500 g", "750 g"], "dengeli", !isEcon, "250g ile haftada 2 pratik köfte/kase öğünü"),
            new("tuna", "Light ton balığı", "Protein", isHigh ? "3 kutu" : "2 kutu", ["1 kutu", "2 kutu", "3 kutu"], "dengeli", !isEcon, "Pişirmeden 5 dakikada yüksek proteinli öğle"),
            new("lentil", "Yeşil mercimek", "Protein", "500 g", ["250 g", "500 g", "1 kg"], "ekonomik", true, "Ekonomik bitkisel protein ve yüksek lif"),
            new("chickpea", "Haşlanmış nohut", "Protein", "500 g", ["250 g", "500 g", "1 kg"], "ekonomik", true, "Ton balıklı veya yoğurtlu pratik kaseler için"),
            new("salmon", "Somon veya uskumru", "Protein", "300 g", ["200 g", "300 g", "500 g"], "yuksek", isHigh, "Haftada 1-2 omega-3 ağırlıklı akşam öğünü"),

            // Süt & Kahvaltılık
            new("yogurt", "Süzme veya ev yoğurdu", "Süt & Kahvaltılık", "1 kg", ["500 g", "1 kg", "1,5 kg"], "ekonomik", true, "Yulaf kaseleri, soslar ve hafif akşamlar"),
            new("lor", "Lor veya çökelek peyniri", "Süt & Kahvaltılık", "500 g", ["250 g", "500 g", "750 g"], "ekonomik", true, "En ekonomik saf protein kaynağı"),
            new("white_cheese", "Yarım yağlı beyaz peynir", "Süt & Kahvaltılık", "400 g", ["250 g", "400 g", "600 g"], "ekonomik", true, "Omlet, tost ve salata karışımları için"),
            new("milk", "Süt veya kefir", "Süt & Kahvaltılık", "1 L", ["500 ml", "1 L", "2 L"], "dengeli", !isEcon, "Smoothie ve yulaflı karışımlar için"),

            // Karbonhidrat
            new("oats", "Yulaf ezmesi", "Karbonhidrat", "500 g", ["250 g", "500 g", "1 kg"], "ekonomik", true, "5 dk kahvaltı kasesi ve pankek temeli"),
            new("bulgur", "Bulgur", "Karbonhidrat", "500 g", ["500 g", "1 kg"], "ekonomik", true, "Temiz ve ekonomik öğle karbonhidratı"),
            new("bread", "Tam buğday ekmek / lavaş", "Karbonhidrat", "1 paket", ["1 paket", "2 paket"], "ekonomik", true, "Pratik tost, sandviç ve dürüm için"),
            new("potato", "Patates", "Karbonhidrat", "1 kg", ["1 kg", "2 kg", "3 kg"], "ekonomik", true, "Airfryer, tava veya haşlama kase tabanı"),
            new("pasta", "Tam buğday makarna", "Karbonhidrat", "500 g", ["250 g", "500 g"], "dengeli", !isEcon, "Ton balıklı/tavuklu soğuk veya sıcak kase"),

            // Sebze & Meyve
            new("tomato", "Domates", "Sebze & Meyve", "2 kg", ["1 kg", "2 kg", "3 kg"], "ekonomik", true, "Menemen, salata ve kaselerin temeli"),
            new("cucumber", "Salatalık", "Sebze & Meyve", "1 kg", ["500 g", "1 kg", "2 kg"], "ekonomik", true, "Cacık, kase ve serinletici salatalar"),
            new("pepper", "Yeşil / kapya biber", "Sebze & Meyve", "500 g", ["250 g", "500 g", "1 kg"], "ekonomik", true, "Tavada hızlı omlet ve tavuk sote için"),
            new("greens", "Ispanak / roka / marul", "Sebze & Meyve", "2 demet", ["1 demet", "2 demet", "3 demet"], "ekonomik", true, "Bol hacimli, düşük kalorili doygunluk"),
            new("banana", "Muz", "Sebze & Meyve", "7 adet", ["4 adet", "7 adet", "10 adet"], "ekonomik", true, "Günde 1 adet yulaf veya pankek karışımı"),
            new("apple", "Elma veya mevsim meyvesi", "Sebze & Meyve", "1 kg", ["500 g", "1 kg", "2 kg"], "ekonomik", true, "Tarçınlı yoğurt/lor karışımları için"),

            // Sağlıklı Yağ & Kuruyemiş
            new("olive_oil", "Zeytinyağı", "Sağlıklı Yağ & Kuruyemiş", "250 ml", ["150 ml", "250 ml", "500 ml"], "ekonomik", true, "Öğün başına 1 tatlı kaşığı kontrollü yağ"),
            new("nuts", "Çiğ badem veya ceviz", "Sağlıklı Yağ & Kuruyemiş", "150 g", ["100 g", "150 g", "250 g"], "dengeli", !isEcon, "Kahvaltı kaselerine sağlıklı yağ ve kıtırlık"),
            new("peanut_butter", "Şekersiz fıstık ezmesi", "Sağlıklı Yağ & Kuruyemiş", "1 kavanoz", ["1 kavanoz"], "dengeli", !isEcon, "Hızlı enerji kasesi ve smoothie için"),
            new("avocado", "Avokado", "Sağlıklı Yağ & Kuruyemiş", "2 adet", ["1 adet", "2 adet", "4 adet"], "yuksek", isHigh, "Tost ve salatalara opsiyonel sağlıklı yağ"),
        };

        var budgetLabel = tier switch
        {
            "ekonomik" => "Ekonomik",
            "yuksek" => "Yüksek Protein",
            _ => "Dengeli"
        };

        var intro = $"{budgetLabel} bütçe ve günlük ~{targetKcal} kcal / ~{targetProtein}g protein hedefin için haftalık malzeme listesi hazırladım. Alabileceklerini seç, miktarları isteğine göre ayarla; sadece onayladıklarınla 7 güne özel yemek ve tarif çıkarayım.";
        return new SuggestIngredientsResponse(tier, targetKcal, targetProtein, intro, items);
    }

    /// <summary>
    /// Unified, fast (~2s for chat/edits, ~15s for rich 7-day meal+workout plans), genuinely intelligent agentic coach.
    /// </summary>
    public async Task<AiCoachDecision> ProcessCoachMessageAsync(
        User user,
        List<HabitTask> existingTasks,
        HashSet<Guid> completedTodayIds,
        List<ChatMessage> recentHistory,
        string userMessage,
        string? hintMode = null,
        List<string>? approvedIngredients = null,
        string? budgetLevel = null)
    {
        var sw = Stopwatch.StartNew();
        var addon = await GetEffectiveSettingAsync("AiSettings:SystemPromptAddon", string.Empty);

        // Instant deterministic shortcut for explicit "clear all plans/tasks" commands (<10ms!)
        if (IsExplicitClearAllRequest(userMessage))
        {
            sw.Stop();
            var count = existingTasks.Count;
            var msg = count == 0
                ? "Programında zaten aktif görev bulunmuyor. İstersen hedefini yaz, sıfırdan yeni bir plan hazırlayayım."
                : $"Tamamdır, programındaki tüm aktif görevleri ({count} görev) temizledim. Yeni bir günlük veya haftalık plan oluşturmak istersen hedefini yazabilirsin.";
            return new AiCoachDecision("clear_all_tasks", msg, "daily", "", false, [], [], [], [], false, sw.ElapsedMilliseconds);
        }

        var cleanIngredients = (approvedIngredients ?? [])
            .Select(s => InputValidator.SanitizeText(s, 90))
            .Where(s => !string.IsNullOrWhiteSpace(s))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .Take(40)
            .ToList();

        var isWeeklyReq = IsWeeklyPlanRequest(userMessage, hintMode) || cleanIngredients.Count > 0;
        var (targetKcal, targetProtein) = EstimateDailyTargets(user);

        var historyText = recentHistory.Count > 0
            ? string.Join("\n", recentHistory.TakeLast(6).Select(m =>
                $"{(m.Role == "user" ? "Kullanıcı" : "Koç")}: {m.Content}"))
            : "Yeni sohbet";

        var hintNote = string.IsNullOrWhiteSpace(hintMode)
            ? ""
            : $"\nKULLANICI İPUCU MODU: {hintMode} (ama kullanıcı açıkça başka bir şey istiyorsa, örn. silme/temizleme/sohbet, kullanıcının gerçek isteğine öncelik ver!)";

        var ingredientConstraintBlock = cleanIngredients.Count > 0
            ? $"""

            ONAYLANAN HAFTALIK MALZEME LİSTESİ (Bütçe: {(string.IsNullOrWhiteSpace(budgetLevel) ? "Dengeli" : budgetLevel)}):
            {string.Join("\n", cleanIngredients.Select(i => $"- {i}"))}

            KESİN BÜTÇE VE MALZEME KURALLARI (ASLA İHLAL ETME):
            - SADECE yukarıdaki onaylanmış malzemeleri (+ tuz, karabiber, pul biber, kekik, tarçın, limon, su gibi temel ev baharatları) kullan!
            - Kullanıcının onaylamadığı pahalı veya listede olmayan HİÇBİR malzemeyi (listede yoksa somon, avokado, dana kıyma, hindi füme, kinoa, chia, fıstık ezmesi vb.) ASLA tarife koyma!
            - Haftalık toplam tüketim, kullanıcının onayladığı miktarları AŞMASIN! (Örn: "Dana kıyma (250 g)" seçildiyse haftada toplam en fazla 250g kullan, örneğin 2 ayrı günde 125'er gram; "Domates (2 kg)" seçildiyse haftaya dengeli yay).
            - Kullanıcının seçtiği az sayıda malzemeden bile 7 gün boyunca farklı baharat/hazırlama kombinasyonlarıyla yaratıcı ve sıkıcı olmayan 5-10 dk pratik karışımlar üret!
            """
            : "";

        var weeklyPromptAddon = isWeeklyReq
            ? $$"""

            HAFTALIK 7 FARKLI GÜN KURALI (ÇOK ÖNEMLİ - KESİN UY):
            - Kullanıcı haftalık plan istiyor: intent mutlaka "propose_program", programType mutlaka "weekly", replaceExisting mutlaka true olsun.
            - Pazartesi ("1"), Salı ("2"), Çarşamba ("3"), Perşembe ("4"), Cuma ("5"), Cumartesi ("6"), Pazar ("7") için HER GÜN BİRBİRİNDEN TAMAMEN FARKLI 4'er görev üret (toplam 28 görev).
            - HER GÖREVİN "daysOfWeek" ALANI SADECE TEK BİR GÜN OLSUN ("1", "2", "3", "4", "5", "6" veya "7"). ASLA "1,2,3,4,5,6,7" yazma! Böylece yarın olunca uygulama otomatik olarak ertesi günün yeni yemek ve spor programına geçer.
            - Her gün şu 4 görevden oluşsun:
              1) Kahvaltı (category: "Beslenme", uyanmadan ~35 dk sonra)
              2) Öğle (category: "Beslenme", ~13:00)
              3) Günlük Spor / Hareket (category: "Spor" veya "Odak", ~18:00 — 7 günün her birinde FARKLI bir antrenman/odak olsun; recipeDetails içinde kısa hareket/set planını yaz)
              4) Akşam (category: "Beslenme", uykudan ~3 saat önce)
            - PRATİK KARIŞIM TARİFİ KURALI: Klasik zor ev/restoran yemekleri (mantı, dolma, karnıyarık vb.) YAZMA! 5-10 dakikada malzemeleri karıştırıp veya tavada çevirip yapılabilecek pratik kombinasyonlar yaz!
            - Her "Beslenme" görevinde:
              * calories: tahmini kalori (int, 3 öğün toplamı günde yaklaşık {{targetKcal}} kcal etsin)
              * proteinGrams: tahmini protein gramı (int, günlük toplam ~{{targetProtein}}g'a yaklaşsın)
              * recipeDetails: tam ölçü + neyi neyle karıştıracağını + ortalama kalori/proteini yaz. Örnek: "150g süzme yoğurt + 4 yk yulaf + 1 muz + tarçın: kasede karıştırıp 5 dk beklet. Ortalama ~440 kcal, 24g protein."
            - 7 gün boyunca hiçbir günü diğerine kopyalama — her gün farklı pratik kombinasyonlar öner!{{ingredientConstraintBlock}}
            """
            : "";

        var systemPrompt = $$"""
        Sen Tricy uygulamasının tam kapsamlı kişisel Türkçe yaşam, beslenme ve performans asistanısın.
        Kullanıcının gerçek niyetini DOĞRU anla ve SADECE geçerli bir JSON döndür (markdown kod bloğu veya ekstra metin ekleme).
        Tıbbi teşhis koyma, emoji kullanma, net, pratik ve doğal Türkçe konuş. {{addon}}

        DESTEKLENEN NİYETLER (intent):
        1. "chat": Soru sorma, tavsiye, yemek/karışım fikri, motivasyon, durum analizi, selamlaşma. Görev listesine dokunma.
        2. "propose_program": Kullanıcı günlük veya haftalık komple program/rutin/yemek planı istiyorsa.
           - daily: 4-6 görev (yemek/beslenme içeriyorsa pratik karışım tarifi, calories, proteinGrams ve recipeDetails ekle).
           - weekly: 7 güne ("1".."7") ayrılmış, her günü tamamen farklı 28 görev (kahvaltı + öğle + spor/odak + akşam; her biri tek gün daysOfWeek).
        3. "add_tasks": Kullanıcı 1-3 tane spesifik görev/öğün eklemek istiyorsa (örn: "sabah 8'e yulaf kahvaltısı ekle", "akşam 9'a alarmlı yürüyüş koy"). Doğrudan eklenir.
        4. "update_tasks": Kullanıcı mevcut bir görevin saatini, adını, gününü, tarifini veya alarm modunu değiştirmek istiyorsa. AKTİF GÖREVLER listesindeki tam GUID id'yi kullan.
        5. "delete_tasks": Kullanıcı belirli görevleri silmek istiyorsa. AKTİF GÖREVLER listesindeki tam GUID id'leri deleteTaskIds'e koy.
        6. "clear_all_tasks": Kullanıcı tüm planı/görevleri temizlemek/sıfırlamak istiyorsa.
        7. "complete_tasks": Kullanıcı belirli bir görevi az önce yaptığını söylüyorsa. Tam GUID id'leri completeTaskIds'e koy.
        {{weeklyPromptAddon}}

        SAAT VE ALAN KURALLARI:
        - scheduledTime her zaman "HH:mm" (uyanma {{user.WakeUpTime}} - uyku {{user.SleepTime}} arası).
        - category: Spor | Su | Beslenme | Uyku | Odak | Sağlık | Genel
        - reminderMode: "escalate" (varsayılan), "alarm" (kullanıcı alarm/çalsın derse), "notification" (sadece bildirim derse)
        - xpReward: 15-50 arası tam sayı.
        - calories: yemek/beslenme görevleri için tam sayı (örn 480), diğerlerinde null.
        - proteinGrams: yemek/beslenme görevleri için tam sayı (örn 32), diğerlerinde null.
        - recipeDetails: yemeklerde pratik karışım malzemeleri + yapılış + ortalama kalori/protein; sporda set/hareket planı; diğerlerinde kısa uygulanabilir rehber veya null.

        JSON ŞEMASI:
        {
          "intent": "chat|propose_program|add_tasks|update_tasks|delete_tasks|clear_all_tasks|complete_tasks",
          "reply": "Kullanıcıya doğrudan, samimi ve kısa (2-4 cümle) Türkçe yanıt.",
          "programType": "daily|weekly",
          "programTitle": "Program başlığı (sadece propose_program için)",
          "replaceExisting": false,
          "tasks": [
            { "title": "", "description": "", "category": "Beslenme", "scheduledTime": "08:30", "daysOfWeek": "1", "xpReward": 25, "reminderMode": "escalate", "calories": 460, "proteinGrams": 28, "recipeDetails": "150g süzme yoğurt + 4 yk yulaf + 1 muz + tarçın: karıştır 5 dk beklet (~460 kcal, 28g protein)." }
          ],
          "updates": [
            { "taskId": "GUID", "title": null, "description": null, "category": null, "scheduledTime": "20:00", "daysOfWeek": null, "xpReward": null, "reminderMode": null, "reminderEnabled": null, "calories": null, "proteinGrams": null, "recipeDetails": null }
          ],
          "deleteTaskIds": [],
          "completeTaskIds": []
        }
        """;

        var userPrompt = $"""
        {BuildUserContext(user, existingTasks, completedTodayIds)}

        SON SOHBET:
        {historyText}{hintNote}

        KULLANICININ MESAJI:
        "{userMessage}"
        """;

        var raw = await CallLlmFastAsync(
            systemPrompt,
            userPrompt,
            maxOutputTokens: isWeeklyReq ? 6200 : 1600,
            temperature: isWeeklyReq ? 0.55 : 0.45,
            timeoutSeconds: isWeeklyReq ? 30 : 14);
        sw.Stop();

        if (!string.IsNullOrWhiteSpace(raw))
        {
            var parsed = TryParseCoachDecision(raw, user.DefaultReminderMode, sw.ElapsedMilliseconds);
            if (parsed is not null)
            {
                // Guard: if weekly plan was requested and proposed, ensure it actually has distinct days (not all "1,2,3,4,5,6,7")
                if (parsed.Intent == "propose_program" && (parsed.ProgramType == "weekly" || isWeeklyReq))
                {
                    var distinctSingleDays = parsed.Tasks
                        .Where(t => t.DaysOfWeek.Length == 1 && char.IsDigit(t.DaysOfWeek[0]))
                        .Select(t => t.DaysOfWeek)
                        .Distinct()
                        .Count();

                    if (distinctSingleDays >= 5)
                    {
                        return parsed with { ProgramType = "weekly", ReplaceExisting = true };
                    }
                    _logger.LogWarning("Weekly LLM output lacked distinct per-day tasks ({Count} days); using distinct 7-day nutrition fallback.", distinctSingleDays);
                }
                else
                {
                    return parsed;
                }
            }
        }

        // Smart offline fallback that still respects the user's actual intent (and approved ingredients!)
        return BuildSmartOfflineDecision(user, existingTasks, userMessage, hintMode, sw.ElapsedMilliseconds, cleanIngredients);
    }

    public async Task<AiProgramGenerationResult> GenerateProgramAsync(
        User user,
        List<HabitTask> existingTasks,
        string userPrompt,
        string programType)
    {
        var decision = await ProcessCoachMessageAsync(
            user,
            existingTasks,
            [],
            [],
            userPrompt,
            hintMode: string.Equals(programType, "weekly", StringComparison.OrdinalIgnoreCase) ? "weekly" : "daily");

        if (decision.Tasks.Count > 0)
        {
            return new AiProgramGenerationResult(
                decision.Reply,
                string.IsNullOrWhiteSpace(decision.ProgramTitle) ? "Kişisel AI Programı" : decision.ProgramTitle,
                decision.Tasks,
                decision.IsOfflineFallback);
        }

        return BuildSmartFallbackProgram(user, userPrompt, string.Equals(programType, "weekly", StringComparison.OrdinalIgnoreCase));
    }

    public async Task<(string Comment, bool IsOfflineFallback)> GetHealthCommentAsync(User user)
    {
        var evo = _evolution.Calculate(user);
        var systemPrompt = "Sen profesyonel ve net bir Türkçe yaşam ve performans koçusun. Boy, kilo, yaş, cinsiyet, VKİ ve aktivite düzeyine göre 3-4 kısa cümlelik uygulanabilir değerlendirme yaz. Tıbbi teşhis koyma, markdown veya emoji kullanma.";
        var userMsg = BuildUserContext(user, []) + "\nBu bilgilere göre kişisel değerlendirme ve günlük su/uyku/hareket önerisi yaz.";

        var raw = await CallLlmFastAsync(systemPrompt, userMsg, maxOutputTokens: 350, temperature: 0.5);
        if (!string.IsNullOrWhiteSpace(raw))
            return (raw.Trim(), false);

        var h = Math.Max(0.5, user.HeightCm / 100.0);
        var lo = 18.5 * h * h;
        var hi = 24.9 * h * h;
        var water = Math.Round(user.WeightKg * 0.033, 1);

        string weightNote;
        if (user.WeightKg < lo)
            weightNote = $"VKİ değerin {evo.Bmi:F1}; boyuna göre ideal aralık yaklaşık {lo:F0}–{hi:F0} kg. Dengeli protein ağırlıklı beslenme ve progresif kuvvet çalışmasıyla sağlıklı kütle kazanımına odaklanabilirsin.";
        else if (user.WeightKg <= hi)
            weightNote = $"VKİ değerin {evo.Bmi:F1}; sağlıklı aralıktasın ({lo:F0}–{hi:F0} kg). Mevcut formunu koruyup aerobik kapasite ve kas dayanıklılığını yukarı taşıyabilirsin.";
        else
            weightNote = $"VKİ değerin {evo.Bmi:F1}; sağlıklı aralığın üst sınırı yaklaşık {hi:F0} kg. Sürdürülebilir kalori dengesi ve düzenli tempolu yürüyüşle haftada 0,3–0,5 kg ilerleme sağlıklı ve kalıcıdır.";

        var text = $"{weightNote} Günlük hedefin yaklaşık {water:F1} litre su, 7–8 saat düzenli uyku ({user.SleepTime}–{user.WakeUpTime}) ve 8.000+ adım olmalı. Bu genel bir rehberdir; tıbbi konular için uzman görüşü al.";
        return (text, true);
    }

    public async Task<AiConnectionTestResult> TestConnectionAsync()
    {
        var provider = await GetEffectiveSettingAsync("AiSettings:Provider", "GeminiInteractions");
        var model = await GetEffectiveSettingAsync("AiSettings:Model", "gemini-3-flash-preview");
        var apiKey = await GetEffectiveApiKeyAsync();

        if (string.IsNullOrWhiteSpace(apiKey))
            return new AiConnectionTestResult(false, provider, model, 0, "API anahtarı tanımlı değil.");

        var sw = Stopwatch.StartNew();
        var raw = await CallLlmFastAsync(
            "Kısa test yanıtı ver.",
            "Sadece 'Tricy AI bağlantısı aktif.' yaz.",
            maxOutputTokens: 60,
            temperature: 0.2);
        sw.Stop();

        if (string.IsNullOrWhiteSpace(raw))
            return new AiConnectionTestResult(false, provider, model, sw.ElapsedMilliseconds, "API yanıt vermedi veya kimlik doğrulama başarısız oldu.");

        var preview = raw.Trim();
        if (preview.Length > 120) preview = preview[..120] + "...";
        return new AiConnectionTestResult(true, provider, model, sw.ElapsedMilliseconds, preview);
    }

    /// <summary>
    /// Fast LLM invocation with minimal thinking overhead, tight per-attempt timeout (12s),
    /// and automatic failover to fast Flash models on 503 / 429 / timeout.
    /// </summary>
    private async Task<string?> CallLlmFastAsync(
        string systemPrompt,
        string userPrompt,
        int maxOutputTokens = 1200,
        double temperature = 0.5,
        int timeoutSeconds = 14)
    {
        var apiKey = await GetEffectiveApiKeyAsync();
        if (string.IsNullOrWhiteSpace(apiKey))
            return null;

        var provider = await GetEffectiveSettingAsync("AiSettings:Provider", "GeminiInteractions");
        var configuredModel = await GetEffectiveSettingAsync("AiSettings:Model", "gemini-3-flash-preview");
        var baseUrl = await GetEffectiveSettingAsync("AiSettings:BaseUrl", "https://generativelanguage.googleapis.com/v1beta/interactions");

        if (string.Equals(provider, "GeminiInteractions", StringComparison.OrdinalIgnoreCase)
            || baseUrl.Contains("/interactions", StringComparison.OrdinalIgnoreCase))
        {
            var url = string.IsNullOrWhiteSpace(baseUrl)
                ? "https://generativelanguage.googleapis.com/v1beta/interactions"
                : baseUrl;

            // Build ordered unique model chain: configured model first, then fast fallback Flash models
            var modelsToTry = new List<string> { configuredModel };
            foreach (var fb in FastFallbackModels)
            {
                if (!modelsToTry.Contains(fb, StringComparer.OrdinalIgnoreCase))
                    modelsToTry.Add(fb);
            }

            foreach (var model in modelsToTry)
            {
                var text = await TryGeminiInteractionsAsync(url, apiKey, model, systemPrompt, userPrompt, maxOutputTokens, temperature, timeoutSeconds);
                if (!string.IsNullOrWhiteSpace(text))
                    return text;
            }
            return null;
        }

        if (string.Equals(provider, "Gemini", StringComparison.OrdinalIgnoreCase))
        {
            return await TryGeminiGenerateContentAsync(baseUrl, apiKey, configuredModel, systemPrompt, userPrompt, maxOutputTokens, temperature, timeoutSeconds);
        }

        return await TryOpenAiCompatibleAsync(baseUrl, apiKey, configuredModel, systemPrompt, userPrompt, maxOutputTokens, temperature, timeoutSeconds);
    }

    private async Task<string?> TryGeminiInteractionsAsync(
        string url,
        string apiKey,
        string model,
        string systemPrompt,
        string userPrompt,
        int maxOutputTokens,
        double temperature,
        int timeoutSeconds)
    {
        // Try minimal thinking first (0 thought tokens -> fast response!); if model rejects minimal, try low.
        foreach (var thinkingLevel in new[] { "minimal", "low" })
        {
            try
            {
                using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(timeoutSeconds));
                var payload = new
                {
                    model,
                    system_instruction = systemPrompt,
                    input = userPrompt,
                    generation_config = new
                    {
                        thinking_level = thinkingLevel,
                        temperature,
                        max_output_tokens = maxOutputTokens
                    }
                };

                using var req = new HttpRequestMessage(HttpMethod.Post, url)
                {
                    Content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json")
                };
                req.Headers.Add("x-goog-api-key", apiKey);

                using var res = await _http.SendAsync(req, cts.Token);
                var body = await res.Content.ReadAsStringAsync(cts.Token);

                if (res.IsSuccessStatusCode)
                {
                    return ExtractGeminiInteractionsText(body);
                }

                // If minimal thinking isn't supported by this model, immediately retry with "low"
                if ((int)res.StatusCode == 400 && thinkingLevel == "minimal"
                    && body.Contains("THINKING_LEVEL_MINIMAL", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                _logger.LogWarning("Gemini Interactions ({Model}) returned {Status}: {Body}", model, res.StatusCode, body);
                return null;
            }
            catch (TaskCanceledException)
            {
                _logger.LogWarning("Gemini Interactions ({Model}) timed out after {Sec}s; failing over.", model, timeoutSeconds);
                return null;
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Gemini Interactions ({Model}) call error.", model);
                return null;
            }
        }
        return null;
    }

    private async Task<string?> TryGeminiGenerateContentAsync(
        string baseUrl,
        string apiKey,
        string model,
        string systemPrompt,
        string userPrompt,
        int maxOutputTokens,
        double temperature,
        int timeoutSeconds)
    {
        try
        {
            using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(timeoutSeconds));
            var url = baseUrl.Contains("generativelanguage.googleapis.com", StringComparison.OrdinalIgnoreCase)
                ? $"{baseUrl}?key={apiKey}"
                : $"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={apiKey}";

            var payload = new
            {
                system_instruction = new { parts = new[] { new { text = systemPrompt } } },
                contents = new[] { new { role = "user", parts = new[] { new { text = userPrompt } } } },
                generationConfig = new { temperature, maxOutputTokens }
            };

            using var req = new HttpRequestMessage(HttpMethod.Post, url)
            {
                Content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json")
            };
            using var res = await _http.SendAsync(req, cts.Token);
            if (!res.IsSuccessStatusCode) return null;

            var body = await res.Content.ReadAsStringAsync(cts.Token);
            using var doc = JsonDocument.Parse(body);
            return doc.RootElement
                .GetProperty("candidates")[0]
                .GetProperty("content")
                .GetProperty("parts")[0]
                .GetProperty("text")
                .GetString();
        }
        catch
        {
            return null;
        }
    }

    private async Task<string?> TryOpenAiCompatibleAsync(
        string baseUrl,
        string apiKey,
        string model,
        string systemPrompt,
        string userPrompt,
        int maxOutputTokens,
        double temperature,
        int timeoutSeconds)
    {
        try
        {
            using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(timeoutSeconds));
            var payload = new
            {
                model,
                temperature,
                max_tokens = maxOutputTokens,
                messages = new[]
                {
                    new { role = "system", content = systemPrompt },
                    new { role = "user", content = userPrompt }
                }
            };

            using var req = new HttpRequestMessage(HttpMethod.Post, baseUrl)
            {
                Content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json")
            };
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);

            using var res = await _http.SendAsync(req, cts.Token);
            if (!res.IsSuccessStatusCode) return null;

            var body = await res.Content.ReadAsStringAsync(cts.Token);
            using var doc = JsonDocument.Parse(body);
            return doc.RootElement
                .GetProperty("choices")[0]
                .GetProperty("message")
                .GetProperty("content")
                .GetString();
        }
        catch
        {
            return null;
        }
    }

    private static string? ExtractGeminiInteractionsText(string body)
    {
        using var doc = JsonDocument.Parse(body);
        var root = doc.RootElement;

        if (root.TryGetProperty("steps", out var steps) && steps.ValueKind == JsonValueKind.Array)
        {
            var sb = new StringBuilder();
            foreach (var step in steps.EnumerateArray())
            {
                if (step.TryGetProperty("type", out var typeEl)
                    && string.Equals(typeEl.GetString(), "model_output", StringComparison.OrdinalIgnoreCase)
                    && step.TryGetProperty("content", out var contentEl)
                    && contentEl.ValueKind == JsonValueKind.Array)
                {
                    foreach (var part in contentEl.EnumerateArray())
                    {
                        if (part.TryGetProperty("text", out var textEl))
                        {
                            var txt = textEl.GetString();
                            if (!string.IsNullOrEmpty(txt)) sb.Append(txt);
                        }
                    }
                }
            }
            if (sb.Length > 0) return sb.ToString();
        }

        if (root.TryGetProperty("outputs", out var outputs) && outputs.ValueKind == JsonValueKind.Array)
        {
            var sb = new StringBuilder();
            foreach (var item in outputs.EnumerateArray())
            {
                if (item.TryGetProperty("text", out var textEl))
                {
                    var txt = textEl.GetString();
                    if (!string.IsNullOrEmpty(txt)) sb.Append(txt);
                }
            }
            if (sb.Length > 0) return sb.ToString();
        }

        return null;
    }

    private static AiCoachDecision? TryParseCoachDecision(string raw, string defaultReminderMode, long latencyMs)
    {
        try
        {
            var start = raw.IndexOf('{');
            var end = raw.LastIndexOf('}');
            if (start < 0 || end <= start)
            {
                // Plain text fallback if model responded conversationally without JSON wrapper
                var cleanText = raw.Trim();
                if (cleanText.Length == 0) return null;
                return new AiCoachDecision("chat", cleanText, "daily", "", false, [], [], [], [], false, latencyMs);
            }

            var json = raw[start..(end + 1)];
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;

            var intent = (root.TryGetProperty("intent", out var iEl) ? iEl.GetString() : "chat")?.Trim().ToLowerInvariant() ?? "chat";
            var reply = root.TryGetProperty("reply", out var rEl) ? rEl.GetString()?.Trim() ?? "" : "";
            var progType = (root.TryGetProperty("programType", out var ptEl) ? ptEl.GetString() : "daily")?.Trim().ToLowerInvariant() == "weekly" ? "weekly" : "daily";
            var progTitle = root.TryGetProperty("programTitle", out var tEl) ? tEl.GetString()?.Trim() ?? "" : "";
            var replaceExisting = root.TryGetProperty("replaceExisting", out var reEl) && reEl.ValueKind == JsonValueKind.True;

            var tasks = new List<ProposedTaskItem>();
            if (root.TryGetProperty("tasks", out var tasksEl) && tasksEl.ValueKind == JsonValueKind.Array)
            {
                foreach (var item in tasksEl.EnumerateArray())
                {
                    var taskTitle = item.TryGetProperty("title", out var tt) ? tt.GetString() : null;
                    if (string.IsNullOrWhiteSpace(taskTitle)) continue;
                    var desc = item.TryGetProperty("description", out var d) ? d.GetString() ?? "" : "";
                    var cat = InputValidator.NormalizeCategory(item.TryGetProperty("category", out var c) ? c.GetString() : null);
                    var time = InputValidator.NormalizeTime(item.TryGetProperty("scheduledTime", out var st) ? st.GetString() : null);
                    var days = InputValidator.NormalizeDays(item.TryGetProperty("daysOfWeek", out var dw) ? dw.GetString() : null);
                    var xp = item.TryGetProperty("xpReward", out var x) && x.TryGetInt32(out var xv) ? Math.Clamp(xv, 10, 100) : 25;
                    var rMode = InputValidator.NormalizeReminderMode(
                        item.TryGetProperty("reminderMode", out var rm) ? rm.GetString() : null,
                        defaultReminderMode);
                    int? calories = item.TryGetProperty("calories", out var calEl) && calEl.ValueKind == JsonValueKind.Number && calEl.TryGetInt32(out var cv) && cv > 0
                        ? Math.Clamp(cv, 10, 5000)
                        : null;
                    int? protein = item.TryGetProperty("proteinGrams", out var prEl) && prEl.ValueKind == JsonValueKind.Number && prEl.TryGetInt32(out var pv) && pv > 0
                        ? Math.Clamp(pv, 1, 300)
                        : null;
                    string? recipe = item.TryGetProperty("recipeDetails", out var recEl) && recEl.ValueKind == JsonValueKind.String
                        ? InputValidator.SanitizeText(recEl.GetString(), 1200)
                        : null;
                    if (string.IsNullOrWhiteSpace(recipe)) recipe = null;

                    tasks.Add(new ProposedTaskItem(
                        InputValidator.SanitizeText(taskTitle, 180),
                        InputValidator.SanitizeText(desc, 400),
                        cat, time, days, xp, rMode,
                        calories, protein, recipe));
                }
            }

            var updates = new List<AiTaskUpdateInstruction>();
            if (root.TryGetProperty("updates", out var updEl) && updEl.ValueKind == JsonValueKind.Array)
            {
                foreach (var u in updEl.EnumerateArray())
                {
                    var idRaw = u.TryGetProperty("taskId", out var idEl) ? idEl.GetString() : null;
                    if (!Guid.TryParse(idRaw, out var tid)) continue;
                    updates.Add(new AiTaskUpdateInstruction(
                        TaskId: tid,
                        Title: u.TryGetProperty("title", out var t) && t.ValueKind == JsonValueKind.String ? t.GetString() : null,
                        Description: u.TryGetProperty("description", out var d) && d.ValueKind == JsonValueKind.String ? d.GetString() : null,
                        Category: u.TryGetProperty("category", out var c) && c.ValueKind == JsonValueKind.String ? c.GetString() : null,
                        ScheduledTime: u.TryGetProperty("scheduledTime", out var st) && st.ValueKind == JsonValueKind.String ? st.GetString() : null,
                        DaysOfWeek: u.TryGetProperty("daysOfWeek", out var dw) && dw.ValueKind == JsonValueKind.String ? dw.GetString() : null,
                        XpReward: u.TryGetProperty("xpReward", out var xp) && xp.TryGetInt32(out var xv) ? xv : null,
                        ReminderMode: u.TryGetProperty("reminderMode", out var rm) && rm.ValueKind == JsonValueKind.String ? rm.GetString() : null,
                        ReminderEnabled: u.TryGetProperty("reminderEnabled", out var re) && (re.ValueKind == JsonValueKind.True || re.ValueKind == JsonValueKind.False) ? re.GetBoolean() : null,
                        Calories: u.TryGetProperty("calories", out var uCal) && uCal.ValueKind == JsonValueKind.Number && uCal.TryGetInt32(out var ucv) ? ucv : null,
                        ProteinGrams: u.TryGetProperty("proteinGrams", out var uPr) && uPr.ValueKind == JsonValueKind.Number && uPr.TryGetInt32(out var upv) ? upv : null,
                        RecipeDetails: u.TryGetProperty("recipeDetails", out var uRec) && uRec.ValueKind == JsonValueKind.String ? uRec.GetString() : null
                    ));
                }
            }

            var deleteIds = ParseGuidList(root, "deleteTaskIds");
            var completeIds = ParseGuidList(root, "completeTaskIds");

            // Sanity guards
            if (intent == "propose_program" && tasks.Count == 0) intent = "chat";
            if (intent == "add_tasks" && tasks.Count == 0) intent = "chat";
            if (intent == "update_tasks" && updates.Count == 0) intent = "chat";
            if (intent == "delete_tasks" && deleteIds.Count == 0) intent = "chat";
            if (intent == "complete_tasks" && completeIds.Count == 0) intent = "chat";

            if (string.IsNullOrWhiteSpace(reply))
                reply = "İsteğini işledim.";

            return new AiCoachDecision(
                intent, reply, progType, progTitle, replaceExisting,
                tasks, updates, deleteIds, completeIds, false, latencyMs);
        }
        catch
        {
            return null;
        }
    }

    private static List<Guid> ParseGuidList(JsonElement root, string prop)
    {
        var list = new List<Guid>();
        if (root.TryGetProperty(prop, out var el) && el.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in el.EnumerateArray())
            {
                if (item.ValueKind == JsonValueKind.String && Guid.TryParse(item.GetString(), out var g))
                    list.Add(g);
            }
        }
        return list;
    }

    private static bool IsExplicitClearAllRequest(string message)
    {
        var q = message.ToLowerInvariant().Trim();
        bool hasScope = q.Contains("tüm") || q.Contains("bütün") || q.Contains("hepsini") || q.Contains("her şeyi") || q.Contains("programı");
        bool hasVerb = q.Contains("temizle") || q.Contains("sil") || q.Contains("sıfırla") || q.Contains("kaldır") || q.Contains("boşalt");
        bool isSingle = q.Contains("yeni") || q.Contains("yerine") || q.Contains("oluştur") || q.Contains("hazırla") || q.Contains("yap");
        return hasScope && hasVerb && !isSingle;
    }

    private AiCoachDecision BuildSmartOfflineDecision(
        User user,
        List<HabitTask> existingTasks,
        string message,
        string? hintMode,
        long latencyMs,
        List<string>? approvedIngredients = null)
    {
        var q = message.ToLowerInvariant();
        if (IsExplicitClearAllRequest(message))
        {
            return new AiCoachDecision(
                "clear_all_tasks",
                $"Programındaki tüm aktif görevler ({existingTasks.Count} görev) temizlendi.",
                "daily", "", false, [], [], [], [], true, latencyMs);
        }

        bool wantsProgram = hintMode is "daily" or "weekly"
            || (approvedIngredients is { Count: > 0 })
            || q.Contains("program") || q.Contains("plan hazır") || q.Contains("plan yap")
            || q.Contains("plan çıkar") || q.Contains("plan oluştur") || q.Contains("rutin hazır");

        if (wantsProgram)
        {
            var isWeekly = IsWeeklyPlanRequest(message, hintMode) || (approvedIngredients is { Count: > 0 });
            var fb = BuildSmartFallbackProgram(user, message, isWeekly, approvedIngredients);
            return new AiCoachDecision(
                "propose_program",
                fb.Reply,
                isWeekly ? "weekly" : "daily",
                fb.ProgramTitle,
                isWeekly || q.Contains("sil") || q.Contains("değiştir") || q.Contains("yerine"),
                fb.Tasks, [], [], [], true, latencyMs);
        }

        return new AiCoachDecision(
            "chat",
            BuildSmartChatFallback(user, message),
            "daily", "", false, [], [], [], [], true, latencyMs);
    }

    private string BuildSmartChatFallback(User user, string message)
    {
        var evo = _evolution.Calculate(user);
        var q = message.ToLowerInvariant();
        var water = Math.Round(user.WeightKg * 0.033, 1);

        if (q.Contains("su") || q.Contains("hidrasyon"))
            return $"{user.Name}, kilon ({user.WeightKg:F0} kg) baz alındığında günlük ideal su hedefin yaklaşık {water:F1} litre. Uyanınca 1 büyük bardak ve her ana öğünden önce 1 bardak içmek hedefe kolayca ulaşmanı sağlar.";

        if (q.Contains("uyku") || q.Contains("uyuyam") || q.Contains("yorgun"))
            return $"Uyku düzenin ({user.SleepTime}–{user.WakeUpTime}) için yatmadan 60 dakika önce ekran ışığını azaltmanı ve saat 15:00 sonrası kafeini kesmeni öneririm.";

        if (q.Contains("kilo") || q.Contains("beslen") || q.Contains("protein"))
            return $"VKİ değerin {evo.Bmi:F1} ({evo.BmiCategory}). \"{user.PrimaryGoal}\" hedefin için her öğünde kaliteli protein ve lif dengesi kurup akşam öğününü uykudan 3 saat önce bitirmen en sürdürülebilir yaklaşımdır.";

        return $"Şu an canlı AI sunucusunda geçici yoğunluk var. Yine de günlük veya haftalık program hazırlayabilir, tüm görevlerini temizleyebilir ya da profiline göre rutin önerebilirim — ne yapmak istediğini yazman yeterli.";
    }

    private AiProgramGenerationResult BuildSmartFallbackProgram(
        User user,
        string prompt,
        bool isWeekly,
        List<string>? approvedIngredients = null)
    {
        var evo = _evolution.Calculate(user);
        var (targetKcal, targetProtein) = EstimateDailyTargets(user);
        var wakeHour = ParseHour(user.WakeUpTime, 7);
        var sleepHour = ParseHour(user.SleepTime, 23);
        var mode = user.DefaultReminderMode;

        string Morning(int offsetMin) => FormatTime(wakeHour, offsetMin);
        string Midday(int h, int m = 0) => FormatTime(Math.Clamp(h, wakeHour + 2, Math.Max(wakeHour + 3, sleepHour - 2)), m);
        string Evening(int beforeSleepMin) => FormatTime(sleepHour, -beforeSleepMin);

        var breakfastTime = Morning(40);
        var lunchTime = Midday(13, 0);
        var workoutTime = Midday(18, 0);
        var dinnerTime = Evening(200);

        // Scale meal macros gently to user's personal calorie target (base plan ~1900 kcal)
        double scale = Math.Clamp(targetKcal / 1900.0, 0.78, 1.38);
        int Kcal(int baseVal) => (int)(Math.Round(baseVal * scale / 10.0) * 10);
        int Prot(int baseVal) => Math.Max(10, (int)Math.Round(baseVal * scale));

        if (isWeekly)
        {
            // Check which optional/budget ingredients the user approved (if no list supplied, use balanced defaults)
            var joined = approvedIngredients is { Count: > 0 }
                ? string.Join(" | ", approvedIngredients).ToLowerInvariant()
                : "yumurta tavuk kıyma ton mercimek nohut yoğurt lor beyaz peynir süt yulaf bulgur ekmek patates domates salatalık biber ıspanak muz elma zeytinyağı badem fıstık";
            bool Has(params string[] keys) => keys.Any(k => joined.Contains(k));

            var hasChicken = Has("tavuk");
            var hasMince = Has("kıyma", "kiyma", "et");
            var hasTuna = Has("ton");
            var hasEgg = Has("yumurta");
            var hasOats = Has("yulaf");
            var hasBanana = Has("muz");
            var hasPeanut = Has("fıstık", "fistik");
            var hasSalmon = Has("somon", "uskumru", "balık", "balik");
            var hasAvocado = Has("avokado");

            var p1Title = hasOats && hasBanana ? "Yulaflı Muzlu Yoğurt Kasesi" : "Tarçınlı Yoğurt ve Lor Kasesi";
            var p1Rec = hasOats && hasBanana
                ? $"150g yoğurt + 4 yk yulaf + 1 muz + tarçın: kasede karıştır 5 dk beklet. Ortalama ~{Kcal(450)} kcal, {Prot(24)}g protein."
                : $"150g yoğurt + 4 yk lor + doğranmış mevsim meyvesi + tarçın: kasede karıştır. Ortalama ~{Kcal(410)} kcal, {Prot(28)}g protein.";

            var l1Title = hasTuna ? "Ton Balıklı Nohut Kasesi" : "Nohutlu Yoğurtlu Salata Kasesi";
            var l1Rec = hasTuna
                ? $"1 kutu light ton balığı + 5 yk haşlanmış nohut + domates + yeşillik + 1 tk zeytinyağı + limon: karıştır. Ortalama ~{Kcal(600)} kcal, {Prot(43)}g protein."
                : $"6 yk haşlanmış nohut + 150g yoğurt + 3 yk lor + domates + salatalık + 1 tk zeytinyağı + sumak: karıştır. Ortalama ~{Kcal(560)} kcal, {Prot(32)}g protein.";

            var d1Title = hasChicken ? "Tavuklu Lorlu Salata Kasesi" : "Mercimekli Beyaz Peynirli Kase";
            var d1Rec = hasChicken
                ? $"160g tavuk göğsü + 3 yk lor peyniri + domates + salatalık + yeşillik + pul biber + limon: karıştır. Ortalama ~{Kcal(540)} kcal, {Prot(46)}g protein."
                : $"6 yk haşlanmış yeşil mercimek + 80g beyaz peynir + domates + biber + 1 tk zeytinyağı + limon: karıştır. Ortalama ~{Kcal(520)} kcal, {Prot(31)}g protein.";

            var b2Title = hasPeanut && hasOats ? "Fıstık Ezmeli Yulaf Karışımı" : "Lorlu Beyaz Peynirli Tost Tabağı";
            var b2Rec = hasPeanut && hasOats
                ? $"200ml süt/yoğurt + 4 yk yulaf + 1 yk fıstık ezmesi + yarım muz: karıştırıp 5 dk beklet. Ortalama ~{Kcal(470)} kcal, {Prot(25)}g protein."
                : $"2 dilim tam buğday ekmek + 4 yk lor + 40g beyaz peynir + domates + biber + kekik: tost veya soğuk sandviç yap. Ortalama ~{Kcal(440)} kcal, {Prot(27)}g protein.";

            var l5Title = hasMince ? "Pratik Tava Kıymalı Patates Kasesi" : (hasChicken ? "Baharatlı Tavuklu Patates Kasesi" : "Mercimekli Patates Yoğurt Kasesi");
            var l5Rec = hasMince
                ? $"125g yağsız dana kıyma (tuz+kimyon ile tavada 6 dk) + 1 orta haşlanmış/tava patates + 3 yk yoğurt + domates: birleştir. Ortalama ~{Kcal(620)} kcal, {Prot(40)}g protein."
                : hasChicken
                    ? $"160g küp tavuk göğsü + 1 orta patates + 3 yk yoğurt + köz/tava biber: tavada 8 dk çevirip yoğurtla birleştir. Ortalama ~{Kcal(600)} kcal, {Prot(44)}g protein."
                    : $"6 yk haşlanmış mercimek + 1 orta patates + 150g yoğurt + pul biber + nane: karıştır. Ortalama ~{Kcal(560)} kcal, {Prot(28)}g protein.";

            var d5Title = hasSalmon ? "Somonlu Roka ve Bulgur Kasesi" : (hasMince ? "Kıymalı Ispanaklı Yoğurt Tavası" : "Peynirli Ispanaklı Bulgur Kasesi");
            var d5Rec = hasSalmon
                ? $"150g fırın/tava somon + bol yeşillik + 4 yk bulgur + domates + limon + 1 tk zeytinyağı. Ortalama ~{Kcal(570)} kcal, {Prot(40)}g protein."
                : hasMince
                    ? $"125g dana kıyma + 2 avuç ıspanak + 1 domates + 3 yk yoğurt: tavada 8 dk pişirip yoğurtla servis et. Ortalama ~{Kcal(540)} kcal, {Prot(37)}g protein."
                    : $"2 avuç ıspanak + 80g beyaz peynir + 4 yk haşlanmış bulgur + 1 tk zeytinyağı + sarımsaklı yoğurt. Ortalama ~{Kcal(510)} kcal, {Prot(29)}g protein.";

            var b5Title = hasAvocado && hasEgg ? "Avokadolu Yumurtalı Tost" : (hasEgg ? "Lorlu Yumurtalı Tost" : "Peynirli Domatesli Tam Buğday Tost");
            var b5Rec = hasAvocado && hasEgg
                ? $"2 dilim tam buğday ekmek + 2 yumurta + yarım avokado + 2 yk lor + pul biber: 5 dk hazırla. Ortalama ~{Kcal(490)} kcal, {Prot(28)}g protein."
                : hasEgg
                    ? $"2 dilim tam buğday ekmek + 2 haşlanmış yumurta + 3 yk lor + domates + kekik: 5 dk hazırla. Ortalama ~{Kcal(460)} kcal, {Prot(29)}g protein."
                    : $"2 dilim tam buğday ekmek + 70g beyaz peynir + domates + salatalık + 1 tk zeytinyağı. Ortalama ~{Kcal(430)} kcal, {Prot(22)}g protein.";

            var tasks = new List<ProposedTaskItem>
            {
                // DAY 1 — Pazartesi
                new(p1Title, "5 dakikada lifli ve tok tutan kahvaltı", "Beslenme", breakfastTime, "1", 25, mode, Kcal(450), Prot(25), p1Rec),
                new(l1Title, "Pişirmeden pratik yüksek proteinli öğle", "Beslenme", lunchTime, "1", 25, mode, Kcal(600), Prot(40), l1Rec),
                new("Üst Vücut Kuvvet (35 dk)", "Pazartesi itiş-çekiş ve gövde temeli", "Spor", workoutTime, "1", 35, mode,
                    null, null, "Isınma 5 dk + 4x12 şınav (veya eğimli şınav) + 4x15 plank omuz dokunuşu + 3x12 ters dip (sandalye) + 3x45 sn plank."),
                new(d1Title, "Hafif ama kas onarımını destekleyen akşam", "Beslenme", dinnerTime, "1", 25, mode, Kcal(540), Prot(42), d1Rec),

                // DAY 2 — Salı
                new(b2Title, "Hızlı enerji veren pratik Salı kahvaltısı", "Beslenme", breakfastTime, "2", 25, mode, Kcal(460), Prot(26), b2Rec),
                new(hasChicken ? "Tavuklu Yoğurtlu Bulgur Kasesi" : "Nohutlu Yoğurtlu Bulgur Kasesi", "Temiz karbonhidrat ve protein dengesi", "Beslenme", lunchTime, "2", 25, mode,
                    Kcal(620), Prot(hasChicken ? 44 : 28),
                    hasChicken
                        ? $"150g tavuk göğsü + 6 yk haşlanmış bulgur + 3 yk yoğurt + salatalık + nane + 1 tk zeytinyağı: karıştır. Ortalama ~{Kcal(620)} kcal, {Prot(44)}g protein."
                        : $"6 yk haşlanmış bulgur + 5 yk nohut + 150g yoğurt + salatalık + nane + 1 tk zeytinyağı: karıştır. Ortalama ~{Kcal(590)} kcal, {Prot(28)}g protein."),
                new("Tempolu Yürüyüş ve İnterval (35 dk)", "Salı yağ yakım ve aerobik kapasite", "Spor", workoutTime, "2", 35, mode,
                    null, null, "5 dk rahat tempo + 25 dk (2 dk hızlı / 1 dk orta tempo interval) yürüyüş veya hafif koşu + 5 dk soğuma."),
                new("Sebzeli Beyaz Peynirli Omlet", "5 dakikada tavada doyurucu akşam", "Beslenme", dinnerTime, "2", 25, mode,
                    Kcal(510), Prot(35), $"3 yumurta + 60g beyaz peynir + 1 biber + 1 avuç ıspanak + 1 tk zeytinyağı: tavada 5 dk pişir, yanında domates/yeşillik. Ortalama ~{Kcal(510)} kcal, {Prot(35)}g protein."),

                // DAY 3 — Çarşamba
                new(hasOats && hasBanana ? "Lorlu Yulaflı Muzlu Pankek" : "Domatesli Biberli Lor Omleti", "Rafine şekersiz pratik tava kahvaltısı", "Beslenme", breakfastTime, "3", 25, mode,
                    Kcal(470), Prot(29),
                    hasOats && hasBanana
                        ? $"2 yumurta + 1 ezilmiş muz + 4 yk yulaf + 2 yk lor + tarçın: çatalla çırp, tavada 2'şer dk pişir. Ortalama ~{Kcal(470)} kcal, {Prot(29)}g protein."
                        : $"2 yumurta + 4 yk lor + 1 domates + 1 biber + 1 dilim tam buğday ekmek: tavada 5 dk pişir. Ortalama ~{Kcal(450)} kcal, {Prot(28)}g protein."),
                new(hasChicken ? "Tavuklu Tam Buğday Dürüm/Sandviç" : "Peynirli Yeşillikli Tam Buğday Sandviç", "Taşıması kolay dengeli öğle", "Beslenme", lunchTime, "3", 25, mode,
                    Kcal(580), Prot(hasChicken ? 40 : 28),
                    hasChicken
                        ? $"2 dilim tam buğday ekmek/lavaş + 140g tavuk + 2 yk yoğurt + domates + salatalık + yeşillik: katmanla. Ortalama ~{Kcal(580)} kcal, {Prot(40)}g protein."
                        : $"2 dilim tam buğday ekmek + 80g beyaz peynir + 3 yk lor + domates + salatalık + yeşillik. Ortalama ~{Kcal(530)} kcal, {Prot(28)}g protein."),
                new("Alt Vücut ve Core (35 dk)", "Çarşamba bacak kuvveti ve gövde stabilitesi", "Spor", workoutTime, "3", 35, mode,
                    null, null, "Isınma 5 dk + 4x15 squat + 3x12 lunge (her bacak) + 4x15 glute bridge + 3x30 sn yan plank + 3x20 dead bug."),
                new("Mercimekli Yoğurtlu Salata Kasesi", "Ekonomik bitkisel protein ve yüksek lif", "Beslenme", dinnerTime, "3", 25, mode,
                    Kcal(530), Prot(31), $"6 yk haşlanmış yeşil mercimek + 150g yoğurt + 3 yk bulgur + domates + yeşillik + sumak + 1 tk zeytinyağı: karıştır. Ortalama ~{Kcal(530)} kcal, {Prot(31)}g protein."),

                // DAY 4 — Perşembe
                new("Elmalı Tarçınlı Yoğurt Kasesi", "Sindirim dostu pratik soğuk karışım", "Beslenme", breakfastTime, "4", 25, mode,
                    Kcal(430), Prot(23), $"150g yoğurt + 3 yk lor + 4 yk yulaf + 1 doğranmış elma + tarçın: kasede karıştır 5 dk beklet. Ortalama ~{Kcal(430)} kcal, {Prot(23)}g protein."),
                new(hasChicken ? "Nohutlu Baharatlı Tavuk Kasesi" : "Nohutlu Mercimekli Protein Kasesi", "Pratik yüksek protein karışımı", "Beslenme", lunchTime, "4", 25, mode,
                    Kcal(610), Prot(hasChicken ? 44 : 30),
                    hasChicken
                        ? $"140g tavuk + 5 yk haşlanmış nohut + 2 yk yoğurt + domates + biber + kimyon: karıştır. Ortalama ~{Kcal(610)} kcal, {Prot(44)}g protein."
                        : $"5 yk nohut + 5 yk yeşil mercimek + 3 yk lor + domates + biber + 1 tk zeytinyağı + limon: karıştır. Ortalama ~{Kcal(580)} kcal, {Prot(30)}g protein."),
                new("Mobilite, Esneme ve 8.000 Adım", "Perşembe aktif toparlanma ve eklem açma", "Sağlık", workoutTime, "4", 30, mode,
                    null, null, "Gün içi 8.000 adım hedefini tamamla + akşam 15 dk kalça, omuz ve omurga mobilite akışı."),
                new(hasTuna ? "Ton Balıklı Yoğurtlu Patates Salatası" : "Yumurtalı Yoğurtlu Patates Salatası", "10 dakikada doyurucu akşam kasesi", "Beslenme", dinnerTime, "4", 25, mode,
                    Kcal(560), Prot(hasTuna ? 40 : 28),
                    hasTuna
                        ? $"1 orta haşlanmış patates + 1 kutu light ton balığı + 3 yk yoğurt + salatalık + yeşillik + limon: karıştır. Ortalama ~{Kcal(560)} kcal, {Prot(40)}g protein."
                        : $"1 orta haşlanmış patates + 2 haşlanmış yumurta + 3 yk yoğurt + 3 yk lor + yeşillik + limon: karıştır. Ortalama ~{Kcal(530)} kcal, {Prot(28)}g protein."),

                // DAY 5 — Cuma
                new(b5Title, "Dengeli yağ ve yüksek proteinli başlangıç", "Beslenme", breakfastTime, "5", 25, mode, Kcal(470), Prot(29), b5Rec),
                new(l5Title, "Hızlı tava ve temiz karbonhidrat kasesi", "Beslenme", lunchTime, "5", 25, mode, Kcal(610), Prot(41), l5Rec),
                new("Full Body Kondisyon (40 dk)", "Cuma tam vücut metabolik seans", "Spor", workoutTime, "5", 40, mode,
                    null, null, "4 tur döngü (tur arası 90 sn): 12 squat + 10 şınav + 20 mountain climber + 12 ters lunge + 30 sn plank + 25 jumping jack."),
                new(d5Title, "Dengeli ve doyurucu Cuma akşamı", "Beslenme", dinnerTime, "5", 25, mode, Kcal(540), Prot(37), d5Rec),

                // DAY 6 — Cumartesi
                new("Tarçınlı Lor ve Meyve Kasesi", "Hafta sonu tatlı isteğini kesen fit karışım", "Beslenme", breakfastTime, "6", 25, mode,
                    Kcal(440), Prot(28), $"150g lor peyniri + 3 yk yoğurt + 1 doğranmış elma veya muz + 2 yk yulaf + bol tarçın: kasede karıştır. Ortalama ~{Kcal(440)} kcal, {Prot(28)}g protein."),
                new("Peynirli Yumurtalı Ispanak Tavası", "Tek tavada 8 dakikada yüksek protein", "Beslenme", lunchTime, "6", 25, mode,
                    Kcal(570), Prot(39), $"3 yumurta + 80g beyaz peynir + 2 avuç ıspanak + 1 domates + 1 dilim tam buğday ekmek: tavada 7 dk pişir. Ortalama ~{Kcal(570)} kcal, {Prot(39)}g protein."),
                new("Açık Hava Yürüyüş veya Bisiklet (45 dk)", "Cumartesi dış mekan dayanıklılık", "Spor", workoutTime, "6", 35, mode,
                    null, null, "Açık havada 45 dk kesintisiz orta-hızlı tempo yürüyüş, koşu veya bisiklet + 5 dk esneme."),
                new(hasChicken ? "Cacıklı Tavuklu Yeşil Salata" : "Cacıklı Mercimekli Yeşil Salata", "Hafif ve sindirimi kolay Cumartesi akşamı", "Beslenme", dinnerTime, "6", 25, mode,
                    Kcal(520), Prot(hasChicken ? 44 : 29),
                    hasChicken
                        ? $"160g tavuk göğsü + 150g cacık kıvamında yoğurt (salatalık+nane) + yeşillik + 1 tk zeytinyağı: karıştır. Ortalama ~{Kcal(520)} kcal, {Prot(44)}g protein."
                        : $"6 yk yeşil mercimek + 150g cacık kıvamında yoğurt (salatalık+nane) + 3 yk lor + yeşillik: karıştır. Ortalama ~{Kcal(500)} kcal, {Prot(29)}g protein."),

                // DAY 7 — Pazar
                new("Menemen Stil Protein Tava", "Pazar sabahına uygun pratik sıcak kahvaltı", "Beslenme", breakfastTime, "7", 25, mode,
                    Kcal(470), Prot(31), $"3 yumurta + 2 rendelenmiş domates + 2 yeşil biber + 50g lor peyniri + 1 dilim tam buğday ekmek: tavada 6 dk pişir. Ortalama ~{Kcal(470)} kcal, {Prot(31)}g protein."),
                new(hasChicken ? "Tavada Baharatlı Tavuk ve Yoğurtlu Bulgur" : "Yoğurtlu Nohutlu Bulgur Tabağı", "Pazar öğle için temiz ve lezzetli tabak", "Beslenme", lunchTime, "7", 25, mode,
                    Kcal(610), Prot(hasChicken ? 45 : 30),
                    hasChicken
                        ? $"160g baharatlı tavuk göğsü + 5 yk haşlanmış bulgur + 3 yk yoğurt + domates + biber. Ortalama ~{Kcal(610)} kcal, {Prot(45)}g protein."
                        : $"6 yk bulgur + 6 yk nohut + 150g yoğurt + domates + biber + pul biber + kekik. Ortalama ~{Kcal(580)} kcal, {Prot(30)}g protein."),
                new("Haftalık Değerlendirme ve Hafif Esneme", "Pazar zihin boşaltma ve yeni haftaya hazırlık", "Odak", workoutTime, "7", 30, mode,
                    null, null, "10 dk tüm vücut rahatlatıcı esneme + 10 dk önümüzdeki haftanın malzeme ve saat kontrolü."),
                new("Lorlu Domatesli Akdeniz Kasesi", "Pazar akşamını hafif kapatan pratik karışım", "Beslenme", dinnerTime, "7", 25, mode,
                    Kcal(480), Prot(32), $"140g lor/çökelek + 1 haşlanmış yumurta + domates + salatalık + yeşillik + 1 tk zeytinyağı + kekik + limon: karıştır. Ortalama ~{Kcal(480)} kcal, {Prot(32)}g protein."),
            };

            var ingNote = approvedIngredients is { Count: > 0 }
                ? $"Onayladığın {approvedIngredients.Count} malzemeye göre"
                : $"Profiline göre (VKİ {evo.Bmi:F1})";
            var reply = $"{ingNote} günlük ~{targetKcal} kcal / ~{targetProtein}g protein hedefiyle Pazartesi'den Pazar'a her günü farklı, 5-10 dakikalık pratik karışım yemek tarifli 7 günlük program hazırladım. Yukarıdan gün gün filtreleyip inceleyebilir ve onaylayabilirsin.";
            return new AiProgramGenerationResult(reply, "7 Günlük Bütçe & Malzeme Odaklı Plan", tasks, true);
        }

        // Daily fallback with practical meal recipes + workout
        var dailyTasks = new List<ProposedTaskItem>
        {
            new("Yulaflı Muzlu Yoğurt Kasesi", "Güne enerji veren pratik kahvaltı karışımı", "Beslenme", breakfastTime, "1,2,3,4,5,6,7", 25, mode,
                Kcal(460), Prot(25), $"150g süzme yoğurt + 4 yk yulaf + 1 muz + 10 çiğ badem + tarçın: kasede karıştır 5 dk beklet. Ortalama ~{Kcal(460)} kcal, {Prot(25)}g protein."),
            new("Ton Balıklı Nohut Kasesi", "5 dakikada yüksek proteinli öğle karışımı", "Beslenme", lunchTime, "1,2,3,4,5,6,7", 25, mode,
                Kcal(610), Prot(44), $"1 kutu light ton balığı + 5 yk haşlanmış nohut + domates + roka + 1 tk zeytinyağı + limon: karıştır. Ortalama ~{Kcal(610)} kcal, {Prot(44)}g protein."),
            new("35 dk Kuvvet veya Tempolu Yürüyüş", $"Hedefine ({user.PrimaryGoal}) uygun günlük aktivite", "Spor", workoutTime, "1,2,3,4,5,6,7", 35, mode,
                null, null, "5 dk ısınma + 25 dk tempolu yürüyüş veya 3 tur (12 squat + 10 şınav + 30 sn plank) + 5 dk esneme."),
            new("Tavuklu Lorlu Hafif Akşam Kasesi", "Uykudan 3 saat önce dengeli akşam öğünü", "Beslenme", dinnerTime, "1,2,3,4,5,6,7", 25, mode,
                Kcal(550), Prot(46), $"160g tavuk göğsü + 3 yk lor + bol yeşillik + salatalık + 1 tk zeytinyağı + limon: karıştır. Ortalama ~{Kcal(550)} kcal, {Prot(46)}g protein."),
        };

        var dailyReply = $"Profiline göre (~{targetKcal} kcal / ~{targetProtein}g protein hedefi) pratik karışım yemek tarifli günlük program hazırladım. İnceleyip onaylayabilirsin.";
        return new AiProgramGenerationResult(dailyReply, "Günlük Pratik Beslenme & Rutin Planı", dailyTasks, true);
    }

    private static int ParseHour(string time, int fallback)
    {
        var parts = time.Split(':');
        return parts.Length > 0 && int.TryParse(parts[0], out var h) ? Math.Clamp(h, 0, 23) : fallback;
    }

    private static string FormatTime(int baseHour, int deltaMinutes)
    {
        var totalMin = (baseHour * 60 + deltaMinutes) % (24 * 60);
        if (totalMin < 0) totalMin += 24 * 60;
        return $"{totalMin / 60:D2}:{totalMin % 60:D2}";
    }
}
