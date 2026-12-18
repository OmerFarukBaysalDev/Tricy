import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/evolution_character.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  String _gender = 'e';
  String _totem = 'gorilla';
  final _ageCtrl = TextEditingController(text: '24');
  final _heightCtrl = TextEditingController(text: '175');
  final _weightCtrl = TextEditingController(text: '72');
  String _activity = 'orta';
  String _goal = 'Sağlıklı rutin oluşturmak';
  String _wakeUp = '07:30';
  String _sleep = '23:30';
  int _dailyMinutes = 60;
  String _reminderMode = 'escalate';
  final _notesCtrl = TextEditingController();

  static const _goals = [
    'Kilo vermek ve yağ yakmak',
    'Kas yapmak ve güçlenmek',
    'Uyku düzenini iyileştirmek',
    'Odaklanma ve verimlilik',
    'Sağlıklı rutin oluşturmak',
  ];

  static const _activities = [
    ('sedanter', 'Hareketsiz', 'Masa başı ağırlıklı günler'),
    ('hafif', 'Hafif Aktif', 'Haftada 1–2 gün hareket'),
    ('orta', 'Orta Aktif', 'Haftada 3–4 gün antrenman'),
    ('aktif', 'Yüksek Aktif', 'Haftada 5+ gün düzenli spor'),
  ];

  @override
  void dispose() {
    _ageCtrl.dispose();
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double get _liveBmi {
    final h = (double.tryParse(_heightCtrl.text) ?? 175).clamp(100, 240) / 100.0;
    final w = (double.tryParse(_weightCtrl.text) ?? 72).clamp(30, 250);
    return w / (h * h);
  }

  Future<void> _pickTime(bool isWake) async {
    final current = isWake ? _wakeUp : _sleep;
    final parts = current.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 7,
        minute: int.tryParse(parts[1]) ?? 30,
      ),
    );
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isWake) {
          _wakeUp = formatted;
        } else {
          _sleep = formatted;
        }
      });
    }
  }

  Future<void> _finish() async {
    final state = context.read<AppState>();
    try {
      await state.completeOnboarding({
        'gender': _gender,
        'totem': _totem,
        'age': int.tryParse(_ageCtrl.text) ?? 24,
        'heightCm': double.tryParse(_heightCtrl.text) ?? 175,
        'weightKg': double.tryParse(_weightCtrl.text) ?? 72,
        'activityLevel': _activity,
        'primaryGoal': _goal,
        'wakeUpTime': _wakeUp,
        'sleepTime': _sleep,
        'dailyAvailableMinutes': _dailyMinutes,
        'healthNotes': _notesCtrl.text.trim(),
        'timeZoneId': 'Europe/Istanbul',
        'defaultReminderMode': _reminderMode,
        'escalationMinutes': 10,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Kurulum hatası: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final name = state.user?.name ?? '';

    const titles = [
      'Totemini ve Profilini Seç',
      'Biyometri ve Aktivite',
      'Günlük Ritim ve Hedef',
    ];
    final subtitles = [
      'Merhaba $name. İlerlemeni temsil edecek geometrik evrim totemini belirle.',
      'Kişiselleştirilmiş AI planları ve doğru sağlık metrikleri için temel değerlerin.',
      'Görev saatlerin uyanma ve uyku ritmine göre optimize edilir.',
    ];

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: List.generate(3, (i) {
                  final active = i <= _step;
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 4,
                      margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                      decoration: BoxDecoration(
                        color: active ? AppColors.emerald : AppColors.line,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),
              Text(
                'ADIM ${_step + 1} / 3',
                style: const TextStyle(
                  color: AppColors.emeraldBright,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                titles[_step],
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitles[_step],
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),

              Expanded(
                child: SingleChildScrollView(
                  child: _step == 0
                      ? _buildStep0()
                      : _step == 1
                          ? _buildStep1()
                          : _buildStep2(),
                ),
              ),

              const SizedBox(height: 14),
              Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton(
                      onPressed: () => setState(() => _step--),
                      child: const Text('Geri'),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: state.isBusy
                            ? null
                            : () {
                                if (_step < 2) {
                                  setState(() => _step++);
                                } else {
                                  _finish();
                                }
                              },
                        child: state.isBusy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Color(0xFF041409)),
                              )
                            : Text(_step < 2 ? 'Devam Et' : 'Kurulumu Tamamla'),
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

  Widget _buildStep0() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: EvolutionCharacter(
            isFemale: _gender == 'k',
            totem: _totem,
            level: 8,
            growthFactor: 0.55,
            levelProgress: 0.65,
            streakTier: 1,
            maxHeight: 168,
          ),
        ),
        const SizedBox(height: 22),
        const _FieldHeader('EVRİM TOTEMİ'),
        Row(
          children: [
            Expanded(
              child: _OptionTile(
                title: 'Goril',
                subtitle: 'Gümüşsırt',
                selected: _totem == 'gorilla',
                onTap: () => setState(() {
                  _totem = 'gorilla';
                  _gender = 'e';
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionTile(
                title: 'Flamingo',
                subtitle: 'Süzül',
                selected: _totem == 'flamingo',
                onTap: () => setState(() {
                  _totem = 'flamingo';
                  _gender = 'k';
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionTile(
                title: 'Zirve',
                subtitle: 'Minimalist',
                selected: _totem == 'summit',
                onTap: () => setState(() => _totem = 'summit'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _FieldHeader('CİNSİYET (SAĞLIK & VKİ HESAPLAMALARI İÇİN)'),
        Row(
          children: [
            Expanded(
              child: _OptionTile(
                title: 'Erkek',
                selected: _gender == 'e',
                onTap: () => setState(() => _gender = 'e'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionTile(
                title: 'Kadın',
                selected: _gender == 'k',
                onTap: () => setState(() => _gender = 'k'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep1() {
    final bmi = _liveBmi;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ageCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Yaş'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _heightCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Boy (cm)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _weightCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Kilo (kg)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.emeraldSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.emeraldBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Tahmini Vücut Kitle İndeksi',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              ),
              Text(
                bmi.toStringAsFixed(1),
                style: const TextStyle(
                  color: AppColors.emeraldBright,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const _FieldHeader('AKTİVİTE DÜZEYİ'),
        ..._activities.map((a) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _OptionTile(
                title: a.$2,
                subtitle: a.$3,
                selected: _activity == a.$1,
                onTap: () => setState(() => _activity = a.$1),
              ),
            )),
      ],
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldHeader('ANA HEDEF'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _goals.map((g) {
            final selected = _goal == g;
            return ChoiceChip(
              label: Text(g),
              selected: selected,
              selectedColor: AppColors.emeraldSurface,
              backgroundColor: AppColors.card,
              side: BorderSide(
                color: selected ? AppColors.emerald : AppColors.line,
              ),
              labelStyle: TextStyle(
                color: selected ? AppColors.emeraldBright : AppColors.text,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
              onSelected: (_) => setState(() => _goal = g),
            );
          }).toList(),
        ),
        const SizedBox(height: 22),
        const _FieldHeader('UYKU VE UYANMA RİTMİ'),
        Row(
          children: [
            Expanded(
              child: _ScheduleCard(
                label: 'Uyanma',
                value: _wakeUp,
                icon: Icons.wb_sunny_outlined,
                onTap: () => _pickTime(true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ScheduleCard(
                label: 'Uyku',
                value: _sleep,
                icon: Icons.nightlight_outlined,
                onTap: () => _pickTime(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Günlük ayırabileceğin süre',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            Text(
              '$_dailyMinutes dk',
              style: const TextStyle(
                color: AppColors.emeraldBright,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: _dailyMinutes.toDouble(),
          min: 15,
          max: 180,
          divisions: 11,
          onChanged: (v) => setState(() => _dailyMinutes = v.round()),
        ),
        const SizedBox(height: 10),
        const _FieldHeader('GÖREV HATIRLATMA TERCİHİ'),
        _OptionTile(
          title: 'Önce Bildirim → 10 dk Alarm (Önerilen)',
          subtitle:
              'Önce Yaptım/Yapmadım bildirimi düşer; 10 dk onaylanmazsa telefon çalar gibi alarm açılır.',
          selected: _reminderMode == 'escalate',
          onTap: () => setState(() => _reminderMode = 'escalate'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _OptionTile(
                title: 'Doğrudan Alarm',
                subtitle: 'Tam ekran çalsın',
                selected: _reminderMode == 'alarm',
                onTap: () => setState(() => _reminderMode = 'alarm'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionTile(
                title: 'Sadece Bildirim',
                subtitle: 'Sessiz butonlu',
                selected: _reminderMode == 'notification',
                onTap: () => setState(() => _reminderMode = 'notification'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _notesCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Sağlık veya tercih notları (opsiyonel)',
            hintText: 'Ör. Diz hassasiyetim var, akşam sporu tercih ederim',
          ),
        ),
      ],
    );
  }
}

class _FieldHeader extends StatelessWidget {
  final String text;
  const _FieldHeader(this.text);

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
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.emeraldSurface : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.emerald : AppColors.line,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: selected ? AppColors.emeraldBright : AppColors.text,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle!,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  const _ScheduleCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(icon, color: AppColors.emeraldBright, size: 18),
                const SizedBox(width: 8),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
