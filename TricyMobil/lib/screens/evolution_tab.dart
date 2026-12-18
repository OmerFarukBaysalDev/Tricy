import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/evolution_character.dart';
import '../widgets/recipe_detail_sheet.dart';
import '../widgets/tricy_logo.dart';

class EvolutionTab extends StatelessWidget {
  final VoidCallback onOpenNotifications;
  final void Function(ProgramProposal proposal) onReviewProposal;

  const EvolutionTab({
    super.key,
    required this.onOpenNotifications,
    required this.onReviewProposal,
  });

  Future<void> _handleToggle(BuildContext context, HabitTask task) async {
    HapticFeedback.lightImpact();
    final state = context.read<AppState>();
    try {
      final res = await state.toggleTask(task.id);
      if (!context.mounted || res == null) return;
      if (res.completedToday && res.motivationMessage != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                res.leveledUp
                    ? 'Seviye ${res.evolution.level} açıldı — ${res.motivationMessage!}'
                    : res.motivationMessage!,
              ),
              duration: const Duration(seconds: 3),
            ),
          );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('İşlem tamamlanamadı: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.user!;
    final evo = user.evolution;
    final todayWeekday = DateTime.now().weekday;
    final todayTasks =
        state.tasks.where((t) => t.isScheduledForWeekday(todayWeekday)).toList();
    final doneCount = todayTasks.where((t) => t.completedToday).length;
    final todayKcal =
        todayTasks.fold<int>(0, (sum, t) => sum + (t.calories ?? 0));
    final todayProtein =
        todayTasks.fold<int>(0, (sum, t) => sum + (t.proteinGrams ?? 0));
    final pending = state.pendingProposals;
    final unread = state.unreadNotificationCount;

    final stageLabels = switch (evo.totem) {
      'flamingo' => ('Yavru', 'Genç', 'Süzül'),
      'summit' => ('Kaşif', 'Tırmanıcı', 'Zirve'),
      _ => ('Yavru', 'Genç', 'Gümüşsırt'),
    };

    return RefreshIndicator(
      color: AppColors.emerald,
      backgroundColor: AppColors.card,
      onRefresh: state.refreshAllData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          // Top Brand Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF060A07),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.emeraldBorder),
                ),
                child: const TricyLogo(width: 44, showGlow: false),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      '${evo.stageName} ${evo.animalType} · ${evo.streakTierName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.emeraldSurface,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.emeraldBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bolt_rounded,
                        color: AppColors.emeraldBright, size: 15),
                    const SizedBox(width: 4),
                    Text(
                      '${evo.streakCycle}/60',
                      style: const TextStyle(
                        color: AppColors.emeraldBright,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Stack(
                children: [
                  IconButton(
                    onPressed: onOpenNotifications,
                    icon: const Icon(Icons.notifications_none_rounded, size: 22),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.card,
                      side: const BorderSide(color: AppColors.line),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11)),
                    ),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.emeraldBright,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Pending AI Proposal Banner
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => onReviewProposal(pending.first),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0E291A), Color(0xFF121C16)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.emerald),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.emerald.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.auto_awesome_rounded,
                          color: AppColors.emeraldBright, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YENİ ${pending.first.isWeekly ? "HAFTALIK" : "GÜNLÜK"} AI PROGRAMI',
                            style: const TextStyle(
                              color: AppColors.emeraldBright,
                              fontWeight: FontWeight.w800,
                              fontSize: 10.5,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${pending.first.title} · İncele ve onayla',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: AppColors.emeraldBright),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Hero Evolution & Altitude Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF141E18), Color(0xFF0E1411)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.lineStrong),
            ),
            child: Row(
              children: [
                EvolutionCharacter(
                  isFemale: user.isFemale,
                  totem: evo.totem,
                  level: evo.level,
                  growthFactor: evo.growthFactor,
                  levelProgress: evo.progressPercent / 100.0,
                  streakTier: evo.streakTier,
                  maxHeight: 142,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.emeraldSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.emeraldBorder),
                        ),
                        child: Text(
                          'SEVİYE ${evo.level} / ${evo.maxLevel}',
                          style: const TextStyle(
                            color: AppColors.emeraldBright,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${evo.stageName} ${evo.animalType}',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (evo.progressPercent / 100).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: AppColors.cardAlt,
                          color: AppColors.emeraldBright,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        evo.level >= evo.maxLevel
                            ? 'Maksimum evrim seviyesine ulaşıldı'
                            : '%${evo.progressPercent.round()} · sonraki seviyeye ${evo.nextLevelXp - evo.currentLevelXp} XP',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Gelişim indeksi: %${(50 + evo.growthFactor * 50).round()}',
                        style: const TextStyle(
                          color: AppColors.emeraldBright,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 3-Metric Telemetry Row
          Row(
            children: [
              Expanded(
                child: _KpiMiniCard(
                  value: '${evo.totalXp}',
                  label: 'Toplam XP',
                  accent: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiMiniCard(
                  value: '${evo.streakCycle}',
                  label: 'Güncel Seri',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiMiniCard(
                  value: '$doneCount/${todayTasks.length}',
                  label: 'Bugün Biten',
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 60-Day Cycle Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '60 GÜNLÜK DÖNGÜ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'En uzun: ${evo.longestStreak} gün',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (evo.streakCycle / 60).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: AppColors.cardAlt,
                    color: AppColors.emerald,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  evo.streakCycle >= 60
                      ? '60 günlük döngü tamamlandı. Yarın yeni döngü başlar.'
                      : '${60 - evo.streakCycle} gün kaldı · 5. günde Kararlı Ritim, 12. günde Yüksek Tempo açılır.',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const _SectionTitle('EVRİM AŞAMALARI'),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StageBadge(
                  isFemale: user.isFemale,
                  totem: evo.totem,
                  level: 2,
                  growth: 0.15,
                  label: stageLabels.$1,
                  sub: 'Sv 1–4',
                  unlocked: true,
                  current: evo.stage == 0,
                ),
                _StageBadge(
                  isFemale: user.isFemale,
                  totem: evo.totem,
                  level: 7,
                  growth: 0.55,
                  label: stageLabels.$2,
                  sub: 'Sv 5–9',
                  unlocked: evo.stage >= 1,
                  current: evo.stage == 1,
                ),
                _StageBadge(
                  isFemale: user.isFemale,
                  totem: evo.totem,
                  level: 14,
                  growth: 0.96,
                  label: stageLabels.$3,
                  sub: 'Sv 10–15',
                  unlocked: evo.stage >= 2,
                  current: evo.stage == 2,
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: _SectionTitle(
                    'BUGÜNKÜ HEDEFLER · $doneCount/${todayTasks.length}${todayKcal > 0 ? ' · ~$todayKcal kcal' : ''}'),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => state.setTab(1),
                child: const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Programı Yönet',
                    style: TextStyle(
                      color: AppColors.emeraldBright,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (todayKcal > 0) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.emeraldSurface,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AppColors.emeraldBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.restaurant_menu_rounded,
                      size: 15, color: AppColors.emeraldBright),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bugünkü menü toplamı: ~$todayKcal kcal${todayProtein > 0 ? ' · ~${todayProtein}g protein' : ''}',
                      style: const TextStyle(
                        color: AppColors.emeraldBright,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (todayTasks.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bugün için planlı alışkanlık bulunmuyor.',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Program sekmesinden görev ekleyebilir veya AI Koçundan sana özel bir plan isteyebilirsin.',
                    style:
                        TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => state.setTab(2),
                    icon: const Icon(Icons.auto_awesome_rounded,
                        size: 16, color: AppColors.emeraldBright),
                    label: const Text('AI Koçuna Git'),
                  ),
                ],
              ),
            )
          else
            ...todayTasks.map((task) => _HabitCheckTile(
                  task: task,
                  isSkipped: state.skippedTodayTaskIds.contains(task.id),
                  onTap: () => _handleToggle(context, task),
                  onShowRecipe: (task.hasRecipe || task.hasMacros)
                      ? () => showTaskRecipeSheet(
                            context,
                            task: task,
                            onToggleComplete: () =>
                                _handleToggle(context, task),
                          )
                      : null,
                  onDone: () async {
                    HapticFeedback.lightImpact();
                    final res = await context.read<AppState>().completeTask(task.id);
                    if (context.mounted && res?.motivationMessage != null) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(res!.motivationMessage!)));
                    }
                  },
                  onSkip: () async {
                    HapticFeedback.selectionClick();
                    await context.read<AppState>().skipTaskForToday(task.id);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(const SnackBar(
                          content: Text('Bugün yapılmadı olarak işaretlendi — alarm iptal edildi.'),
                        ));
                    }
                  },
                )),
        ],
      ),
    );
  }
}

class _KpiMiniCard extends StatelessWidget {
  final String value;
  final String label;
  final bool accent;
  const _KpiMiniCard({
    required this.value,
    required this.label,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: accent ? AppColors.emeraldBright : AppColors.text,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _StageBadge extends StatelessWidget {
  final bool isFemale;
  final String totem;
  final int level;
  final double growth;
  final String label;
  final String sub;
  final bool unlocked;
  final bool current;

  const _StageBadge({
    required this.isFemale,
    required this.totem,
    required this.level,
    required this.growth,
    required this.label,
    required this.sub,
    required this.unlocked,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: unlocked ? 1.0 : 0.34,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: current ? AppColors.emeraldSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: current ? AppColors.emeraldBorder : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EvolutionCharacter(
              isFemale: isFemale,
              totem: totem,
              level: level,
              growthFactor: growth,
              streakTier: current ? 1 : 0,
              maxHeight: 68,
              showAura: false,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: current ? AppColors.emeraldBright : AppColors.text,
              ),
            ),
            Text(sub,
                style: const TextStyle(color: AppColors.muted, fontSize: 10.5)),
          ],
        ),
      ),
    );
  }
}

