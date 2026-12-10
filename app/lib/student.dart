import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'domain.dart';
import 'format.dart';
import 'info.dart';
import 'orders.dart';
import 'shell.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';

const outletPhone = '0813-1111-2222';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key});

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> {
  int _index = 0;
  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    return RoleShell(
      index: _index,
      onSelect: _go,
      destinations: [
        Destination(
          'Beranda',
          Icons.home_outlined,
          StudentHome(onSeeOrders: () => _go(1)),
          actions: [NotifButton(onPressed: () => _go(2))],
        ),
        const Destination('Pesanan', Icons.local_laundry_service_outlined, MyOrdersPage()),
        const Destination('Notifikasi', Icons.notifications_outlined, NotificationsPage()),
        Destination(
          'Profil',
          Icons.person_outline,
          ProfilePage(
            extra: [
              MenuTile(
                Icons.sell_outlined,
                'Voucher dan poin',
                () => push(context, const PointsScreen()),
                subtitle: '${store.user!.points} poin',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class StudentHome extends StatelessWidget {
  const StudentHome({super.key, required this.onSeeOrders});
  final VoidCallback onSeeOrders;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final u = store.user!;
    final t = Theme.of(context).textTheme;
    final p = store.data.prices;
    final orders = store.myOrders;
    final active = orders.where((o) => o.isActive).toList();
    final past = orders.where((o) => !o.isActive && !o.cancelled).take(2).toList();
    return PageList(
      children: [
        Row(
          children: [
            InitialAvatar(u.name, radius: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Halo, ${u.firstName}', style: t.headlineSmall),
                  Text(
                    u.address.isEmpty ? 'Alamat kos belum diisi' : u.address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall!.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (active.isEmpty)
          const Panel(child: Text('Belum ada cucian yang berjalan. Pesan jemputan kapan saja.'))
        else
          for (final o in active) ActiveOrderCard(o),
        FilledButton.icon(
          onPressed: () => push(context, const CreateOrderScreen()),
          icon: const Icon(Icons.shopping_basket_outlined),
          label: const Text('Pesan laundry'),
        ),
        const SizedBox(height: 14),
        Panel(
          color: AppColors.blush,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Daftar harga', style: t.titleMedium),
              const SizedBox(height: 4),
              KeyValue(ServiceType.reguler.label, '${rupiah(p.regulerPerKg)}/kg'),
              KeyValue(ServiceType.express.label, '${rupiah(p.expressPerKg)}/kg'),
              for (final e in p.units.entries) KeyValue(e.key.label, rupiah(e.value)),
              const SizedBox(height: 6),
              Text(
                u.verified
                    ? 'Diskon mahasiswa ${p.studentDiscountPct}% aktif untukmu.'
                    : 'Diskon ${p.studentDiscountPct}% setelah KTM diverifikasi kasir.',
                style: t.titleSmall!.copyWith(color: AppColors.plum),
              ),
            ],
          ),
        ),
        SectionTitle(
          'Pesanan terakhir',
          trailing: TextButton(onPressed: onSeeOrders, child: const Text('Lihat semua')),
        ),
        if (past.isEmpty)
          const Panel(child: Text('Riwayat muncul setelah pesanan pertama selesai.'))
        else
          for (final o in past) OrderCard(o, footer: ReorderButton(o)),
      ],
    );
  }
}

class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final o = order;
    final m = store.machineById(o.machineId);
    return Panel(
      onTap: () => openOrder(context, o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pesanan aktif', style: t.bodySmall!.copyWith(color: AppColors.muted)),
          Text(o.id, style: t.titleLarge),
          Text('${o.service.label} • ${o.quantityLabel}'),
          if (m != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Tag(machineStatus(m, o, store.now()), tone: Tone.plum),
            ),
          const SizedBox(height: 12),
          StageDots(o.stage),
          const Divider(),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Target ${dateTime(o.dueAt)}', style: t.titleSmall),
              payTag(o),
            ],
          ),
        ],
      ),
    );
  }
}

class ReorderButton extends StatelessWidget {
  const ReorderButton(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => push(context, CreateOrderScreen(template: order)),
    icon: const Icon(Icons.replay),
    label: const Text('Pesan ulang'),
  );
}

class MyOrdersPage extends StatefulWidget {
  const MyOrdersPage({super.key});

  @override
  State<MyOrdersPage> createState() => _MyOrdersPageState();
}

class _MyOrdersPageState extends State<MyOrdersPage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final all = AppScope.of(context).myOrders;
    final running = all.where((o) => o.isActive).toList();
    final done = all.where((o) => !o.isActive).toList();
    final shown = _done ? done : running;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text('Berjalan (${running.length})')),
                ButtonSegment(value: true, label: Text('Selesai (${done.length})')),
              ],
              selected: {_done},
              onSelectionChanged: (s) => setState(() => _done = s.first),
            ),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  icon: Icons.local_laundry_service_outlined,
                  title: _done ? 'Belum ada riwayat' : 'Tidak ada cucian berjalan',
                  message: _done
                      ? 'Pesanan yang selesai tersimpan di sini.'
                      : 'Pesan laundry dan pantau tahapnya di sini.',
                  action: FilledButton(
                    onPressed: () => push(context, const CreateOrderScreen()),
                    child: const Text('Pesan laundry'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => OrderCard(
                    shown[i],
                    footer: _done ? ReorderButton(shown[i]) : StageDots(shown[i].stage),
                  ),
                ),
        ),
      ],
    );
  }
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton.outlined(
        tooltip: 'Kurangi $label',
        onPressed: value > 0 ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      SizedBox(
        width: 36,
        child: Text('$value', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
      ),
      IconButton.filled(
        tooltip: 'Tambah $label',
        onPressed: value < 20 ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ],
  );
}

