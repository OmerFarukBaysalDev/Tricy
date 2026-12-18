import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/tricy_logo.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLogin = true;
  bool _obscurePassword = true;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);

    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final name = _nameCtrl.text.trim();

    if (!_isLogin && name.length < 2) {
      setState(() => _error = 'Lütfen en az 2 karakterli adınızı girin.');
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Geçerli bir e-posta adresi girin.');
      return;
    }
    if (!_isLogin && pass.length < 8) {
      setState(() => _error = 'Şifre en az 8 karakter, harf ve rakam içermelidir.');
      return;
    }
    if (pass.isEmpty) {
      setState(() => _error = 'Lütfen şifrenizi girin.');
      return;
    }

    final state = context.read<AppState>();
    try {
      if (_isLogin) {
        await state.login(email, pass);
      } else {
        await state.register(name, email, pass);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _showServerSettings() {
    final state = context.read<AppState>();
    final ctrl = TextEditingController(text: state.api.baseUrl);
    bool testing = false;
    String? testStatus;
    bool? testOk;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text(
            'Sunucu Bağlantısı',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'TricyBackend Adresi',
                  hintText: 'https://omer-monster.tail96a913.ts.net:8443',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: testing
                    ? null
                    : () async {
                        setDlgState(() {
                          testing = true;
                          testStatus = null;
                        });
                        final ok = await state.api.checkHealth(ctrl.text);
                        setDlgState(() {
                          testing = false;
                          testOk = ok;
                          testStatus = ok
                              ? 'Bağlantı başarılı — sunucu aktif.'
                              : 'Sunucuya ulaşılamadı.';
                        });
                      },
                icon: testing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.emerald),
                      )
                    : const Icon(Icons.network_check_rounded, size: 18),
                label: const Text('Bağlantıyı Test Et'),
              ),
              if (testStatus != null) ...[
                const SizedBox(height: 10),
                Text(
                  testStatus!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: testOk == true ? AppColors.emeraldBright : AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () {
                state.setApiBaseUrl(ctrl.text);
                Navigator.pop(ctx);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      body: Stack(
        children: [
          // Subtle emerald ambient summit glow at top
          Positioned(
            top: -120,
            left: -40,
            right: -40,
            height: 360,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, 0.2),
                    radius: 0.78,
                    colors: [
                      AppColors.emerald.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: _showServerSettings,
                      icon: const Icon(Icons.tune_rounded,
                          color: AppColors.textSecondary, size: 22),
                      tooltip: 'Sunucu Ayarları',
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Large, crisp, unmistakable vector Tricy emblem
                  const Center(
                    child: TricyLogoBadge(size: 146, borderRadius: 34),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'TRICY',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 5,
                      color: AppColors.emeraldBright,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Zirveni İnşa Et',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Alışkanlıklarını planla, AI koçunla optimize et, 60 günlük disiplin serisiyle gelişimini takip et.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 28),

                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.lineStrong),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _SegmentPill(
                                  label: 'Giriş Yap',
                                  active: _isLogin,
                                  onTap: () => setState(() {
                                    _isLogin = true;
                                    _error = null;
                                  }),
                                ),
                              ),
                              Expanded(
                                child: _SegmentPill(
                                  label: 'Hesap Oluştur',
                                  active: !_isLogin,
                                  onTap: () => setState(() {
                                    _isLogin = false;
                                    _error = null;
                                  }),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        if (!_isLogin) ...[
                          TextField(
                            controller: _nameCtrl,
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Ad Soyad',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'E-posta',
                            prefixIcon: Icon(Icons.mail_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),

                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Şifre',
                            helperText: _isLogin
                                ? null
                                : 'En az 8 karakter, bir harf ve bir rakam',
                            helperStyle: const TextStyle(
                                color: AppColors.muted, fontSize: 11.5),
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                        ),

                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: AppColors.danger.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                  color: Color(0xFFFCA5A5), fontSize: 12.5),
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: state.isBusy ? null : _submit,
                            child: state.isBusy
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Color(0xFF041409),
                                    ),
                                  )
                                : Text(_isLogin ? 'Giriş Yap' : 'Hesap Oluştur'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: active ? AppColors.emerald : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: active ? const Color(0xFF041409) : AppColors.textSecondary,
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
          ),
        ),
      ),
    );
  }
}
