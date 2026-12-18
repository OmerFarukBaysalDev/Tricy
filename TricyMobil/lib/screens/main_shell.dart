import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'ai_coach_tab.dart';
import 'evolution_tab.dart';
import 'profile_tab.dart';
import 'program_tab.dart';
import 'stats_tab.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = context.read<AppState>();

    state.notifications.onNotificationTap = (payload) {
      if (!mounted || payload == null) return;
      if (payload.startsWith('proposal:')) {
        final id = payload.replaceFirst('proposal:', '');
        final match = state.proposals.where((p) => p.id == id);
        if (match.isNotEmpty) {
          _showProposalApprovalDialog(match.first);
        }
      } else if (payload.startsWith('task:')) {
        final taskId = payload.replaceFirst('task:', '');
        state.setTab(0);
        _openPromptForTaskId(taskId);
      }
    };

    state.notifications.onPromptTask = (payload) {
      if (!mounted) return;
      _showTaskDecisionSheet(payload);
    };

    // Check if app was launched from a notification tap
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await state.reconcileNativeState();
      final pending = await state.notifications.consumePendingPrompt();
      if (pending != null && mounted) {
        _showTaskDecisionSheet(pending);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState appState) {
    if (appState == AppLifecycleState.resumed && mounted) {
      final state = context.read<AppState>();
      state.reconcileNativeState();
    }
  }

  void _openPromptForTaskId(String taskId) {
    final state = context.read<AppState>();
    final match = state.tasks.where((t) => t.id == taskId);
    if (match.isEmpty) return;
    final t = match.first;
    _showTaskDecisionSheet({
      'taskId': t.id,
      'title': t.title,
      'description': t.description ?? '',
      'scheduledTime': t.scheduledTime,
      'xpReward': t.xpReward,
      'isTest': false,
    });
  }

  /// In-app Yaptım / Yapmadım sheet shown when tapping a notification.
  void _showTaskDecisionSheet(Map<String, dynamic> payload) {
    final taskId = payload['taskId']?.toString() ?? '';
    if (taskId.isEmpty) return;
    final title = payload['title']?.toString() ?? 'Görev Zamanı';
    final desc = payload['description']?.toString() ?? '';
    final time = payload['scheduledTime']?.toString() ?? '';
    final xp = payload['xpReward'] is int
        ? payload['xpReward'] as int
        : int.tryParse('${payload['xpReward']}') ?? 25;
    final isTest = payload['isTest'] == true || taskId.startsWith('test_');
    final matchedList =
        context.read<AppState>().tasks.where((t) => t.id == taskId).toList();
    final matchedTask = matchedList.isNotEmpty ? matchedList.first : null;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.lineStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.emeraldBorder),
                    ),
                    child: const Icon(Icons.alarm_on_rounded,
                        color: AppColors.emeraldBright, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'GÖREV VAKTİ GELDİ',
                          style: TextStyle(
                            color: AppColors.emeraldBright,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.cardAlt,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '+$xp XP',
                      style: const TextStyle(
                        color: AppColors.emeraldBright,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              if (desc.isNotEmpty || time.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  [
                    if (time.isNotEmpty) 'Planlı saat: $time',
                    if (desc.isNotEmpty) desc,
                  ].join(' · '),
                  style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.4),
                ),
              ],
              if (matchedTask != null &&
                  (matchedTask.hasMacros || matchedTask.hasRecipe)) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.emeraldBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (matchedTask.hasMacros)
                        Text(
                          matchedTask.macroLabel,
                          style: const TextStyle(
                            color: AppColors.emeraldBright,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      if (matchedTask.hasRecipe) ...[
                        if (matchedTask.hasMacros) const SizedBox(height: 4),
                        Text(
                          matchedTask.recipeDetails!,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFCA5A5),
                          backgroundColor: AppColors.dangerSurface,
                          side: BorderSide(
                              color: AppColors.danger.withValues(alpha: 0.45)),
                        ),
                        onPressed: () async {
                          final state = context.read<AppState>();
                          await state.skipTaskForToday(taskId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Yapmadım olarak işaretlendi — alarm iptal edildi.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.close_rounded, size: 19),
                        label: const Text('Yapmadım'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final state = context.read<AppState>();
                          if (isTest) {
                            await state.notifications
                                .markTaskAnswered(taskId, 'done');
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Test görevi onaylandı — alarm iptal edildi.'),
                                ),
                              );
                            }
                            return;
                          }
                          final res = await state.completeTask(taskId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted && res != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(res.motivationMessage ??
                                    'Görev tamamlandı!'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.check_rounded, size: 20),
                        label: const Text('Yaptım'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Interactive Program Review & Approval sheet with day-by-day filtering,
  /// daily calorie/protein summary, inline mix-recipes, and per-task selection.
  void _showProposalApprovalDialog(ProgramProposal proposal) {
    bool replaceExisting = proposal.isWeekly;
    final selected =
        Set<int>.from(List.generate(proposal.items.length, (i) => i));

    final distinctDays = <int>{};
    for (final it in proposal.items) {
      if (it.dayNumbers.length < 7) {
        distinctDays.addAll(it.dayNumbers);
      }
    }
    final hasDayFilter = proposal.isWeekly || distinctDays.length > 1;
    final todayWeekday = DateTime.now().weekday;
    int filterDay = hasDayFilter ? 1 : 0; // 1..7 = Pzt..Paz, 0 = Tümü

    const dayChips = [
      (1, 'Pzt', 'Pazartesi'),
      (2, 'Sal', 'Salı'),
      (3, 'Çar', 'Çarşamba'),
      (4, 'Per', 'Perşembe'),
      (5, 'Cum', 'Cuma'),
      (6, 'Cmt', 'Cumartesi'),
      (7, 'Paz', 'Pazar'),
      (0, 'Tümü', 'Tüm Hafta'),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final visibleEntries = <MapEntry<int, ProposedTaskItem>>[];
          for (int i = 0; i < proposal.items.length; i++) {
            final item = proposal.items[i];
            if (filterDay == 0 || item.isScheduledForWeekday(filterDay)) {
              visibleEntries.add(MapEntry(i, item));
            }
          }

          final dayKcal = visibleEntries.fold<int>(
              0, (sum, e) => sum + (e.value.calories ?? 0));
          final dayProtein = visibleEntries.fold<int>(
              0, (sum, e) => sum + (e.value.proteinGrams ?? 0));
          final activeDayFullName = dayChips
              .firstWhere((d) => d.$1 == filterDay, orElse: () => dayChips.last)
              .$3;
          final allVisibleSelected = visibleEntries.isNotEmpty &&
              visibleEntries.every((e) => selected.contains(e.key));

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.emeraldSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.emeraldBorder),
                        ),
                        child: const Icon(Icons.auto_awesome_rounded,
                            color: AppColors.emeraldBright, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          proposal.title,
                          style: const TextStyle(
                              fontSize: 17.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.emeraldSurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.emeraldBorder),
                        ),
                        child: Text(
                          proposal.isWeekly ? '7 GÜN' : 'GÜNLÜK',
                          style: const TextStyle(
                            color: AppColors.emeraldBright,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Gün gün inceleyip istediğin görevleri seç (${selected.length}/${proposal.items.length}). Onayladığında ertesi gün otomatik yeni programa geçer.',
                    style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.4),
                  ),
                  if (hasDayFilter) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: dayChips.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (_, idx) {
                          final d = dayChips[idx];
                          final active = filterDay == d.$1;
                          final isToday = d.$1 == todayWeekday;
                          return GestureDetector(
                            onTap: () => setModalState(() => filterDay = d.$1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.emerald
                                    : AppColors.cardAlt,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: active
                                      ? AppColors.emerald
                                      : isToday
                                          ? AppColors.emeraldBorder
                                          : AppColors.line,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    d.$2,
                                    style: TextStyle(
                                      color: active
                                          ? const Color(0xFF041409)
                                          : isToday
                                              ? AppColors.emeraldBright
                                              : AppColors.text,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (isToday && !active) ...[
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: const BoxDecoration(
                                        color: AppColors.emeraldBright,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.cardAlt,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              dayKcal > 0
                                  ? '$activeDayFullName · ~$dayKcal kcal${dayProtein > 0 ? ' · ${dayProtein}g P' : ''} · ${visibleEntries.length} görev'
                                  : '$activeDayFullName · ${visibleEntries.length} görev',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.emeraldBright,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setModalState(() {
                              if (allVisibleSelected) {
                                for (final e in visibleEntries) {
                                  selected.remove(e.key);
                                }
                              } else {
                                for (final e in visibleEntries) {
                                  selected.add(e.key);
                                }
                              }
                            }),
                            child: Text(
                              allVisibleSelected ? 'Günü kaldır' : 'Günü seç',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.42,
                    ),
                    child: visibleEntries.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 22),
                            child: Text(
                              'Bu gün için planlı görev yok.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: visibleEntries.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, listIdx) {
                              final entry = visibleEntries[listIdx];
                              final origIdx = entry.key;
                              final item = entry.value;
                              final isChecked = selected.contains(origIdx);
                              final cat = CategoryStyle.of(item.category);
                              return GestureDetector(
                                onTap: () => setModalState(() {
                                  if (isChecked) {
                                    selected.remove(origIdx);
                                  } else {
                                    selected.add(origIdx);
                                  }
                                }),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isChecked
                                        ? AppColors.cardAlt
                                        : AppColors.surface,
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: isChecked
                                          ? AppColors.emeraldBorder
                                          : AppColors.line,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 1),
                                            child: Icon(
                                              isChecked
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked_rounded,
                                              color: isChecked
                                                  ? AppColors.emeraldBright
                                                  : AppColors.muted,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 9),
                                          SizedBox(
                                            width: 44,
                                            child: Text(
                                              item.scheduledTime,
                                              style: const TextStyle(
                                                color: AppColors.emeraldBright,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12.5,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.title,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                                if (item.description.isNotEmpty)
                                                  Text(
                                                    item.description,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: AppColors
                                                          .textSecondary,
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                if (item.hasMacros ||
                                                    filterDay == 0) ...[
                                                  const SizedBox(height: 5),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children: [
                                                      if (item.hasMacros)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 7,
                                                                  vertical: 2),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: AppColors
                                                                .emeraldSurface,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        6),
                                                          ),
                                                          child: Text(
                                                            item.macroLabel,
                                                            style:
                                                                const TextStyle(
                                                              color: AppColors
                                                                  .emeraldBright,
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                      if (filterDay == 0)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 7,
                                                                  vertical: 2),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: AppColors
                                                                .surface,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        6),
                                                          ),
                                                          child: Text(
                                                            item.daysSummary,
                                                            style:
                                                                const TextStyle(
                                                              color: AppColors
                                                                  .muted,
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Icon(cat.icon,
                                                  size: 15, color: cat.color),
                                              const SizedBox(height: 3),
                                              Text(
                                                '+${item.xpReward} XP',
                                                style: const TextStyle(
                                                  color: AppColors.muted,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      if (item.hasRecipe) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0A140E),
                                            borderRadius:
                                                BorderRadius.circular(9),
                                            border: Border.all(
                                                color: AppColors.line),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(
                                                item.category.toLowerCase() ==
                                                        'beslenme'
                                                    ? Icons
                                                        .restaurant_menu_rounded
                                                    : Icons.checklist_rounded,
                                                size: 13.5,
                                                color: AppColors.emeraldBright,
                                              ),
                                              const SizedBox(width: 7),
                                              Expanded(
                                                child: Text(
                                                  item.recipeDetails!,
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 11.5,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: AppColors.emeraldBright,
                    value: replaceExisting,
                    title: const Text(
                      'Mevcut aktif görevleri değiştir',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Eski görevler arşivlenir, yalnızca bu plan aktif olur',
                      style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                    ),
                    onChanged: (v) => setModalState(() => replaceExisting = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            await context
                                .read<AppState>()
                                .rejectProposal(proposal.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Reddet'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: selected.isEmpty
                              ? null
                              : () async {
                                  final state = context.read<AppState>();
                                  final count = await state.approveProposal(
                                    proposal.id,
                                    replaceExisting: replaceExisting,
                                    selectedIndices: selected.toList()..sort(),
                                  );
                                  if (!ctx.mounted) return;
                                  Navigator.pop(ctx);
                                  state.setTab(1);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            '$count görev onaylandı ve 7 günlük hatırlatıcılar kuruldu.'),
                                      ),
                                    );
                                  }
                                },
                          child: Text('Onayla ve Kur (${selected.length})'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer<AppState>(
        builder: (ctx, state, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Bildirim Merkezi',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                    if (state.unreadNotificationCount > 0)
                      TextButton(
                        onPressed: state.markAllNotificationsRead,
                        child: const Text('Tümünü okundu yap'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.appNotifications.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      'Henüz bildirim bulunmuyor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 380),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: state.appNotifications.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final n = state.appNotifications[i];
                        return Dismissible(
                          key: ValueKey(n.id),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => state.deleteNotification(n.id),
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 16),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSurface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.delete_outline_rounded,
                                color: AppColors.danger),
                          ),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              if (n.type == 'ProgramApproval' &&
                                  n.referenceId != null) {
                                final match = state.proposals
                                    .where((p) => p.id == n.referenceId);
                                if (match.isNotEmpty && match.first.isPending) {
                                  _showProposalApprovalDialog(match.first);
                                }
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: n.isRead
                                    ? AppColors.card
                                    : AppColors.emeraldSurface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: n.isRead
                                      ? AppColors.line
                                      : AppColors.emeraldBorder,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    n.type == 'ProgramApproval'
                                        ? Icons.auto_awesome_rounded
                                        : n.type == 'LevelUp'
                                            ? Icons.military_tech_rounded
                                            : Icons.notifications_none_rounded,
                                    color: n.isRead
                                        ? AppColors.muted
                                        : AppColors.emeraldBright,
                                    size: 19,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          n.title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            color: n.isRead
                                                ? AppColors.text
                                                : AppColors.emeraldBright,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          n.body,
                                          style: const TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12.5,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    final pages = [
      EvolutionTab(
        onOpenNotifications: _openNotificationsSheet,
        onReviewProposal: _showProposalApprovalDialog,
      ),
      const ProgramTab(),
      AiCoachTab(onShowApprovalDialog: _showProposalApprovalDialog),
      const StatsTab(),
      const ProfileTab(),
    ];

    void switchTab(int index) {
      FocusManager.instance.primaryFocus?.unfocus();
      state.setTab(index);
    }

    return PopScope(
      canPop: state.currentTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && state.currentTab != 0) {
          switchTab(0);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: IndexedStack(
            index: state.currentTab,
            children: pages,
          ),
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: Row(
                children: [
                  _NavItem(
                    icon: Icons.terrain_outlined,
                    activeIcon: Icons.terrain_rounded,
                    label: 'Zirve',
                    active: state.currentTab == 0,
                    onTap: () => switchTab(0),
                  ),
                  _NavItem(
                    icon: Icons.event_note_outlined,
                    activeIcon: Icons.event_note_rounded,
                    label: 'Program',
                    active: state.currentTab == 1,
                    onTap: () => switchTab(1),
                  ),
                  _NavItem(
                    icon: Icons.auto_awesome_outlined,
                    activeIcon: Icons.auto_awesome_rounded,
                    label: 'AI Koç',
                    active: state.currentTab == 2,
                    showBadge: state.pendingProposals.isNotEmpty,
                    onTap: () => switchTab(2),
                  ),
                  _NavItem(
                    icon: Icons.insights_outlined,
                    activeIcon: Icons.insights_rounded,
                    label: 'Analiz',
                    active: state.currentTab == 3,
                    onTap: () => switchTab(3),
                  ),
                  _NavItem(
                    icon: Icons.person_outline_rounded,
                    activeIcon: Icons.person_rounded,
                    label: 'Profil',
                    active: state.currentTab == 4,
                    onTap: () => switchTab(4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final bool showBadge;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    this.showBadge = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: active ? AppColors.emeraldSurface : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    active ? activeIcon : icon,
                    size: 21,
                    color: active ? AppColors.emeraldBright : AppColors.muted,
                  ),
                  if (showBadge)
                    Positioned(
                      right: -4,
                      top: -2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.emeraldBright,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? AppColors.emeraldBright : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
