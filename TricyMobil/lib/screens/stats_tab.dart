import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/ingredient_approval_sheet.dart';

class StatsTab extends StatelessWidget {
  const StatsTab({super.key});

  Color _heatColor(int intensity) {
    switch (intensity) {
      case 0:
        return AppColors.cardAlt;
      case 1:
        return const Color(0xFF0E3B22);
      case 2:
        return const Color(0xFF156736);
      case 3:
        return const Color(0xFF1EA04B);
      default:
        return AppColors.emeraldBright;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final stats = state.stats;

    if (stats == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.emerald),
      );
    }

    final maxXp = math.max(
      25,
      stats.last7Days.fold<int>(0, (prev, e) => math.max(prev, e.xp)),
    );
    final maxCatXp = math.max(
      1,
      stats.categoryStats.fold<int>(0, (prev, e) => math.max(prev, e.xp)),
    );

    final delta = stats.weeklyDeltaPercent;
    final deltaPositive = delta >= 0;

    return RefreshIndicator(
      color: AppColors.emerald,
      backgroundColor: AppColors.card,
      onRefresh: state.refreshStats,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const Text(
            'Analiz',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '30 günlük tutarlılık haritası, haftalık ivme ve alışkanlık uyumu.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 14),

          // Quick AI 7-Day Nutrition & Workout Plan Launcher
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0E2518), Color(0xFF121A15)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.emeraldBorder),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSurface,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded,
                      color: AppColors.emeraldBright, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '7 Günlük Kişisel AI Planı',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Alabileceğin malzemeleri onayla; sadece onlarla 7 güne özel yemek ve spor planı oluştur.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: state.isAiBusy
                      ? null
                      : () => showIngredientApprovalSheet(context),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                  child: const Text('Malzeme Seç', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Top 3 KPI Strip
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  value: '${stats.streakCycle}/60',
                  label: 'Güncel Seri',
                  accent: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  value: '${stats.longestStreak}',
                  label: 'En Uzun Seri',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  value: '${stats.totalCompletedDays}',
                  label: 'Toplam Gün',
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // 30-Day Consistency Heatmap
          if (stats.heatmap30Days.isNotEmpty) ...[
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
                          '30 GÜNLÜK HARİTA',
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
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Az',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 10)),
                          const SizedBox(width: 5),
                          ...List.generate(
                            5,
                            (lvl) => Container(
                              width: 9,
                              height: 9,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: BoxDecoration(
                                color: _heatColor(lvl),
                                borderRadius: BorderRadius.circular(2.5),
                              ),
                            ),
                          ),
                          const Text('Çok',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 10)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 10,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                    ),
                    itemCount: stats.heatmap30Days.length,
                    itemBuilder: (_, idx) {
                      final day = stats.heatmap30Days[idx];
                      final isLast = idx == stats.heatmap30Days.length - 1;
                      return Tooltip(
                        message:
                            '${day.date}: ${day.completedCount} görev (${day.xp} XP)',
                        child: Container(
                          decoration: BoxDecoration(
                            color: _heatColor(day.intensity),
                            borderRadius: BorderRadius.circular(5),
                            border: isLast
                                ? Border.all(color: AppColors.text, width: 1.2)
                                : null,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 7-Day XP Bar Chart with Week-over-Week Delta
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
                        'SON 7 GÜN XP',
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: deltaPositive
                            ? AppColors.emeraldSurface
                            : AppColors.dangerSurface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${deltaPositive ? "+" : ""}$delta% önceki haftaya göre',
                        style: TextStyle(
                          color: deltaPositive
                              ? AppColors.emeraldBright
                              : const Color(0xFFFCA5A5),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 175,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: stats.last7Days.map((day) {
                      final barH = math.max(6.0, (day.xp / maxXp) * 124.0);
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                day.xp > 0 ? '${day.xp}' : '',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 5),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 450),
                                height: barH,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: day.isToday
                                        ? [
                                            AppColors.emeraldBright,
                                            AppColors.emeraldDeep
                                          ]
                                        : [
                                            AppColors.emerald
                                                .withValues(alpha: 0.65),
                                            AppColors.emeraldDeep
                                                .withValues(alpha: 0.35)
                                          ],
                                  ),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                day.dayLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: day.isToday
                                      ? AppColors.emeraldBright
                                      : AppColors.muted,
                                  fontWeight: day.isToday
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _MetricTile(
                    value: '${stats.weeklyXp}',
                    label: 'Haftalık XP',
                    accent: true),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                    value: '${stats.dailyAverageXp}', label: 'Günlük Ort.'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                    value: '${stats.bestDayXp}', label: 'En İyi Gün'),
              ),
            ],
          ),

          // Category Breakdown
          if (stats.categoryStats.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'KATEGORİ PERFORMANSI (30 GÜN)',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: stats.categoryStats.map((c) {
                  final style = CategoryStyle.of(c.category);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(style.icon, size: 15, color: style.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(c.category,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                            ),
                            Text(
                              '${c.completedCount} kez · ${c.xp} XP',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: (c.xp / maxCatXp).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: AppColors.cardAlt,
                            color: style.color,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],

          // Schedule-accurate Habit Adherence
          if (stats.taskStats.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'ALIŞKANLIK UYUMU (SON 7 GÜN)',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: stats.taskStats.map((t) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                t.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${t.completedLast7Days}/${t.scheduledLast7Days} · %${t.percent}',
                              style: const TextStyle(
                                color: AppColors.emeraldBright,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: (t.percent / 100).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: AppColors.cardAlt,
                            color: AppColors.emerald,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String value;
  final String label;
  final bool accent;
  const _MetricTile({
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
              fontSize: 19,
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