/// Pilihan tunggal berbentuk baris, dipakai untuk layanan dan metode.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.trailing,
    required this.icon,
  });
  final String title;
  final String? subtitle;
  final String? trailing;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Panel(
        color: selected ? AppColors.blush : Colors.white,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          children: [
            Icon(selected ? Icons.check_circle : icon, color: AppColors.plum),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.titleSmall),
                  if (subtitle != null) Text(subtitle!, style: t.bodySmall!.copyWith(color: AppColors.muted)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), Text(trailing!, style: t.titleSmall)],
          ],
        ),
      ),
    );
  }
}

class PerfumePicker extends StatelessWidget {
  const PerfumePicker({super.key, required this.value, required this.onChanged});
  final Perfume value;
  final ValueChanged<Perfume> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).data.prices;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final x in Perfume.values)
          ChoiceChip(
            label: Text('${x.label} ${p.perfumeFee(x) == 0 ? '(gratis)' : '(+${rupiah(p.perfumeFee(x))})'}'),
            selected: value == x,
            onSelected: (_) => onChanged(x),
          ),
      ],
    );
  }
}

class ServicePicker extends StatelessWidget {
  const ServicePicker({super.key, required this.value, required this.onChanged});
  final ServiceType value;
  final ValueChanged<ServiceType> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).data.prices;
    return Column(
      children: [
        for (final s in ServiceType.values)
          ChoiceRow(
            icon: switch (s) {
              ServiceType.reguler => Icons.local_laundry_service_outlined,
              ServiceType.express => Icons.schedule,
              ServiceType.satuan => Icons.bed_outlined,
            },
            title: s.label,
            subtitle: s.description,
            trailing: s == ServiceType.satuan ? 'per barang' : '${rupiah(p.perKg(s))}/kg',
            selected: value == s,
            onTap: () => onChanged(s),
          ),
      ],
    );
  }
}

class CreateOrderScreen extends StatefulWidget {
  const CreateOrderScreen({super.key, this.template});

  /// Pesanan lama yang disalin lewat "Pesan ulang".
  final Order? template;

  @override
  State<CreateOrderScreen> createState() => _CreateOrderScreenState();
}

