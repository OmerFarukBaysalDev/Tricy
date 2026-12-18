import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Shared Obsidian-Emerald detail sheet for inspecting practical mix recipes,
/// calories/protein estimates, or daily workout routines from any screen.
void showTaskRecipeSheet(
  BuildContext context, {
  required HabitTask task,
  VoidCallback? onEdit,
  VoidCallback? onToggleComplete,
}) {
  final cat = CategoryStyle.of(task.category);
  final isMeal = task.category.toLowerCase() == 'beslenme' || task.hasMacros;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: SingleChildScrollView(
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.emeraldBorder),
                    ),
                    child: Icon(cat.icon, color: cat.color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${task.category.toUpperCase()} · ${task.scheduledTime} · ${task.daysSummary}',
                          style: const TextStyle(
                            color: AppColors.emeraldBright,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          task.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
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
                      '+${task.xpReward} XP',
                      style: const TextStyle(
                        color: AppColors.emeraldBright,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
              if (task.description != null &&
                  task.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  task.description!,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
              if (task.hasMacros) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (task.calories != null)
                      Expanded(
                        child: _MacroChipBox(
                          icon: Icons.local_fire_department_rounded,
                          value: '~${task.calories} kcal',
                          label: 'Tahmini Kalori',
                        ),
                      ),
                    if (task.calories != null && task.proteinGrams != null)
                      const SizedBox(width: 10),
                    if (task.proteinGrams != null)
                      Expanded(
                        child: _MacroChipBox(
                          icon: Icons.fitness_center_rounded,
                          value: '~${task.proteinGrams}g',
                          label: 'Tahmini Protein',
                        ),
                      ),
                  ],
                ),
              ],
              if (task.hasRecipe) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.emeraldBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isMeal
                                ? Icons.restaurant_menu_rounded
                                : Icons.checklist_rounded,
                            size: 16,
                            color: AppColors.emeraldBright,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            isMeal
                                ? 'PRATİK KARIŞIM TARİFİ'
                                : 'UYGULAMA PLANI',
                            style: const TextStyle(
                              color: AppColors.emeraldBright,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        task.recipeDetails!,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (onEdit != null) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onEdit();
                        },
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Düzenle'),
                      ),
                    ),
                    if (onToggleComplete != null) const SizedBox(width: 10),
                  ],
                  if (onToggleComplete != null)
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onToggleComplete();
                        },
                        icon: Icon(
                          task.completedToday
                              ? Icons.undo_rounded
                              : Icons.check_rounded,
                          size: 19,
                        ),
                        label: Text(
                          task.completedToday
                              ? 'Tamamlandı (Geri Al)'
                              : 'Yaptım (+${task.xpReward} XP)',
                        ),
                      ),
                    )
                  else if (onEdit == null)
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Kapat'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MacroChipBox extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _MacroChipBox({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.emeraldBright),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