class _HabitCheckTile extends StatelessWidget {
  final HabitTask task;
  final bool isSkipped;
  final VoidCallback onTap;
  final VoidCallback? onShowRecipe;
  final VoidCallback onDone;
  final VoidCallback onSkip;

  const _HabitCheckTile({
    required this.task,
    required this.isSkipped,
    required this.onTap,
    this.onShowRecipe,
    required this.onDone,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final cat = CategoryStyle.of(task.category);
    final showDueActions = !task.completedToday && !isSkipped && task.isDueNow;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: task.completedToday
              ? AppColors.emeraldSurface
              : showDueActions
                  ? const Color(0xFF132019)
                  : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: task.completedToday
                ? AppColors.emeraldBorder
                : showDueActions
                    ? AppColors.emerald
                    : AppColors.line,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: task.completedToday
                        ? AppColors.emerald
                        : Colors.transparent,
                    border: Border.all(
                      color: task.completedToday
                          ? AppColors.emerald
                          : isSkipped
                              ? AppColors.danger.withValues(alpha: 0.6)
                              : AppColors.lineStrong,
                      width: 2,
                    ),
                  ),
                  child: task.completedToday
                      ? const Icon(Icons.check_rounded,
                          size: 16, color: Color(0xFF041409))
                      : isSkipped
                          ? const Icon(Icons.close_rounded,
                              size: 14, color: AppColors.danger)
                          : null,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          decoration: task.completedToday
                              ? TextDecoration.lineThrough
                              : null,
                          color: task.completedToday || isSkipped
                              ? AppColors.textSecondary
                              : AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            task.reminderMode == 'alarm'
                                ? Icons.alarm_rounded
                                : Icons.schedule_rounded,
                            size: 12.5,
                            color: showDueActions
                                ? AppColors.emeraldBright
                                : AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            task.scheduledTime,
                            style: TextStyle(
                              color: showDueActions
                                  ? AppColors.emeraldBright
                                  : AppColors.muted,
                              fontSize: 12,
                              fontWeight: showDueActions
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(cat.icon, size: 12.5, color: cat.color),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              isSkipped
                                  ? 'Bugün yapılmadı'
                                  : showDueActions
                                      ? 'Vakti geldi'
                                      : task.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSkipped
                                    ? const Color(0xFFFCA5A5)
                                    : showDueActions
                                        ? AppColors.emeraldBright
                                        : AppColors.muted,
                                fontSize: 12,
                                fontWeight: showDueActions
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (task.hasMacros || onShowRecipe != null) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (task.hasMacros)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.cardAlt,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.line),
                                ),
                                child: Text(
                                  task.macroLabel,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ),
                            if (onShowRecipe != null)
                              GestureDetector(
                                onTap: onShowRecipe,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.emeraldSurface,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: AppColors.emeraldBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        task.category.toLowerCase() ==
                                                'beslenme'
                                            ? Icons.restaurant_menu_rounded
                                            : Icons.checklist_rounded,
                                        size: 11.5,
                                        color: AppColors.emeraldBright,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        task.category.toLowerCase() ==
                                                'beslenme'
                                            ? 'Tarifi Gör'
                                            : 'Planı Gör',
                                        style: const TextStyle(
                                          color: AppColors.emeraldBright,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.cardAlt,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+${task.xpReward} XP',
                    style: const TextStyle(
                      color: AppColors.emeraldBright,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            if (showDueActions) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: const Color(0xFFFCA5A5),
                          backgroundColor: AppColors.dangerSurface,
                          side: BorderSide(
                              color: AppColors.danger.withValues(alpha: 0.4)),
                        ),
                        onPressed: onSkip,
                        child: const Text('Yapmadım',
                            style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 36,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: onDone,
                        child:
                            const Text('Yaptım', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.3,
        ),
      ),
    );
  }
}
