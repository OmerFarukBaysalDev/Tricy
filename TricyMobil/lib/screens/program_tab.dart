import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/recipe_detail_sheet.dart';

class ProgramTab extends StatefulWidget {
  const ProgramTab({super.key});

  @override
  State<ProgramTab> createState() => _ProgramTabState();
}

class _ProgramTabState extends State<ProgramTab> {
  int _selectedDay = DateTime.now().weekday; // Defaults to today (1..7); 0 = Tümü
  String _selectedCategory = 'Tümü';

  static const _dayLabels = [
    (1, 'Pzt', 'Pazartesi'),
    (2, 'Sal', 'Salı'),
    (3, 'Çar', 'Çarşamba'),
    (4, 'Per', 'Perşembe'),
    (5, 'Cum', 'Cuma'),
    (6, 'Cmt', 'Cumartesi'),
    (7, 'Paz', 'Pazar'),
    (0, 'Tümü', 'Tüm Hafta'),
  ];

  static const _categories = [
    'Tümü',
    'Spor',
    'Su',
    'Beslenme',
    'Uyku',
    'Odak',
    'Sağlık',
    'Genel',
  ];

  void _showTaskEditorSheet(BuildContext context, {HabitTask? existing}) {
    final user = context.read<AppState>().user;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final calCtrl =
        TextEditingController(text: existing?.calories?.toString() ?? '');
    final protCtrl =
        TextEditingController(text: existing?.proteinGrams?.toString() ?? '');
    final recipeCtrl =
        TextEditingController(text: existing?.recipeDetails ?? '');
    String category = existing?.category ?? 'Genel';
    String time = existing?.scheduledTime ?? '09:00';
    int xp = existing?.xpReward ?? 25;
    bool reminder = existing?.reminderEnabled ?? true;
    String reminderMode =
        existing?.reminderMode ?? user?.defaultReminderMode ?? 'escalate';
    final escalationMin = user?.escalationMinutes ?? 10;
    final selectedDays = existing != null
        ? existing.dayNumbers.toSet()
        : (_selectedDay > 0
            ? <int>{_selectedDay}
            : <int>{1, 2, 3, 4, 5, 6, 7});
    if (selectedDays.isEmpty) selectedDays.addAll([1, 2, 3, 4, 5, 6, 7]);

    final isEdit = existing != null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.lineStrong,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Text(
                  isEdit ? 'Görevi Düzenle' : 'Yeni Alışkanlık Ekle',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Görev Başlığı',
                    hintText: 'Ör. 20 dk sabah yürüyüşü',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama (opsiyonel)',
                    hintText: 'Kısa uygulama notu',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: calCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Kalori (kcal)',
                          hintText: 'Ör. 460',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: protCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Protein (g)',
                          hintText: 'Ör. 28',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: recipeCtrl,
                  maxLines: 3,
                  minLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Pratik Tarif / Uygulama Notu (opsiyonel)',
                    hintText:
                        'Ör. 150g yoğurt + 4 yk yulaf + 1 muz: karıştır 5 dk beklet (~450 kcal)',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final parts = time.split(':');
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(parts[0]) ?? 9,
                              minute: int.tryParse(parts[1]) ?? 0,
                            ),
                          );
                          if (picked != null) {
                            setModalState(() {
                              time =
                                  '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                            });
                          }
                        },
                        icon: const Icon(Icons.schedule_rounded,
                            color: AppColors.emeraldBright, size: 18),
                        label: Text('Saat: $time'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _categories.contains(category) &&
                                category != 'Tümü'
                            ? category
                            : 'Genel',
                        dropdownColor: AppColors.cardAlt,
                        decoration:
                            const InputDecoration(labelText: 'Kategori'),
                        items: _categories
                            .skip(1)
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) =>
                            setModalState(() => category = v ?? 'Genel'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('XP ÖDÜLÜ',
                    style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2)),
                const SizedBox(height: 8),
                Row(
                  children: [15, 25, 35, 50].map((v) {
                    final active = xp == v;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: v == 50 ? 0 : 8),
                        child: GestureDetector(
                          onTap: () => setModalState(() => xp = v),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.emeraldSurface
                                  : AppColors.cardAlt,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? AppColors.emerald
                                    : AppColors.line,
                              ),
                            ),
                            child: Text(
                              '+$v XP',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: active
                                    ? AppColors.emeraldBright
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('GÜNLER',
                        style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2)),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setModalState(() {
                            selectedDays
                              ..clear()
                              ..addAll([1, 2, 3, 4, 5, 6, 7]);
                          }),
                          style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact),
                          child: const Text('Her gün',
                              style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => setModalState(() {
                            selectedDays
                              ..clear()
                              ..addAll([1, 2, 3, 4, 5]);
                          }),
                          style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact),
                          child: const Text('Hafta içi',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _dayLabels.where((d) => d.$1 > 0).map((d) {
                    final on = selectedDays.contains(d.$1);
                    return FilterChip(
                      label: Text(d.$2),
                      selected: on,
                      selectedColor: AppColors.emeraldSurface,
                      checkmarkColor: AppColors.emeraldBright,
                      side: BorderSide(
                          color: on ? AppColors.emerald : AppColors.line),
                      labelStyle: TextStyle(
                        color: on ? AppColors.emeraldBright : AppColors.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (val) {
                        setModalState(() {
                          if (val) {
                            selectedDays.add(d.$1);
                          } else if (selectedDays.length > 1) {
                            selectedDays.remove(d.$1);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.emeraldBright,
                  title: const Text('Saatinde hatırlat',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                  value: reminder,
                  onChanged: (v) => setModalState(() => reminder = v),
                ),
                if (reminder) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'HATIRLATMA ŞEKLİ',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _ReminderModeOption(
                    title: 'Önce Bildirim → $escalationMin dk Alarm',
                    subtitle:
                        'Yaptım/Yapmadım bildirimi düşer; $escalationMin dk onaylanmazsa telefon çalar gibi alarm açılır.',
                    icon: Icons.notifications_active_rounded,
                    selected: reminderMode == 'escalate',
                    onTap: () =>
                        setModalState(() => reminderMode = 'escalate'),
                  ),
                  const SizedBox(height: 8),
                  _ReminderModeOption(
                    title: 'Doğrudan Alarm ile Bildir',
                    subtitle:
                        'Vakti geldiğinde uygulama kapalı olsa bile tam ekran çalar.',
                    icon: Icons.alarm_rounded,
                    selected: reminderMode == 'alarm',
                    onTap: () => setModalState(() => reminderMode = 'alarm'),
                  ),
                  const SizedBox(height: 8),
                  _ReminderModeOption(
                    title: 'Sadece Bildirim ile Bildir',
                    subtitle:
                        'Bildirim çubuğunda Yaptım / Yapmadım butonlarıyla sessizce hatırlatır.',
                    icon: Icons.notifications_none_rounded,
                    selected: reminderMode == 'notification',
                    onTap: () =>
                        setModalState(() => reminderMode = 'notification'),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty) return;
                      final days = selectedDays.toList()..sort();
                      final parsedCal = int.tryParse(calCtrl.text.trim());
                      final parsedProt = int.tryParse(protCtrl.text.trim());
                      final payload = {
                        'title': titleCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'category': category,
                        'scheduledTime': time,
                        'daysOfWeek': days.join(','),
                        'xpReward': xp,
                        'reminderEnabled': reminder,
                        'reminderMode': reminderMode,
                        'calories': parsedCal ?? 0,
                        'proteinGrams': parsedProt ?? 0,
                        'recipeDetails': recipeCtrl.text.trim(),
                      };
                      final state = context.read<AppState>();
                      if (isEdit) {
                        await state.updateTask(existing.id, payload);
                      } else {
                        await state.createTask(payload);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(isEdit ? 'Değişiklikleri Kaydet' : 'Kaydet ve Hatırlatıcı Kur'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, HabitTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Görevi Kaldır',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          '"${task.title}" görevini programından kaldırmak istediğine emin misin?',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<AppState>().deleteTask(task.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${task.title}" kaldırıldı.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final todayWeekday = DateTime.now().weekday;
    final tomorrowWeekday = todayWeekday == 7 ? 1 : todayWeekday + 1;

    final dayTasksAllCats = state.tasks.where((t) {
      return _selectedDay == 0 || t.isScheduledForWeekday(_selectedDay);
    }).toList();

    final filtered = dayTasksAllCats.where((t) {
      return _selectedCategory == 'Tümü' ||
          t.category.toLowerCase() == _selectedCategory.toLowerCase();
    }).toList();

    final dayKcal = _selectedDay > 0
        ? dayTasksAllCats.fold<int>(0, (s, t) => s + (t.calories ?? 0))
        : 0;
    final dayProtein = _selectedDay > 0
        ? dayTasksAllCats.fold<int>(0, (s, t) => s + (t.proteinGrams ?? 0))
        : 0;
    final activeDayMeta = _dayLabels.firstWhere(
      (d) => d.$1 == _selectedDay,
      orElse: () => _dayLabels.last,
    );
    final relativeTag = _selectedDay == todayWeekday
        ? 'Bugün'
        : _selectedDay == tomorrowWeekday
            ? 'Yarın'
            : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.emerald,
        foregroundColor: const Color(0xFF041409),
        elevation: 2,
        onPressed: () => _showTaskEditorSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Görev Ekle',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
        children: [
          const Text(
            'Program',
            style: TextStyle(
                fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5),
          ),
          const SizedBox(height: 4),
          const Text(
            'Gün gün planın. Yarın otomatik olarak ertesi günün programına geçer.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),

          // Day Filter Strip with per-day count + today indicator
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _dayLabels.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final item = _dayLabels[i];
                final active = _selectedDay == item.$1;
                final isToday = item.$1 == todayWeekday;
                final count = item.$1 == 0
                    ? state.tasks.length
                    : state.tasks
                        .where((t) => t.isScheduledForWeekday(item.$1))
                        .length;
                return GestureDetector(
                  onTap: () => setState(() => _selectedDay = item.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    decoration: BoxDecoration(
                      color: active ? AppColors.emerald : AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active
                            ? AppColors.emerald
                            : isToday
                                ? AppColors.emeraldBorder
                                : AppColors.line,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (isToday && !active) ...[
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: const BoxDecoration(
                              color: AppColors.emeraldBright,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Text(
                          item.$2,
                          style: TextStyle(
                            color: active
                                ? const Color(0xFF041409)
                                : isToday
                                    ? AppColors.emeraldBright
                                    : AppColors.text,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '$count',
                          style: TextStyle(
                            color: active
                                ? const Color(0xFF041409).withValues(alpha: 0.7)
                                : AppColors.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 10),

          // Category Filter Chips
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final c = _categories[i];
                final active = _selectedCategory == c;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = c),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.emeraldSurface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: active
                            ? AppColors.emeraldBorder
                            : AppColors.line,
                      ),
                    ),
                    child: Text(
                      c,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? AppColors.emeraldBright
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Daily Nutrition & Plan Banner
          if (_selectedDay > 0 && (dayKcal > 0 || relativeTag != null)) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.emeraldSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.emeraldBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.restaurant_menu_rounded,
                      size: 18, color: AppColors.emeraldBright),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${activeDayMeta.$3} Programı',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            if (relativeTag != null) ...[
                              const SizedBox(width: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.emerald,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  relativeTag.toUpperCase(),
                                  style: const TextStyle(
                                    color: Color(0xFF041409),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dayKcal > 0
                              ? 'Günlük tahmini toplam: ~$dayKcal kcal${dayProtein > 0 ? ' · ~${dayProtein}g protein' : ''} · ${dayTasksAllCats.length} görev'
                              : '${dayTasksAllCats.length} planlı görev · tarif/detay için dokun',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),
          Text(
            '${activeDayMeta.$3.toUpperCase()} · ${filtered.length} GÖREV',
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 10),

          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: const Text(
                'Bu gün ve filtrede görev bulunamadı. Yeni görev ekleyebilir veya AI Koçundan 7 günlük yemekli ve sporlu program isteyebilirsin.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
            )
          else
            ...filtered.map((task) => _ProgramTaskCard(
                  task: task,
                  onTap: () {
                    if (task.hasRecipe || task.hasMacros) {
                      showTaskRecipeSheet(
                        context,
                        task: task,
                        onEdit: () =>
                            _showTaskEditorSheet(context, existing: task),
                        onToggleComplete:
                            task.isScheduledForWeekday(todayWeekday)
                                ? () => context
                                    .read<AppState>()
                                    .toggleTask(task.id)
                                : null,
                      );
                    } else {
                      _showTaskEditorSheet(context, existing: task);
                    }
                  },
                  onEdit: () => _showTaskEditorSheet(context, existing: task),
                  onDelete: () => _confirmDelete(context, task),
                )),
        ],
      ),
    );
  }
}

class _ProgramTaskCard extends StatelessWidget {
  final HabitTask task;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProgramTaskCard({
    required this.task,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final cat = CategoryStyle.of(task.category);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.cardAlt,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    children: [
                      Text(
                        task.scheduledTime,
                        style: const TextStyle(
                          color: AppColors.emeraldBright,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '+${task.xpReward} XP',
                        style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              task.title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14.5),
                            ),
                          ),
                          if (task.source == 'AI' || task.source == 'Admin')
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: task.source == 'AI'
                                    ? AppColors.emeraldSurface
                                    : AppColors.cyanSurface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                task.source == 'AI' ? 'AI' : 'KOÇ',
                                style: TextStyle(
                                  color: task.source == 'AI'
                                      ? AppColors.emeraldBright
                                      : AppColors.cyan,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(cat.icon, size: 12.5, color: cat.color),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${task.category} · ${task.daysSummary}${task.reminderEnabled ? ' · ${task.reminderModeShortLabel}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textSecondary, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      if (task.hasMacros) ...[
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.emeraldSurface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            task.macroLabel,
                            style: const TextStyle(
                              color: AppColors.emeraldBright,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    task.reminderEnabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    color: task.reminderEnabled
                        ? AppColors.emeraldBright
                        : AppColors.muted,
                    size: 19,
                  ),
                  tooltip: 'Hatırlatıcı',
                  onPressed: () => state.updateTask(
                      task.id, {'reminderEnabled': !task.reminderEnabled}),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.muted, size: 19),
                  tooltip: 'Kaldır',
                  onPressed: onDelete,
                ),
              ],
            ),
            if (task.hasRecipe) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.cardAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    Icon(
                      task.category.toLowerCase() == 'beslenme'
                          ? Icons.restaurant_menu_rounded
                          : Icons.checklist_rounded,
                      size: 13.5,
                      color: AppColors.emeraldBright,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        task.recipeDetails!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right_rounded,
                        size: 16, color: AppColors.emeraldBright),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReminderModeOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ReminderModeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.emeraldSurface : AppColors.cardAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.emerald : AppColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 19,
              color: selected ? AppColors.emeraldBright : AppColors.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color:
                          selected ? AppColors.emeraldBright : AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
