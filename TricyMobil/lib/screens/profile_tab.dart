import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/evolution_character.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  late TextEditingController _nameCtrl;
  late TextEditingController _ageCtrl;
  late TextEditingController _heightCtrl;
  late TextEditingController _weightCtrl;
  late TextEditingController _goalCtrl;
  late TextEditingController _notesCtrl;

  String _activity = 'orta';
  String _wakeUp = '07:30';
  String _sleep = '23:30';
  int _dailyMinutes = 60;
  bool _initialized = false;

  static const _activities = [
    ('sedanter', 'Hareketsiz'),
    ('hafif', 'Hafif Aktif'),
    ('orta', 'Orta Aktif'),
    ('aktif', 'Yüksek Aktif'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = context.read<AppState>().user;
    if (!_initialized && user != null) {
      _nameCtrl = TextEditingController(text: user.name);
      _ageCtrl = TextEditingController(text: '${user.age}');
      _heightCtrl = TextEditingController(text: '${user.heightCm.round()}');
      _weightCtrl = TextEditingController(text: '${user.weightKg.round()}');
      _goalCtrl = TextEditingController(text: user.primaryGoal);
      _notesCtrl = TextEditingController(text: user.healthNotes);
      _activity = user.activityLevel;
      _wakeUp = user.wakeUpTime;
      _sleep = user.sleepTime;
      _dailyMinutes = user.dailyAvailableMinutes;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    if (_initialized) {
      _nameCtrl.dispose();
      _ageCtrl.dispose();
      _heightCtrl.dispose();
      _weightCtrl.dispose();
      _goalCtrl.dispose();
      _notesCtrl.dispose();
    }
    super.dispose();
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

  Future<void> _saveProfile({
    String? totemOverride,
    String? reminderModeOverride,
    int? escalationOverride,
  }) async {
    final state = context.read<AppState>();
    try {
      await state.updateProfile({
        'name': _nameCtrl.text.trim(),
        'totem': ?totemOverride,
        'defaultReminderMode': ?reminderModeOverride,
        'escalationMinutes': ?escalationOverride,
        'age': int.tryParse(_ageCtrl.text),
        'heightCm': double.tryParse(_heightCtrl.text),
        'weightKg': double.tryParse(_weightCtrl.text),
        'activityLevel': _activity,
        'primaryGoal': _goalCtrl.text.trim(),
        'wakeUpTime': _wakeUp,
        'sleepTime': _sleep,
        'dailyAvailableMinutes': _dailyMinutes,
        'healthNotes': _notesCtrl.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ayarların güncellendi.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    }
  }

  void _showChangePasswordDialog() {
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();
    String? err;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Şifre Değiştir',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: curCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mevcut Şifre'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Yeni Şifre (min 8 karakter)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Yeni Şifre (Tekrar)'),
              ),
              if (err != null) ...[
                const SizedBox(height: 10),
                Text(err!,
                    style: const TextStyle(
                        color: AppColors.danger, fontSize: 12.5)),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Vazgeç')),
            ElevatedButton(
              onPressed: () async {
                if (newCtrl.text != confCtrl.text) {
                  setDlgState(() => err = 'Yeni şifreler eşleşmiyor.');
                  return;
                }
                try {
                  final msg = await context
                      .read<AppState>()
                      .changePassword(curCtrl.text, newCtrl.text);
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(msg)));
                  }
                } catch (e) {
                  setDlgState(() => err = e.toString());
                }
              },
              child: const Text('Güncelle'),
            ),
          ],
        ),
      ),
    );
  }

  void _showServerDialog() {
    final state = context.read<AppState>();
    final ctrl = TextEditingController(text: state.api.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sunucu Adresi',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Backend URL'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () {
              state.setApiBaseUrl(ctrl.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sunucu adresi güncellendi.')),
              );
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Oturumu Kapat',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'Hesabından çıkış yapmak istediğine emin misin?',
          style: TextStyle(color: AppColors.textSecondary),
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
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<AppState>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.user!;
    final evo = user.evolution;

    // BMI bar position (15 -> 35 mapped to 0..1)
    final bmiPos = ((evo.bmi - 15.0) / 20.0).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        const Text(
          'Profil',
          style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        Text(
          user.email,
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 16),

        // Hero Totem Card
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF141E18), Color(0xFF0E1411)],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.lineStrong),
          ),
          child: Column(
            children: [
              EvolutionCharacter(
                isFemale: user.isFemale,
                totem: evo.totem,
                level: evo.level,
                growthFactor: evo.growthFactor,
                levelProgress: evo.progressPercent / 100.0,
                streakTier: evo.streakTier,
                maxHeight: 132,
              ),
              const SizedBox(height: 12),
              Text(
                user.name,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              Text(
                '${evo.stageName} ${evo.animalType} · Seviye ${evo.level}/${evo.maxLevel}',
                style: const TextStyle(
                    color: AppColors.emeraldBright,
                    fontSize: 13,
                    fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        const _ProfileHeader('EVRİM TOTEMİ'),
        Row(
          children: [
            Expanded(
              child: _TotemChip(
                label: 'Goril',
                active: evo.totem == 'gorilla',
                onTap: () => _saveProfile(totemOverride: 'gorilla'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TotemChip(
                label: 'Flamingo',
                active: evo.totem == 'flamingo',
                onTap: () => _saveProfile(totemOverride: 'flamingo'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TotemChip(
                label: 'Zirve',
                active: evo.totem == 'summit',
                onTap: () => _saveProfile(totemOverride: 'summit'),
              ),
            ),
          ],
        ),

        const SizedBox(height: 18),
        // Visual BMI Gauge + AI Health Assessment
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Vücut Kitle İndeksi',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  Text(
                    '${evo.bmi.toStringAsFixed(1)} · ${evo.bmiCategory}',
                    style: const TextStyle(
                      color: AppColors.emeraldBright,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (_, box) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        gradient: const LinearGradient(
                          colors: [
                            AppColors.cyan,
                            AppColors.emerald,
                            AppColors.amber,
                            AppColors.danger,
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: (box.maxWidth * bmiPos - 6)
                          .clamp(0.0, box.maxWidth - 12),
                      top: -3,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.bg, width: 2.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: state.isAiBusy ? null : state.fetchHealthComment,
                icon: state.isAiBusy
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.emerald),
                      )
                    : const Icon(Icons.auto_awesome_rounded,
                        size: 17, color: AppColors.emeraldBright),
                label: Text(state.isAiBusy
                    ? 'Analiz hazırlanıyor...'
                    : 'AI Sağlık ve Performans Değerlendirmesi'),
              ),
              if (state.healthComment != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.emeraldBorder),
                  ),
                  child: Text(
                    state.healthComment!,
                    style: const TextStyle(height: 1.45, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),
        const _ProfileHeader('KİŞİSEL BİLGİLER VE GÜNLÜK RİTİM'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Ad Soyad'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Yaş'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _heightCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Boy (cm)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _weightCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Kilo (kg)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _activities.any((a) => a.$1 == _activity)
                    ? _activity
                    : 'orta',
                dropdownColor: AppColors.cardAlt,
                decoration: const InputDecoration(labelText: 'Aktivite Düzeyi'),
                items: _activities
                    .map((a) => DropdownMenuItem(value: a.$1, child: Text(a.$2)))
                    .toList(),
                onChanged: (v) => setState(() => _activity = v ?? 'orta'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(true),
                      icon: const Icon(Icons.wb_sunny_outlined,
                          size: 16, color: AppColors.emeraldBright),
                      label: Text('Uyanma $_wakeUp'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(false),
                      icon: const Icon(Icons.nightlight_outlined,
                          size: 16, color: AppColors.emeraldBright),
                      label: Text('Uyku $_sleep'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _goalCtrl,
                decoration: const InputDecoration(labelText: 'Ana Hedef'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Sağlık / Tercih Notları'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: state.isBusy ? null : () => _saveProfile(),
                child: const Text('Profili Kaydet'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),
        const _ProfileHeader('BİLDİRİM VE ALARM AYARLARI'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Varsayılan Hatırlatma Yöntemi',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              const SizedBox(height: 4),
              const Text(
                'Yeni görevlerde otomatik uygulanır; her görevde ayrı ayrı da seçebilirsin.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              _AlarmModeTile(
                title: 'Önce Bildirim → ${user.escalationMinutes} dk Alarm',
                subtitle:
                    'Bildirim çubuğunda Yaptım/Yapmadım çıkar; onaylanmazsa telefon çalar gibi ekrana düşer.',
                icon: Icons.notifications_active_rounded,
                active: user.defaultReminderMode == 'escalate',
                onTap: () => _saveProfile(reminderModeOverride: 'escalate'),
              ),
              const SizedBox(height: 8),
              _AlarmModeTile(
                title: 'Doğrudan Alarm ile Bildir',
                subtitle:
                    'Vakti geldiğinde uygulama kapalı olsa da tam ekran çalar.',
                icon: Icons.alarm_rounded,
                active: user.defaultReminderMode == 'alarm',
                onTap: () => _saveProfile(reminderModeOverride: 'alarm'),
              ),
              const SizedBox(height: 8),
              _AlarmModeTile(
                title: 'Sadece Bildirim ile Bildir',
                subtitle:
                    'Alarm çalmadan bildirim çubuğunda Yaptım / Yapmadım butonlarıyla bildirir.',
                icon: Icons.notifications_none_rounded,
                active: user.defaultReminderMode == 'notification',
                onTap: () => _saveProfile(reminderModeOverride: 'notification'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Alarm Yükseltme Süresi (Bildirim onaylanmazsa)',
                style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [1, 5, 10, 15].map((min) {
                  final active = user.escalationMinutes == min;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: min == 15 ? 0 : 8),
                      child: GestureDetector(
                        onTap: () => _saveProfile(escalationOverride: min),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: active
                                ? AppColors.emeraldSurface
                                : AppColors.cardAlt,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  active ? AppColors.emerald : AppColors.line,
                            ),
                          ),
                          child: Text(
                            '$min dk',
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
            ],
          ),
        ),

        const SizedBox(height: 20),
        const _ProfileHeader('HESAP VE GÜVENLİK'),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined,
                    color: AppColors.emeraldBright),
                title: const Text('Akıllı Yükseltme Testi (5 sn → 15 sn)',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: const Text(
                    '5 sn sonra bildirim düşer; onaylamazsan 15 sn sonra tam ekran alarm çalar',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.muted),
                onTap: () async {
                  await state.notifications.scheduleTestEscalation(
                    notifyDelaySec: 5,
                    escalateDelaySec: 15,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '5 sn sonra Yaptım/Yapmadım bildirimi düşecek. Dokunmazsan 15 sn sonra alarm çalar — uygulamayı kapatıp test edebilirsin.'),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.alarm_on_rounded,
                    color: AppColors.amber),
                title: const Text('Tam Ekran Alarm Testi (5 sn)',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: const Text(
                    'Uygulama kapalıyken bile 5 sn sonra telefon çalar gibi ekrana düşer',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.muted),
                onTap: () async {
                  await state.notifications.scheduleTestDirectAlarm(delaySec: 5);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          '5 saniye sonra tam ekran alarm çalacak — ekranı kapatıp veya uygulamadan çıkıp test edebilirsin.'),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.battery_saver_rounded,
                    color: AppColors.cyan),
                title: const Text('Arka Plan & Pil Kısıtlamasını Kaldır',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: const Text(
                    'Uygulama kapalıyken alarmların kesintisiz çalması için önerilir',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.muted),
                onTap: () =>
                    state.notifications.openBatteryOptimizationSettings(),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.lock_reset_rounded,
                    color: AppColors.emeraldBright),
                title: const Text('Şifre Değiştir',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: const Text('Diğer cihazlardaki oturumlar kapatılır',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.muted),
                onTap: _showChangePasswordDialog,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.dns_outlined,
                    color: AppColors.textSecondary),
                title: const Text('Sunucu Bağlantısı',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(state.api.baseUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppColors.muted),
                onTap: _showServerDialog,
              ),
              const Divider(),
              ListTile(
                leading:
                    const Icon(Icons.logout_rounded, color: AppColors.danger),
                title: const Text('Oturumu Kapat',
                    style: TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
                onTap: _confirmLogout,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final String text;
  const _ProfileHeader(this.text);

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

class _TotemChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TotemChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: active ? AppColors.emeraldSurface : AppColors.card,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: active ? AppColors.emerald : AppColors.line,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: active ? AppColors.emeraldBright : AppColors.text,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _AlarmModeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _AlarmModeTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: active ? AppColors.emeraldSurface : AppColors.cardAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? AppColors.emerald : AppColors.line,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 19,
              color: active ? AppColors.emeraldBright : AppColors.muted,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: active ? AppColors.emeraldBright : AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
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
