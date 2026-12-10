import 'package:flutter/material.dart';

import 'info.dart';
import 'seed.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Mascot(),
          SizedBox(height: 24),
          Wordmark(size: 30),
          SizedBox(height: 4),
          Text('Laundry mahasiswa kampus', style: TextStyle(color: AppColors.muted)),
          SizedBox(height: 32),
          SizedBox(width: 120, child: LinearProgressIndicator(semanticsLabel: 'Memuat data')),
        ],
      ),
    ),
  );
}

class LoadErrorScreen extends StatelessWidget {
  const LoadErrorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.error_outline,
          title: 'Data tidak bisa dibuka',
          message: 'Coba muat ulang. Jika tetap gagal, atur ulang ke data contoh.',
          action: Column(
            children: [
              FilledButton(onPressed: store.load, child: const Text('Muat ulang')),
              TextButton(
                onPressed: () async {
                  if (await confirm(
                    context,
                    title: 'Atur ulang data?',
                    message: 'Semua pesanan dan akun di perangkat ini akan dihapus.',
                    action: 'Hapus data',
                  )) {
                    await store.resetData();
                  }
                },
                child: const Text('Atur ulang data'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) => Text.rich(
    const TextSpan(
      text: 'Wash',
      children: [
        TextSpan(
          text: 'Track',
          style: TextStyle(color: AppColors.plum),
        ),
      ],
    ),
    style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: AppColors.ink),
  );
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _steps = [
    (
      Icons.moped_outlined,
      'Pesan laundry dari kos',
      'Tak perlu angkat cucian berat. Kurir mengambilnya di depan pintu kamar kosmu.',
    ),
    (
      Icons.timeline,
      'Pantau setiap tahap',
      'Dari timbang, cuci, kering, sampai setrika. Statusnya tercatat dengan jamnya.',
    ),
    (
      Icons.receipt_long_outlined,
      'Bayar lalu simpan nota',
      'Transfer, QRIS, atau tunai saat diantar. Nota digital bisa disimpan sebagai PDF.',
    ),
  ];

  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _steps.length - 1) {
      AppScope.of(context).finishOnboarding();
    } else if (MediaQuery.of(context).disableAnimations) {
      _pages.jumpToPage(_index + 1);
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  const Expanded(child: Wordmark()),
                  TextButton(onPressed: AppScope.of(context).finishOnboarding, child: const Text('Lewati')),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final (icon, title, body) in _steps)
                    Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                const Mascot(size: 176),
                                Positioned(
                                  right: -14,
                                  bottom: -10,
                                  child: CircleAvatar(
                                    radius: 32,
                                    backgroundColor: AppColors.plum,
                                    child: Icon(icon, color: Colors.white, size: 30),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 40),
                            Text(title, textAlign: TextAlign.center, style: t.headlineSmall),
                            const SizedBox(height: 10),
                            Text(
                              body,
                              textAlign: TextAlign.center,
                              style: t.bodyLarge!.copyWith(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Semantics(
              label: 'Langkah ${_index + 1} dari ${_steps.length}',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Container(
                      width: i == _index ? 24 : 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == _index ? AppColors.plum : AppColors.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _next,
                  child: Text(_index == _steps.length - 1 ? 'Masuk ke WashTrack' : 'Lanjut'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String? requiredField(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

String? phoneField(String? v) {
  final p = normalizePhone(v ?? '');
  return p.startsWith('0') && p.length >= 10 && p.length <= 14
      ? null
      : 'Nomor HP tidak valid, contoh 0812-3456-7890';
}

String? emailField(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '') ? null : 'Email tidak valid';

String? passwordField(String? v) => (v?.length ?? 0) >= 6 ? null : 'Minimal 6 karakter';

class LabeledField extends StatelessWidget {
  const LabeledField(
    this.label,
    this.controller, {
    super.key,
    this.hint,
    this.icon,
    this.validator,
    this.keyboard,
    this.obscure = false,
    this.suffix,
    this.maxLines = 1,
    this.autofill,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final IconData? icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix;
  final int maxLines;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            validator: validator,
            keyboardType: keyboard,
            obscureText: obscure,
            maxLines: maxLines,
            autofillHints: autofill,
            onChanged: onChanged,
            textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: icon == null ? null : Icon(icon),
              suffixIcon: suffix,
              errorMaxLines: 2,
            ),
          ),
        ),
      ],
    ),
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField(this.label, this.controller, {super.key, this.validator, this.onChanged});
  final String label;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => LabeledField(
    widget.label,
    widget.controller,
    icon: Icons.lock_outline,
    obscure: _hidden,
    validator: widget.validator,
    onChanged: widget.onChanged,
    suffix: IconButton(
      tooltip: _hidden ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      onPressed: () => setState(() => _hidden = !_hidden),
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _password = TextEditingController();
  bool _remember = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).login(_id.text, _password.text, remember: _remember);
    } on ActionError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            children: [
              const Center(child: Mascot(size: 88)),
              const SizedBox(height: 16),
              Text('Selamat datang kembali', textAlign: TextAlign.center, style: t.headlineSmall),
              const SizedBox(height: 6),
              const Text(
                'Masuk untuk memantau cucian kosmu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 24),
              LabeledField(
                'Nomor WhatsApp atau email',
                _id,
                hint: '0812-3456-7890',
                icon: Icons.mail_outline,
                validator: requiredField,
                keyboard: TextInputType.emailAddress,
              ),
              PasswordField('Kata sandi', _password, validator: requiredField),
              Row(
                children: [
                  Expanded(
                    child: CheckboxListTile(
                      value: _remember,
                      onChanged: (v) => setState(() => _remember = v!),
                      title: Text('Ingat saya', style: t.bodySmall),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const ForgotPasswordScreen()),
                    ),
                    child: const Text('Lupa sandi?'),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
                  ),
                ),
              FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Memeriksa...' : 'Masuk')),
              TextButton(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RegisterScreen())),
                child: const Text('Daftar sebagai mahasiswa'),
              ),
              const Divider(height: 32),
              Text('Coba dengan akun contoh', style: t.titleSmall),
              const SizedBox(height: 4),
              Text(
                'Ketuk peran untuk mengisi formulir.',
                style: t.bodySmall!.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final a in demoAccounts)
                    ActionChip(
                      label: Text(a.label),
                      onPressed: () => setState(() {
                        _id.text = a.email;
                        _password.text = demoPassword;
                        _error = null;
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  bool _agree = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _password, _address, _landmark]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 0 sampai 4: panjang, huruf campur, angka, simbol.
  int get _strength {
    final p = _password.text;
    return [
      p.length >= 8,
      p.contains(RegExp('[a-z]')) && p.contains(RegExp('[A-Z]')),
      p.contains(RegExp(r'\d')),
      p.contains(RegExp(r'[^A-Za-z0-9]')),
    ].where((v) => v).length;
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) {
      toast(context, 'Periksa isian yang ditandai.');
      return;
    }
    if (!_agree) {
      toast(context, 'Setujui ketentuan layanan dulu.');
      return;
    }
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await AppScope.of(context).register(
        name: _name.text,
        phone: _phone.text,
        email: _email.text,
        password: _password.text,
        address: _address.text,
        landmark: _landmark.text,
      );
      navigator.popUntil((r) => r.isFirst);
    } on ActionError catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['Belum terisi', 'Lemah', 'Cukup', 'Baik', 'Kuat'];
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar mahasiswa')),
      body: Form(
        key: _form,
        // Column, bukan ListView, supaya semua isian ikut divalidasi.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledField(
                'Nama lengkap',
                _name,
                icon: Icons.person_outline,
                validator: requiredField,
                autofill: const [AutofillHints.name],
              ),
              LabeledField(
                'Nomor WhatsApp',
                _phone,
                hint: '0812-3456-7890',
                icon: Icons.phone_outlined,
                validator: phoneField,
                keyboard: TextInputType.phone,
              ),
              LabeledField(
                'Email',
                _email,
                hint: 'nama@mail.ugm.ac.id',
                icon: Icons.alternate_email,
                validator: emailField,
                keyboard: TextInputType.emailAddress,
              ),
              PasswordField(
                'Kata sandi baru',
                _password,
                validator: passwordField,
                onChanged: (_) => setState(() {}),
              ),
              LinearProgressIndicator(value: _strength / 4, semanticsLabel: 'Kekuatan sandi'),
              const SizedBox(height: 4),
              Text('Kekuatan sandi: ${labels[_strength]}', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 20),
              const SectionTitle('Alamat kos untuk penjemputan'),
              LabeledField(
                'Alamat kos dan nomor kamar',
                _address,
                hint: 'Kost Putri Melati, Jl. Kaliurang KM 5, Kamar 204',
                validator: requiredField,
                maxLines: 2,
              ),
              LabeledField(
                'Patokan untuk kurir',
                _landmark,
                hint: 'Pagar hitam depan warung',
                icon: Icons.explore_outlined,
                validator: requiredField,
              ),
              CheckboxListTile(
                value: _agree,
                onChanged: (v) => setState(() => _agree = v!),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('Saya menyetujui ketentuan layanan dan privasi.'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TermsScreen())),
                child: const Text('Baca ketentuan dan privasi'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Mendaftarkan...' : 'Buat akun'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remote = AppScope.of(context).remote;
    return Scaffold(
      appBar: AppBar(title: const Text('Atur ulang kata sandi')),
      body: Form(
        key: _form,
        child: PageList(
          children: [
            Text(
              remote
                  ? 'Masukkan nomor dan email akunmu untuk memverifikasi pengaturan ulang sandi di server.'
                  : 'Masukkan nomor dan email akunmu. Keduanya harus cocok dengan data di perangkat ini.',
              style: const TextStyle(color: AppColors.muted),
            ),
          const SizedBox(height: 16),
          LabeledField(
            'Nomor WhatsApp',
            _phone,
            icon: Icons.phone_outlined,
            validator: phoneField,
            keyboard: TextInputType.phone,
          ),
          LabeledField(
            'Email',
            _email,
            icon: Icons.alternate_email,
            validator: emailField,
            keyboard: TextInputType.emailAddress,
          ),
          PasswordField('Kata sandi baru', _password, validator: passwordField),
          FilledButton(
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final store = AppScope.of(context);
              if (store.remote) {
                final navigator = Navigator.of(context);
                try {
                  await store.resetPasswordRemote(_phone.text, _email.text, _password.text);
                  if (!mounted) return;
                  toast(context, 'Kata sandi diganti. Silakan masuk.');
                  navigator.pop();
                } on ActionError catch (e) {
                  if (mounted) toast(context, e.message);
                }
                return;
              }
              final ok = attempt(
                context,
                () => AppScope.of(context).resetPassword(_phone.text, _email.text, _password.text),
                'Kata sandi diganti. Silakan masuk.',
              );
              if (ok) Navigator.pop(context);
            },
            child: const Text('Simpan kata sandi'),
          ),
        ],
      ),
    ),
    );
  }
}
