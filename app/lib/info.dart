/// Halaman bantuan, tentang, ketentuan, notifikasi, dan profil bersama.
library;

import 'package:flutter/material.dart';

import 'auth.dart';
import 'domain.dart';
import 'format.dart';
import 'orders.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';

const appVersion = '3.0.0';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).data.prices;
    final faq = [
      ('Kapan tagihan terbit?', 'Setelah cucian ditimbang kasir. Pesanan satuan dihitung per barang.'),
      (
        'Bagaimana mendapat diskon mahasiswa ${p.studentDiscountPct}%?',
        'Tunjukkan KTM ke kasir. Setelah diverifikasi, diskon berlaku untuk timbangan berikutnya.',
      ),
      (
        'Bukti transfer saya ditolak, lalu bagaimana?',
        'Buka detail pesanan, baca alasannya, lalu unggah foto bukti yang baru.',
      ),
      (
        'Apa gunanya poin?',
        'Setiap Rp100 yang dibayar menjadi 1 poin saat pesanan selesai. ${Bill.voucherPoints} poin bisa ditukar potongan ${rupiah(Bill.voucherValue)}.',
      ),
      ('Bisakah pesanan dibatalkan?', 'Bisa, selama cucian belum dijemput atau ditimbang.'),
      (
        'Saya tidak di kos saat diantar.',
        'Tulis catatan saat memesan, misalnya titip ke penjaga kos. Kurir mengambil foto serah terima.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan')),
      body: PageList(
        children: [
          for (final (q, a) in faq)
            Panel(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                title: Text(q, style: Theme.of(context).textTheme.titleSmall),
                shape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(a)],
              ),
            ),
        ],
      ),
    );
  }
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final remote = AppScope.of(context).remote;
    return Scaffold(
      appBar: AppBar(title: const Text('Ketentuan dan privasi')),
      body: PageList(
        children: [
          Panel(
            child: Text(
              'Draf. Teks ini perlu ditinjau pengelola outlet sebelum aplikasi dipakai pelanggan.\n\n'
              'Layanan: berat ditentukan dari timbangan kasir. Pesanan bisa dibatalkan sebelum dijemput atau ditimbang. '
              'Kosongkan saku sebelum menyerahkan cucian.\n\n'
              '${remote ? 'Data: nama, nomor HP, email, alamat kos, pesanan, dan foto bukti disimpan di server WashTrack serta disinkronkan secara aman dengan token (juga disimpan sementara di perangkat untuk mode offline). Data keluar ke pihak ketiga saat kamu membuka WhatsApp, peta, telepon, atau membagikan nota. ' : 'Data: nama, nomor HP, email, alamat kos, pesanan, dan foto bukti disimpan hanya di perangkat ini. Aplikasi tidak punya server dan tidak mengirim data pesanan. Data keluar dari perangkat saat kamu membuka WhatsApp, peta, telepon, atau membagikan nota. '}'
              'Pemindai QR memakai Google ML Kit, yang dapat mengirim data diagnostik ke Google.',
            ),
          ),
        ],
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final remote = AppScope.of(context).remote;
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang WashTrack')),
      body: PageList(
        children: [
          const SizedBox(height: 16),
          const Center(child: Mascot(size: 96)),
          const SizedBox(height: 16),
          const Center(child: Wordmark(size: 26)),
          const Center(child: Text('Versi $appVersion')),
          const SizedBox(height: 16),
          Panel(
            child: Text(
              'Pelacakan laundry kampus untuk mahasiswa, kasir, kurir, dan pemilik outlet. '
              '${remote ? 'Aplikasi terhubung ke server WashTrack secara real-time dengan dukungan antrean offline.' : 'Versi ini menyimpan data di perangkat, sehingga keempat peran berbagi data pada satu ponsel.'}',
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final items = store.myNotices.where((n) => !_unreadOnly || !n.read).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('Semua'),
                selected: !_unreadOnly,
                onSelected: (_) => setState(() => _unreadOnly = false),
              ),
              ChoiceChip(
                label: Text('Belum dibaca (${store.unreadCount})'),
                selected: _unreadOnly,
                onSelected: (_) => setState(() => _unreadOnly = true),
              ),
              TextButton(
                onPressed: store.unreadCount == 0 ? null : store.markAllRead,
                child: const Text('Tandai semua dibaca'),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const EmptyState(
                  icon: Icons.notifications_none,
                  title: 'Tidak ada notifikasi',
                  message: 'Perubahan status pesanan akan muncul di sini.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final n = items[i];
                    return Panel(
                      color: n.read ? AppColors.mist : Colors.white,
                      onTap: () {
                        store.markRead(n);
                        final o = n.orderId == null ? null : store.orderById(n.orderId!);
                        if (o != null) openOrder(context, o);
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            backgroundColor: AppColors.blush,
                            child: Icon(switch (n.kind) {
                              NoticeKind.status => Icons.local_laundry_service_outlined,
                              NoticeKind.bill => Icons.receipt_long_outlined,
                              NoticeKind.courier => Icons.moped_outlined,
                              NoticeKind.done => Icons.check_circle_outline,
                            }, color: AppColors.plum),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n.title, style: Theme.of(context).textTheme.titleSmall),
                                Text(n.body),
                                const SizedBox(height: 4),
                                Text(
                                  '${ago(n.at, store.now())}${n.read ? '' : ' • Baru'}',
                                  style: Theme.of(context).textTheme.bodySmall!
                                      .copyWith(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifikasi')),
    body: const NotificationsPage(),
  );
}

class MenuTile extends StatelessWidget {
  const MenuTile(this.icon, this.title, this.onTap, {super.key, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: CircleAvatar(
      backgroundColor: AppColors.mist,
      child: Icon(icon, color: AppColors.plum),
    ),
    title: Text(title, style: Theme.of(context).textTheme.titleSmall),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

void push(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, this.extra = const []});
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final u = store.user!;
    final student = u.role == Role.student;
    return PageList(
      children: [
        Panel(
          child: Row(
            children: [
              InitialAvatar(u.name, radius: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.name, style: Theme.of(context).textTheme.titleLarge),
                    Text(u.phone),
                    const SizedBox(height: 6),
                    if (student)
                      Tag(
                        u.verified ? 'Mahasiswa terverifikasi' : 'Belum verifikasi KTM',
                        tone: u.verified ? Tone.success : Tone.warning,
                      )
                    else
                      Tag(u.campus.isEmpty ? u.role.name : u.campus, tone: Tone.plum),
                  ],
                ),
              ),
            ],
          ),
        ),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              MenuTile(
                Icons.manage_accounts_outlined,
                student ? 'Edit profil dan alamat kos' : 'Edit profil',
                () => push(context, const EditProfileScreen()),
              ),
              ...extra,
              MenuTile(Icons.help_outline, 'Bantuan', () => push(context, const FaqScreen())),
              MenuTile(
                Icons.description_outlined,
                'Ketentuan dan privasi',
                () => push(context, const TermsScreen()),
              ),
              MenuTile(Icons.info_outline, 'Tentang WashTrack', () => push(context, const AboutScreen())),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final msg = !store.remote
                ? 'Data tetap tersimpan di perangkat.'
                : store.pendingSync > 0
                ? 'Masih ada ${store.pendingSync} perubahan yang belum terkirim ke server dan akan hilang jika keluar sekarang.'
                : 'Sesi di server akan diakhiri dan cache di perangkat dibersihkan.';
            if (await confirm(
              context,
              title: 'Keluar dari akun?',
              message: msg,
              action: 'Keluar',
            )) {
              await store.logout();
            }
          },
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          icon: const Icon(Icons.logout),
          label: const Text('Keluar'),
        ),
      ],
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final u = AppScope.of(context).user!;
    _name.text = u.name;
    _phone.text = u.phone;
    _email.text = u.email;
    _address.text = u.address;
    _landmark.text = u.landmark;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _address, _landmark]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final student = store.user?.role == Role.student;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profil')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledField('Nama lengkap', _name, icon: Icons.person_outline, validator: requiredField),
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
              if (student) ...[
                LabeledField('Alamat kos dan nomor kamar', _address, validator: requiredField, maxLines: 2),
                LabeledField('Patokan untuk kurir', _landmark, icon: Icons.explore_outlined),
                OutlinedButton.icon(
                  onPressed: () => _address.text.trim().isEmpty
                      ? toast(context, 'Isi alamat dulu.')
                      : openLink(context, mapsUri(_address.text)),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Cek alamat di Google Maps'),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomAction(
        children: [
          FilledButton(
            onPressed: () {
              if (!_form.currentState!.validate()) return;
              final ok = attempt(
                context,
                () => store.updateProfile(
                  name: _name.text,
                  phone: _phone.text,
                  email: _email.text,
                  address: student ? _address.text : null,
                  landmark: student ? _landmark.text : null,
                ),
                'Profil disimpan.',
              );
              if (ok) Navigator.pop(context);
            },
            child: const Text('Simpan perubahan'),
          ),
        ],
      ),
    );
  }
}
