import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Opens the interactive Budget & Pantry Ingredient Approval sheet.
/// Users choose their budget tier, check/uncheck what they can afford or have at home,
/// adjust realistic weekly quantities (e.g. "250 g kıyma", "2 kg domates"), or add custom items,
/// and then trigger a strict pantry-constrained 7-day meal + recipe + workout plan.
Future<void> showIngredientApprovalSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _IngredientApprovalSheet(),
  );
}

class _IngredientApprovalSheet extends StatefulWidget {
  const _IngredientApprovalSheet();

  @override
  State<_IngredientApprovalSheet> createState() =>
      _IngredientApprovalSheetState();
}

class _IngredientApprovalSheetState extends State<_IngredientApprovalSheet> {
  String _budget = 'dengeli';
  bool _loading = true;
  bool _usedLocalFallback = false;
  int _dailyKcal = 2000;
  int _dailyProtein = 135;
  String _intro = '';

  List<IngredientOption> _items = [];
  final Set<String> _selectedIds = {};
  final Map<String, String> _selectedAmounts = {};
  final List<IngredientOption> _customItems = [];
  final _customCtrl = TextEditingController();

  static const _tiers = [
    ('ekonomik', 'Ekonomik'),
    ('dengeli', 'Dengeli'),
    ('yuksek', 'Yüksek Protein'),
  ];