class _CreateOrderScreenState extends State<CreateOrderScreen> {
  late ServiceType _service = widget.template?.service ?? ServiceType.reguler;
  late Perfume _perfume = widget.template?.perfume ?? Perfume.sakura;
  late final Map<UnitItem, int> _items = Map.of(widget.template?.items ?? {});
  late bool _pickup = widget.template?.courierPickup ?? true;
  late bool _delivery = widget.template?.courierDelivery ?? true;
  late final _note = TextEditingController(text: widget.template?.note ?? '');
  bool _voucher = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    final store = AppScope.of(context);
    if (_service == ServiceType.satuan && !_items.values.any((v) => v > 0)) {
      toast(context, 'Pilih minimal satu barang satuan.');
      return;
    }
    if ((_pickup || _delivery) && store.user!.address.isEmpty) {
      toast(context, 'Lengkapi alamat kos dulu.');
      return;
    }
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Konfirmasi pesanan', style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 8),
              KeyValue('Layanan', _service.label),
              KeyValue('Penyerahan', _pickup ? 'Dijemput kurir' : 'Antar ke outlet'),
              KeyValue('Pengembalian', _delivery ? 'Diantar kurir' : 'Ambil di outlet'),
              if (_pickup || _delivery) KeyValue('Alamat', store.user!.address),
              KeyValue('Parfum', _perfume.label),
              if (_voucher) KeyValue('Voucher', rupiah(-Bill.voucherValue)),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kirim pesanan')),
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ubah lagi')),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    Order? created;
    attempt(context, () {
      created = store.createOrder(
        service: _service,
        perfume: _perfume,
        note: _note.text,
        courierPickup: _pickup,
        courierDelivery: _delivery,
        items: _service == ServiceType.satuan ? _items : const {},
        useVoucher: _voucher,
      );
    }, 'Pesanan dibuat.');
    if (created != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => StudentOrderScreen(created!.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final u = store.user!;
    final p = store.data.prices;
    final satuan = _service == ServiceType.satuan;
    final estimate = Bill.calculate(
      prices: p,
      service: _service,
      weightKg: 0,
      items: _items,
      perfume: _perfume,
      studentDiscount: u.verified,
      useVoucher: _voucher,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Pesan laundry')),
      body: PageList(
        children: [
          const SectionTitle('Layanan'),
          ServicePicker(value: _service, onChanged: (s) => setState(() => _service = s)),
          if (satuan)
            Panel(
              child: Column(
                children: [
                  for (final i in UnitItem.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: QtyStepper(
                        label: '${i.label} (${rupiah(p.units[i]!)})',
                        value: _items[i] ?? 0,
                        onChanged: (v) => setState(() => _items[i] = v),
                      ),
                    ),
                ],
              ),
            ),
          const SectionTitle('Penyerahan cucian'),
          ChoiceRow(
            icon: Icons.moped_outlined,
            title: 'Dijemput kurir',
            subtitle: 'Gratis untuk area kos',
            selected: _pickup,
            onTap: () => setState(() => _pickup = true),
          ),
          ChoiceRow(
            icon: Icons.storefront_outlined,
            title: 'Antar sendiri ke outlet',
            subtitle: 'Serahkan di kasir',
            selected: !_pickup,
            onTap: () => setState(() => _pickup = false),
          ),
          const SectionTitle('Setelah selesai'),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Diantar kurir'),
                selected: _delivery,
                onSelected: (_) => setState(() => _delivery = true),
              ),
              ChoiceChip(
                label: const Text('Ambil di outlet'),
                selected: !_delivery,
                onSelected: (_) => setState(() => _delivery = false),
              ),
            ],
          ),
          if (_pickup || _delivery) ...[
            const SectionTitle('Alamat'),
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined, color: AppColors.plum),
                title: Text(u.address.isEmpty ? 'Alamat belum diisi' : u.address),
                subtitle: u.landmark.isEmpty ? null : Text(u.landmark),
                trailing: const Icon(Icons.edit_outlined, semanticLabel: 'Ubah alamat'),
                onTap: () => push(context, const EditProfileScreen()),
              ),
            ),
          ],
          const SectionTitle('Parfum'),
          PerfumePicker(value: _perfume, onChanged: (v) => setState(() => _perfume = v)),
          const SectionTitle('Catatan khusus'),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Catatan untuk staf',
              hintText: 'Pisahkan kemeja putih',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Pakai ${Bill.voucherPoints} poin, potong ${rupiah(Bill.voucherValue)}'),
            subtitle: Text('Poinmu: ${u.points}'),
            value: _voucher,
            onChanged: u.points >= Bill.voucherPoints ? (v) => setState(() => _voucher = v) : null,
          ),
        ],
      ),
      bottomNavigationBar: BottomAction(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              satuan
                  ? 'Perkiraan total ${rupiah(estimate.total)}'
                  : 'Total dihitung setelah cucian ditimbang.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          FilledButton(onPressed: _review, child: const Text('Periksa pesanan')),
        ],
      ),
    );
  }
}

class StudentOrderScreen extends StatelessWidget {
  const StudentOrderScreen(this.orderId, {super.key});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderById(orderId)!;
    final canPay =
        o.bill != null &&
        !o.cancelled &&
        (o.payStatus == PayStatus.belum || o.payStatus == PayStatus.ditolak);
    return Scaffold(
      appBar: AppBar(title: const Text('Lacak pesanan')),
      body: PageList(
        children: [
          OrderHeader(o),
          if (o.deliveryIssue != null && o.isActive)
            Panel(color: AppColors.dangerBg, child: Text('Kendala antar: ${o.deliveryIssue}')),
          OrderTimeline(o),
          BillPanel(o),
          if (o.deliveryPhotoPath != null)
            Panel(child: PhotoView(o.deliveryPhotoPath, label: 'Foto serah terima')),
          if (o.bill != null && !o.cancelled)
            OutlinedButton.icon(
              onPressed: () => push(context, ReceiptScreen(o.id)),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Lihat nota digital'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openLink(
              context,
              whatsappUri(outletPhone, 'Halo, saya ingin bertanya soal pesanan ${o.id}.'),
            ),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Tanya staf lewat WhatsApp'),
          ),
          if (o.canCancel)
            TextButton(
              onPressed: () async {
                if (await confirm(
                      context,
                      title: 'Batalkan pesanan?',
                      message: o.id,
                      action: 'Batalkan pesanan',
                    ) &&
                    context.mounted) {
                  attempt(context, () => store.cancel(o), 'Pesanan dibatalkan.');
                }
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Batalkan pesanan'),
            ),
        ],
      ),
      bottomNavigationBar: canPay
          ? BottomAction(
              children: [
                FilledButton.icon(
                  onPressed: () => push(context, PaymentScreen(o.id)),
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(
                    o.payStatus == PayStatus.ditolak
                        ? 'Unggah ulang bukti • ${rupiah(o.total)}'
                        : 'Bayar • ${rupiah(o.total)}',
                  ),
                ),
              ],
            )
          : null,
    );
  }
}