  @override
  void initState() {
    super.initState();
    _loadBudget('dengeli');
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBudget(String tier) async {
    setState(() {
      _budget = tier;
      _loading = true;
    });

    try {
      final bundle = await context
          .read<AppState>()
          .fetchIngredientSuggestions(budgetLevel: tier);
      if (!mounted) return;
      _applyBundle(bundle, localFallback: false);
    } catch (_) {
      if (!mounted) return;
      _applyBundle(_buildLocalFallbackBundle(tier), localFallback: true);
    }
  }

  void _applyBundle(IngredientSuggestionBundle bundle,
      {required bool localFallback}) {
    final all = [...bundle.ingredients, ..._customItems];
    final nextSelected = <String>{};
    final nextAmounts = <String, String>{};

    for (final it in bundle.ingredients) {
      if (it.recommendedByDefault) nextSelected.add(it.id);
      nextAmounts[it.id] = it.weeklyAmount;
    }
    for (final c in _customItems) {
      nextSelected.add(c.id);
      nextAmounts[c.id] = c.weeklyAmount;
    }

    setState(() {
      _loading = false;
      _usedLocalFallback = localFallback;
      _dailyKcal = bundle.estimatedDailyKcal;
      _dailyProtein = bundle.estimatedDailyProtein;
      _intro = bundle.coachIntro;
      _items = all;
      _selectedIds
        ..clear()
        ..addAll(nextSelected);
      _selectedAmounts
        ..clear()
        ..addAll(nextAmounts);
    });
  }

  IngredientSuggestionBundle _buildLocalFallbackBundle(String tier) {
    final isEcon = tier == 'ekonomik';
    final isHigh = tier == 'yuksek';
    return IngredientSuggestionBundle(
      budgetLevel: tier,
      estimatedDailyKcal: 2050,
      estimatedDailyProtein: 135,
      coachIntro:
          'Alabileceğin veya evde bulunan haftalık malzemeleri işaretle; AI Koç sadece onayladıklarınla 7 güne özel yemek ve tarif oluştursun.',
      ingredients: [
        IngredientOption(
          id: 'egg',
          name: 'Yumurta',
          category: 'Protein',
          weeklyAmount: isHigh ? '30 adet' : '15 adet',
          amountOptions: const ['10 adet', '15 adet', '30 adet'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Hafta boyu kahvaltı ve pratik omletler',
        ),
        IngredientOption(
          id: 'chicken',
          name: 'Tavuk göğsü',
          category: 'Protein',
          weeklyAmount: isEcon ? '500 g' : (isHigh ? '1,5 kg' : '1 kg'),
          amountOptions: const ['500 g', '1 kg', '1,5 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Haftada 4-6 pratik tava/haşlama kase',
        ),
        IngredientOption(
          id: 'mince',
          name: 'Dana kıyma (yağsız)',
          category: 'Protein',
          weeklyAmount: isHigh ? '500 g' : '250 g',
          amountOptions: const ['250 g', '500 g', '750 g'],
          budgetTier: 'dengeli',
          recommendedByDefault: !isEcon,
          note: '250g ile haftada 2 pratik köfte/tava öğünü',
        ),
        IngredientOption(
          id: 'tuna',
          name: 'Light ton balığı',
          category: 'Protein',
          weeklyAmount: isHigh ? '3 kutu' : '2 kutu',
          amountOptions: const ['1 kutu', '2 kutu', '3 kutu'],
          budgetTier: 'dengeli',
          recommendedByDefault: !isEcon,
          note: 'Pişirmeden 5 dk yüksek proteinli öğle',
        ),
        IngredientOption(
          id: 'lentil',
          name: 'Yeşil mercimek',
          category: 'Protein',
          weeklyAmount: '500 g',
          amountOptions: const ['250 g', '500 g', '1 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Ekonomik bitkisel protein ve lif',
        ),
        IngredientOption(
          id: 'chickpea',
          name: 'Haşlanmış nohut',
          category: 'Protein',
          weeklyAmount: '500 g',
          amountOptions: const ['250 g', '500 g', '1 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Pratik soğuk ve ılık kaseler için',
        ),
        IngredientOption(
          id: 'yogurt',
          name: 'Süzme veya ev yoğurdu',
          category: 'Süt & Kahvaltılık',
          weeklyAmount: '1 kg',
          amountOptions: const ['500 g', '1 kg', '1,5 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Yulaf kaseleri, soslar ve hafif akşamlar',
        ),
        IngredientOption(
          id: 'lor',
          name: 'Lor veya çökelek peyniri',
          category: 'Süt & Kahvaltılık',
          weeklyAmount: '500 g',
          amountOptions: const ['250 g', '500 g', '750 g'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Ekonomik saf protein kaynağı',
        ),
        IngredientOption(
          id: 'white_cheese',
          name: 'Yarım yağlı beyaz peynir',
          category: 'Süt & Kahvaltılık',
          weeklyAmount: '400 g',
          amountOptions: const ['250 g', '400 g', '600 g'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'oats',
          name: 'Yulaf ezmesi',
          category: 'Karbonhidrat',
          weeklyAmount: '500 g',
          amountOptions: const ['250 g', '500 g', '1 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: '5 dk kahvaltı kasesi ve pankek temeli',
        ),
        IngredientOption(
          id: 'bulgur',
          name: 'Bulgur',
          category: 'Karbonhidrat',
          weeklyAmount: '500 g',
          amountOptions: const ['500 g', '1 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'bread',
          name: 'Tam buğday ekmek / lavaş',
          category: 'Karbonhidrat',
          weeklyAmount: '1 paket',
          amountOptions: const ['1 paket', '2 paket'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'potato',
          name: 'Patates',
          category: 'Karbonhidrat',
          weeklyAmount: '1 kg',
          amountOptions: const ['1 kg', '2 kg', '3 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'tomato',
          name: 'Domates',
          category: 'Sebze & Meyve',
          weeklyAmount: '2 kg',
          amountOptions: const ['1 kg', '2 kg', '3 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
          note: 'Menemen, salata ve kaselerin temeli',
        ),
        IngredientOption(
          id: 'cucumber',
          name: 'Salatalık',
          category: 'Sebze & Meyve',
          weeklyAmount: '1 kg',
          amountOptions: const ['500 g', '1 kg', '2 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'pepper',
          name: 'Yeşil / kapya biber',
          category: 'Sebze & Meyve',
          weeklyAmount: '500 g',
          amountOptions: const ['250 g', '500 g', '1 kg'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'greens',
          name: 'Ispanak / roka / marul',
          category: 'Sebze & Meyve',
          weeklyAmount: '2 demet',
          amountOptions: const ['1 demet', '2 demet', '3 demet'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'banana',
          name: 'Muz',
          category: 'Sebze & Meyve',
          weeklyAmount: '7 adet',
          amountOptions: const ['4 adet', '7 adet', '10 adet'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
        IngredientOption(
          id: 'olive_oil',
          name: 'Zeytinyağı',
          category: 'Sağlıklı Yağ & Kuruyemiş',
          weeklyAmount: '250 ml',
          amountOptions: const ['150 ml', '250 ml', '500 ml'],
          budgetTier: 'ekonomik',
          recommendedByDefault: true,
        ),
      ],
    );
  }

  void _cycleAmount(IngredientOption item) {
    if (item.amountOptions.length <= 1) return;
    final current = _selectedAmounts[item.id] ?? item.weeklyAmount;
    final idx = item.amountOptions.indexOf(current);
    final next = item.amountOptions[(idx + 1) % item.amountOptions.length];
    setState(() {
      _selectedAmounts[item.id] = next;
      _selectedIds.add(item.id);
    });
  }

  void _addCustomIngredient() {
    final raw = _customCtrl.text.trim();
    if (raw.isEmpty) return;
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final custom = IngredientOption(
      id: id,
      name: raw,
      category: 'Eklediklerim',
      weeklyAmount: 'Evde / Özel',
      amountOptions: const ['Evde / Özel'],
      budgetTier: _budget,
      recommendedByDefault: true,
    );
    setState(() {
      _customItems.insert(0, custom);
      _items = [custom, ..._items];
      _selectedIds.add(id);
      _selectedAmounts[id] = custom.weeklyAmount;
      _customCtrl.clear();
    });
  }

  Future<void> _submit() async {
    final approved = <String>[];
    for (final it in _items) {
      if (!_selectedIds.contains(it.id)) continue;
      final amt = _selectedAmounts[it.id] ?? it.weeklyAmount;
      if (amt == 'Evde / Özel') {
        approved.add(it.name);
      } else {
        approved.add('${it.name} ($amt)');
      }
    }
    if (approved.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dengeli bir 7 günlük plan için en az 4 malzeme seç.'),
        ),
      );
      return;
    }

    final state = context.read<AppState>();
    Navigator.pop(context);
    try {
      await state.generateWeeklyPlanWithIngredients(
        approvedIngredients: approved,
        budgetLevel: _budget,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Plan oluşturulamadı: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<IngredientOption>>{};
    for (final it in _items) {
      grouped.putIfAbsent(it.category, () => []).add(it);
    }

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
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
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSurface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.emeraldBorder),
                    ),
                    child: const Icon(Icons.shopping_basket_outlined,
                        color: AppColors.emeraldBright, size: 19),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Haftalık Malzeme Onayı',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          'Alabileceğin malzemeleri ve haftalık miktarları seç',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded,
                        color: AppColors.muted, size: 21),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Budget Tier Selector
              Row(
                children: _tiers.map((t) {
                  final active = _budget == t.$1;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: t.$1 == 'yuksek' ? 0 : 8),
                      child: GestureDetector(
                        onTap: () => _loadBudget(t.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color:
                                active ? AppColors.emerald : AppColors.cardAlt,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color:
                                  active ? AppColors.emerald : AppColors.line,
                            ),
                          ),
                          child: Text(
                            t.$2,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: active
                                  ? const Color(0xFF041409)
                                  : AppColors.textSecondary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),

              // Target Nutrition & Info Pill
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.emeraldSurface,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.emeraldBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Günlük hedefin: ~$_dailyKcal kcal · ~${_dailyProtein}g protein',
                      style: const TextStyle(
                        color: AppColors.emeraldBright,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _intro.isNotEmpty
                          ? _intro
                          : 'Miktar etiketine dokunarak haftalık gramajı değiştirebilirsin. Sadece seçtiğin malzemeler kullanılır.',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                    if (_usedLocalFallback) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Not: Sunucu güncellenmediyse Visual Studio\'da TricyBackend\'i yeniden başlat.',
                        style: TextStyle(
                          color: AppColors.amber,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Add custom ingredient row
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customCtrl,
                      onSubmitted: (_) => _addCustomIngredient(),
                      decoration: const InputDecoration(
                        hintText: 'Ek malzeme ekle (ör. Kaşar 300g, Pirinç 1kg)',
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed: _addCustomIngredient,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('+ Ekle'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Scrollable Categorized Ingredient Checklist
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: AppColors.emerald),
                      )
                    : ListView(
                        children: grouped.entries.map((group) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: 8, bottom: 7),
                                child: Text(
                                  group.key.toUpperCase(),
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              ...group.value.map((item) {
                                final checked = _selectedIds.contains(item.id);
                                final amount = _selectedAmounts[item.id] ??
                                    item.weeklyAmount;
                                final canCycle = item.amountOptions.length > 1;
                                return GestureDetector(
                                  onTap: () => setState(() {
                                    if (checked) {
                                      _selectedIds.remove(item.id);
                                    } else {
                                      _selectedIds.add(item.id);
                                    }
                                  }),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 7),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: checked
                                          ? AppColors.cardAlt
                                          : AppColors.card,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: checked
                                            ? AppColors.emeraldBorder
                                            : AppColors.line,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          checked
                                              ? Icons.check_circle_rounded
                                              : Icons
                                                  .radio_button_unchecked_rounded,
                                          color: checked
                                              ? AppColors.emeraldBright
                                              : AppColors.muted,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13.5,
                                                  color: checked
                                                      ? AppColors.text
                                                      : AppColors.textSecondary,
                                                ),
                                              ),
                                              if (item.note != null &&
                                                  item.note!.isNotEmpty)
                                                Text(
                                                  item.note!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: AppColors.muted,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: canCycle
                                              ? () => _cycleAmount(item)
                                              : null,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: checked
                                                  ? AppColors.emeraldSurface
                                                  : AppColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: checked
                                                    ? AppColors.emeraldBorder
                                                    : AppColors.line,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  amount,
                                                  style: TextStyle(
                                                    color: checked
                                                        ? AppColors
                                                            .emeraldBright
                                                        : AppColors.muted,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 11.5,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures()
                                                    ],
                                                  ),
                                                ),
                                                if (canCycle) ...[
                                                  const SizedBox(width: 3),
                                                  Icon(
                                                    Icons.unfold_more_rounded,
                                                    size: 13,
                                                    color: checked
                                                        ? AppColors
                                                            .emeraldBright
                                                        : AppColors.muted,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          );
                        }).toList(),
                      ),
              ),

              const SizedBox(height: 10),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _selectedIds.isEmpty ? null : _submit,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                  label: Text(
                    'Onayla ve 7 Günlük Plan Oluştur (${_selectedIds.length} malzeme)',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