class PaymentScreen extends StatefulWidget {
  const PaymentScreen(this.orderId, {super.key});
  final String orderId;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  PayMethod _method = PayMethod.transfer;
  String? _proof;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderById(widget.orderId)!;
    final p = store.data.prices;
    final t = Theme.of(context).textTheme;
    final cod = _method == PayMethod.cod;
    return Scaffold(
      appBar: AppBar(title: const Text('Pembayaran')),
      body: PageList(
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.id, style: t.bodySmall),
                Text(rupiah(o.total), style: t.headlineMedium),
                Text('${o.service.label} • ${o.quantityLabel}'),
                const SizedBox(height: 8),
                payTag(o),
                if (o.rejectReason != null)
                  Text('Alasan ditolak: ${o.rejectReason}', style: const TextStyle(color: AppColors.danger)),
              ],
            ),
          ),
          const SectionTitle('Cara bayar'),
          Wrap(
            spacing: 8,
            children: [
              for (final m in [PayMethod.transfer, PayMethod.qris, if (o.courierDelivery) PayMethod.cod])
                ChoiceChip(
                  label: Text(m.label),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_method == PayMethod.transfer)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bank ${p.bankName}', style: t.bodySmall),
                  SelectableText(p.bankAccount, style: t.titleLarge),
                  Text('a.n. ${p.bankHolder}'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: p.bankAccount.replaceAll(RegExp(r'\D'), '')),
                      );
                      if (context.mounted) toast(context, 'Nomor rekening disalin.');
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Salin nomor rekening'),
                  ),
                ],
              ),
            ),
          if (_method == PayMethod.qris)
            const Panel(
              child: Text(
                'Pindai stiker QRIS di meja kasir atau minta ke kurir, lalu unggah tangkapan layar buktinya di bawah.',
              ),
            ),
          if (cod)
            Panel(child: Text('Siapkan uang pas ${rupiah(o.total)} saat kurir mengantar.'))
          else ...[
            const SectionTitle('Bukti pembayaran'),
            PhotoView(_proof, label: 'Bukti pembayaran'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final path = await pickPhoto(context);
                if (path != null && mounted) setState(() => _proof = path);
              },
              icon: const Icon(Icons.upload_outlined),
              label: Text(_proof == null ? 'Pilih foto bukti' : 'Ganti foto'),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomAction(
        children: [
          FilledButton(
            onPressed: !cod && _proof == null
                ? null
                : () {
                    final ok = attempt(
                      context,
                      () => cod ? store.chooseCod(o) : store.submitProof(o, _method, _proof),
                      cod ? 'Dibayar saat diantar.' : 'Bukti terkirim, menunggu verifikasi kasir.',
                    );
                    if (ok) Navigator.pop(context);
                  },
            child: Text(cod ? 'Bayar saat diantar' : 'Kirim bukti pembayaran'),
          ),
        ],
      ),
    );
  }
}

class PointsScreen extends StatelessWidget {
  const PointsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user!;
    final t = Theme.of(context).textTheme;
    final vouchers = u.points ~/ Bill.voucherPoints;
    return Scaffold(
      appBar: AppBar(title: const Text('Voucher dan poin')),
      body: PageList(
        children: [
          Panel(
            color: AppColors.blush,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${u.points} poin', style: t.headlineMedium),
                Text('Cukup untuk $vouchers voucher potongan ${rupiah(Bill.voucherValue)}.'),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: (u.points % Bill.voucherPoints) / Bill.voucherPoints,
                  semanticsLabel: 'Kemajuan menuju voucher berikutnya',
                ),
                const SizedBox(height: 4),
                Text(
                  '${Bill.voucherPoints - u.points % Bill.voucherPoints} poin lagi untuk voucher berikutnya.',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const Panel(
            child: Text(
              'Setiap Rp100 yang dibayar menjadi 1 poin saat pesanan selesai. Aktifkan voucher saat membuat pesanan.',
            ),
          ),
          FilledButton(
            onPressed: () => push(context, const CreateOrderScreen()),
            child: const Text('Pesan laundry'),
          ),
        ],
      ),
    );
  }
}
