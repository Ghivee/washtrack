import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'auth.dart';
import 'domain.dart';
import 'format.dart';
import 'info.dart';
import 'orders.dart';
import 'scan.dart';
import 'shell.dart';
import 'store.dart';
import 'student.dart';
import 'theme.dart';
import 'ui.dart';

class CashierShell extends StatefulWidget {
  const CashierShell({super.key});

  @override
  State<CashierShell> createState() => _CashierShellState();
}

class _CashierShellState extends State<CashierShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user!;
    return RoleShell(
      index: _index,
      onSelect: (i) => setState(() => _index = i),
      destinations: [
        Destination(
          'Antrean',
          Icons.dashboard_outlined,
          const CashierHome(),
          subtitle: 'Kasir • ${u.campus}',
          actions: [NotifButton(onPressed: () => push(context, const NotificationsScreen()))],
        ),
        const Destination('Input', Icons.post_add_outlined, WalkInPage()),
        Destination(
          'Pindai',
          Icons.qr_code_scanner,
          ScanView(onCode: (id) => push(context, CashierOrderScreen(id))),
        ),
        const Destination('Bayar', Icons.receipt_long_outlined, PaymentsPage()),
        Destination(
          'Profil',
          Icons.person_outline,
          ProfilePage(
            extra: [
              MenuTile(
                Icons.local_laundry_service_outlined,
                'Mesin dan stok',
                () => push(context, const MachinesScreen()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile(this.value, this.label, {super.key, this.icon, this.note});
  final String value;
  final String label;
  final IconData? icon;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) Icon(icon, color: AppColors.plum),
            Text(label, style: t.bodySmall!.copyWith(color: AppColors.muted)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: t.headlineSmall),
            ),
            if (note != null) Text(note!, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Dua kartu per baris; tingginya mengikuti isi sehingga aman saat teks besar.
class TilePairs extends StatelessWidget {
  const TilePairs(this.tiles, {super.key});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => Wrap(
      spacing: 12,
      children: [for (final t in tiles) SizedBox(width: (c.maxWidth - 12) / 2, child: t)],
    ),
  );
}

enum _Queue {
  all('Semua'),
  weigh('Perlu timbang'),
  process('Diproses'),
  ready('Siap'),
  pickup('Menunggu jemput');

  const _Queue(this.label);
  final String label;

  bool match(Order o) => switch (this) {
    _Queue.all => true,
    _Queue.weigh => o.needsWeighing,
    _Queue.process => o.stage.index >= Stage.diterima.index && o.stage.index < Stage.siap.index,
    _Queue.ready => o.stage == Stage.siap,
    _Queue.pickup => o.needsPickup,
  };
}

class CashierHome extends StatefulWidget {
  const CashierHome({super.key});

  @override
  State<CashierHome> createState() => _CashierHomeState();
}

class _CashierHomeState extends State<CashierHome> {
  _Queue _queue = _Queue.all;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final active = store.ordersWhere((o) => o.isActive);
    int count(_Queue q) => active.where(q.match).length;
    final q = _query.toLowerCase();
    final shown = active
        .where(_queue.match)
        .where((o) => q.isEmpty || '${o.id} ${o.customerName} ${o.customerPhone}'.toLowerCase().contains(q))
        .toList();
    return PageList(
      children: [
        Text('Halo, ${store.user!.firstName}', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        TilePairs([
          StatTile('${count(_Queue.weigh)}', 'Perlu timbang', icon: Icons.scale_outlined),
          StatTile('${count(_Queue.process)}', 'Sedang diproses', icon: Icons.local_laundry_service_outlined),
        ]),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Cari kode, nama, atau nomor HP',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final x in _Queue.values)
              ChoiceChip(
                label: Text('${x.label} (${count(x)})'),
                selected: _queue == x,
                onSelected: (_) => setState(() => _queue = x),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          const Panel(child: Text('Tidak ada pesanan yang cocok.'))
        else
          for (final o in shown) OrderCard(o),
      ],
    );
  }
}

class WeightInput extends StatefulWidget {
  const WeightInput({super.key, required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<WeightInput> createState() => _WeightInputState();
}

class _WeightInputState extends State<WeightInput> {
  late final _c = TextEditingController(text: _text(widget.value));

  static String _text(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _set(double v) {
    final clamped = double.parse(v.clamp(0, 50).toStringAsFixed(1));
    _c.text = _text(clamped);
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          IconButton.outlined(
            tooltip: 'Kurangi 0,1 kg',
            onPressed: () => _set(widget.value - .1),
            icon: const Icon(Icons.remove),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _c,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Berat', suffixText: 'kg'),
              onChanged: (v) => widget.onChanged(double.tryParse(v.replaceAll(',', '.')) ?? 0),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Tambah 0,1 kg',
            onPressed: () => _set(widget.value + .1),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final v in [2.0, 3.0, 4.0, 5.0, 7.0])
            ActionChip(label: Text('${_text(v)} kg'), onPressed: () => _set(v)),
        ],
      ),
    ],
  );
}

class CashierOrderScreen extends StatefulWidget {
  const CashierOrderScreen(this.orderId, {super.key});
  final String orderId;

  @override
  State<CashierOrderScreen> createState() => _CashierOrderScreenState();
}

class _CashierOrderScreenState extends State<CashierOrderScreen> {
  double _weight = 3;
  String? _machine;
  int _minutes = 45;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderById(widget.orderId)!;
    final satuan = o.service == ServiceType.satuan;
    final inProcess = o.isActive && o.stage.index >= Stage.diterima.index && o.stage.index < Stage.siap.index;
    final next = inProcess ? Stage.values[o.stage.index + 1] : null;
    final type = next == null ? null : Store.machineFor(next);
    final free = type == null ? const <Machine>[] : store.freeMachines(type);
    final machine = free.any((m) => m.id == _machine) ? _machine : free.firstOrNull?.id;
    final unpaid = o.bill != null && !o.cancelled && o.payStatus != PayStatus.lunas;

    Widget? action;
    if (o.needsWeighing) {
      action = FilledButton.icon(
        onPressed: !satuan && _weight < .5
            ? null
            : () => attempt(context, () => store.weigh(o, _weight), 'Tagihan terbit.'),
        icon: const Icon(Icons.receipt_long_outlined),
        label: const Text('Terbitkan tagihan'),
      );
    } else if (next != null) {
      action = FilledButton(
        onPressed: type != null && machine == null
            ? null
            : () => attempt(
                context,
                () => store.advance(o, machineId: machine, minutes: _minutes),
                'Pindah ke ${next.label}.',
              ),
        child: Text('Lanjut ke ${next.label}', textAlign: TextAlign.center),
      );
    } else if (o.isActive && o.stage == Stage.siap && !o.courierDelivery) {
      action = FilledButton.icon(
        onPressed: o.payStatus == PayStatus.lunas
            ? () => attempt(context, () => store.handOver(o), 'Pesanan selesai.')
            : null,
        icon: const Icon(Icons.check),
        label: Text(
          o.payStatus == PayStatus.lunas ? 'Serahkan ke pelanggan' : 'Lunasi dulu sebelum diserahkan',
          textAlign: TextAlign.center,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Detail pesanan')),
      body: PageList(
        children: [
          OrderHeader(o),
          if (o.deliveryIssue != null && o.isActive)
            Panel(color: AppColors.dangerBg, child: Text('Kendala antar: ${o.deliveryIssue}')),
          if (o.needsPickup) const Panel(child: Text('Menunggu kurir mengonfirmasi penjemputan.')),
          if (o.needsWeighing)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Timbang cucian'),
                  if (satuan)
                    Text('Barang: ${o.quantityLabel}')
                  else ...[
                    const Text('Baca angka timbangan lalu isi di sini.'),
                    const SizedBox(height: 10),
                    WeightInput(value: _weight, onChanged: (v) => setState(() => _weight = v)),
                  ],
                  const Divider(),
                  BillRows(
                    o,
                    store.estimate(o, _weight),
                    quantity: satuan
                        ? o.quantityLabel
                        : '${_weight.toStringAsFixed(1).replaceAll('.', ',')} kg',
                  ),
                ],
              ),
            ),
          if (type != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle('Pilih ${type.label.toLowerCase()}'),
                  if (free.isEmpty)
                    const Text(
                      'Semua unit sedang dipakai atau dalam perawatan.',
                      style: TextStyle(color: AppColors.danger),
                    )
                  else ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in free)
                          ChoiceChip(
                            label: Text(m.name),
                            selected: machine == m.id,
                            onSelected: (_) => setState(() => _machine = m.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Durasi', style: Theme.of(context).textTheme.titleSmall),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in [20, 30, 45, 60])
                          ChoiceChip(
                            label: Text('$m menit'),
                            selected: _minutes == m,
                            onSelected: (_) => setState(() => _minutes = m),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          if (!o.needsWeighing) BillPanel(o),
          if (o.payStatus == PayStatus.menunggu)
            FilledButton.tonal(
              onPressed: () => push(context, VerifyPaymentScreen(o.id)),
              child: const Text('Periksa bukti pembayaran'),
            ),
          if (unpaid && o.payStatus != PayStatus.menunggu)
            OutlinedButton.icon(
              onPressed: () async {
                if (await confirm(
                      context,
                      title: 'Terima tunai?',
                      message: '${rupiah(o.total)} dari ${o.customerName}',
                      action: 'Sudah diterima',
                    ) &&
                    context.mounted) {
                  attempt(context, () => store.receiveCash(o), 'Pembayaran dicatat.');
                }
              },
              icon: const Icon(Icons.payments_outlined),
              label: Text('Terima tunai ${rupiah(o.total)}'),
            ),
          const SizedBox(height: 8),
          if (o.bill != null) ...[
            OutlinedButton.icon(
              onPressed: () => push(context, LabelScreen(o.id)),
              icon: const Icon(Icons.qr_code),
              label: const Text('Label kantong'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => push(context, ReceiptScreen(o.id)),
              icon: const Icon(Icons.receipt_outlined),
              label: const Text('Nota digital'),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            onPressed: () => openLink(
              context,
              whatsappUri(
                o.customerPhone,
                'Halo ${o.customerName}, pesanan ${o.id}: ${stageText(o)}.${unpaid ? ' Tagihan ${rupiah(o.total)}.' : ''}',
              ),
            ),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Kabari lewat WhatsApp'),
          ),
          const SizedBox(height: 8),
          OrderTimeline(o),
        ],
      ),
      bottomNavigationBar: action == null ? null : BottomAction(children: [action]),
    );
  }
}

class LabelScreen extends StatelessWidget {
  const LabelScreen(this.orderId, {super.key});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final o = AppScope.of(context).orderById(orderId)!;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Label kantong')),
      body: PageList(
        children: [
          Panel(
            child: Column(
              children: [
                Text(o.id, style: t.titleLarge),
                Text(o.customerName, style: t.titleMedium),
                if (o.address.isNotEmpty) Text(o.address, textAlign: TextAlign.center),
                const Divider(),
                KeyValue('Layanan', o.service.label),
                KeyValue('Jumlah', o.quantityLabel),
                KeyValue('Masuk', dateTime(o.createdAt)),
                KeyValue('Janji selesai', dateTime(o.dueAt)),
                KeyValue('Parfum', o.perfume.label),
                if (o.note.isNotEmpty) KeyValue('Catatan', o.note),
                const SizedBox(height: 12),
                OrderQr(o.id, size: 200),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAction(
        children: [
          FilledButton.icon(
            onPressed: () async {
              try {
                await Printing.layoutPdf(onLayout: (_) => labelPdf(o), format: roll58, name: 'label-${o.id}');
              } catch (_) {
                if (context.mounted) toast(context, 'Layanan cetak tidak tersedia.');
              }
            },
            icon: const Icon(Icons.print_outlined),
            label: const Text('Cetak label 58 mm'),
          ),
        ],
      ),
    );
  }
}

class WalkInPage extends StatefulWidget {
  const WalkInPage({super.key});

  @override
  State<WalkInPage> createState() => _WalkInPageState();
}

class _WalkInPageState extends State<WalkInPage> {
  bool _verify = false;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Pesanan baru')),
              ButtonSegment(value: true, label: Text('Validasi KTM')),
            ],
            selected: {_verify},
            onSelectionChanged: (s) => setState(() => _verify = s.first),
          ),
        ),
      ),
      Expanded(child: _verify ? const _VerifyList() : const _WalkInForm()),
    ],
  );
}

class _VerifyList extends StatelessWidget {
  const _VerifyList();

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final students = store.data.users.where((u) => u.role == Role.student).toList()
      ..sort((a, b) => (a.verified ? 1 : 0) - (b.verified ? 1 : 0));
    if (students.isEmpty) {
      return const EmptyState(
        icon: Icons.badge_outlined,
        title: 'Belum ada mahasiswa',
        message: 'Akun yang mendaftar akan muncul di sini.',
      );
    }
    return PageList(
      children: [
        for (final u in students)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u.name, style: Theme.of(context).textTheme.titleMedium),
                Text('${u.phone}\n${u.email}'),
                const SizedBox(height: 8),
                if (u.verified)
                  const Tag('Terverifikasi', tone: Tone.success)
                else
                  FilledButton.tonal(
                    onPressed: () async {
                      if (await confirm(
                            context,
                            title: 'KTM sudah dicek?',
                            message: 'Pastikan nama di KTM sama: ${u.name}.',
                            action: 'Verifikasi',
                          ) &&
                          context.mounted) {
                        attempt(context, () => store.verifyStudent(u.id), 'Diskon mahasiswa diaktifkan.');
                      }
                    },
                    child: const Text('Verifikasi KTM'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WalkInForm extends StatefulWidget {
  const _WalkInForm();

  @override
  State<_WalkInForm> createState() => _WalkInFormState();
}

class _WalkInFormState extends State<_WalkInForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  ServiceType _service = ServiceType.reguler;
  Perfume _perfume = Perfume.sakura;
  final Map<UnitItem, int> _items = {};
  double _weight = 3;
  bool _delivery = false;
  int _formVersion = 0;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final store = AppScope.of(context);
    Order? o;
    attempt(context, () {
      o = store.createWalkIn(
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        service: _service,
        perfume: _perfume,
        note: _note.text,
        weightKg: _weight,
        courierDelivery: _delivery,
        items: _service == ServiceType.satuan ? _items : const {},
      );
    }, 'Pesanan disimpan.');
    if (o == null) return;
    setState(() {
      for (final c in [_name, _phone, _address, _note]) {
        c.clear();
      }
      _items.clear();
      _weight = 3;
      _delivery = false;
      _formVersion++;
    });
    push(context, LabelScreen(o!.id));
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final p = store.data.prices;
    final account = store.findByLogin(_phone.text);
    final student = account?.role == Role.student && account!.verified;
    final bill = Bill.calculate(
      prices: p,
      service: _service,
      weightKg: _weight,
      items: _items,
      perfume: _perfume,
      studentDiscount: student,
      useVoucher: false,
    );
    final valid = _service == ServiceType.satuan ? _items.values.any((v) => v > 0) : _weight >= .5;
    return Column(
      children: [
        Expanded(
          child: PageList(
            children: [
              const SectionTitle('Pelanggan'),
              LabeledField('Nama lengkap', _name, icon: Icons.person_outline),
              LabeledField(
                'Nomor WhatsApp',
                _phone,
                icon: Icons.phone_outlined,
                keyboard: TextInputType.phone,
                onChanged: (_) => setState(() {}),
              ),
              if (student)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Tag('${account.name}: diskon mahasiswa aktif', tone: Tone.success),
                ),
              const SectionTitle('Layanan'),
              ServicePicker(value: _service, onChanged: (s) => setState(() => _service = s)),
              if (_service == ServiceType.satuan)
                Panel(
                  child: Column(
                    children: [
                      for (final i in UnitItem.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: QtyStepper(
                            label: i.label,
                            value: _items[i] ?? 0,
                            onChanged: (v) => setState(() => _items[i] = v),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Panel(
                  child: WeightInput(
                    key: ValueKey(_formVersion),
                    value: _weight,
                    onChanged: (v) => setState(() => _weight = v),
                  ),
                ),
              const SectionTitle('Parfum'),
              PerfumePicker(value: _perfume, onChanged: (v) => setState(() => _perfume = v)),
              const SizedBox(height: 12),
              LabeledField('Catatan', _note, maxLines: 2),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Diantar kurir setelah selesai'),
                value: _delivery,
                onChanged: (v) => setState(() => _delivery = v),
              ),
              if (_delivery) LabeledField('Alamat antar', _address, maxLines: 2),
            ],
          ),
        ),
        BottomAction(
          children: [
            KeyValue('Total', rupiah(bill.total), strong: true),
            FilledButton.icon(
              onPressed: valid ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Simpan dan buat label'),
            ),
          ],
        ),
      ],
    );
  }
}

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final waiting = store.ordersWhere((o) => !o.cancelled && o.payStatus == PayStatus.menunggu);
    final unpaid = store.ordersWhere(
      (o) =>
          !o.cancelled &&
          o.bill != null &&
          (o.payStatus == PayStatus.belum || o.payStatus == PayStatus.ditolak),
    );
    int sum(List<Order> l) => l.fold(0, (s, o) => s + o.total);
    return PageList(
      children: [
        TilePairs([
          StatTile(rupiah(sum(waiting)), 'Menunggu verifikasi', note: '${waiting.length} bukti'),
          StatTile(rupiah(sum(unpaid)), 'Belum dibayar', note: '${unpaid.length} tagihan'),
        ]),
        const SectionTitle('Perlu diperiksa'),
        if (waiting.isEmpty)
          const Panel(child: Text('Tidak ada bukti yang menunggu.'))
        else
          for (final o in waiting)
            OrderCard(
              o,
              footer: FilledButton(
                onPressed: () => push(context, VerifyPaymentScreen(o.id)),
                child: const Text('Periksa bukti'),
              ),
            ),
        const SectionTitle('Belum dibayar'),
        if (unpaid.isEmpty)
          const Panel(child: Text('Semua tagihan sudah dibayar.'))
        else
          for (final o in unpaid) OrderCard(o),
      ],
    );
  }
}

class VerifyPaymentScreen extends StatelessWidget {
  const VerifyPaymentScreen(this.orderId, {super.key});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderById(orderId)!;
    final waiting = o.payStatus == PayStatus.menunggu;
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi pembayaran')),
      body: PageList(
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.id, style: Theme.of(context).textTheme.bodySmall),
                Text(o.customerName, style: Theme.of(context).textTheme.titleLarge),
                KeyValue('Tagihan', rupiah(o.total), strong: true),
                KeyValue('Metode', o.payMethod?.label ?? '-'),
                KeyValue('Rekening tujuan', '${store.data.prices.bankName} ${store.data.prices.bankAccount}'),
                const SizedBox(height: 8),
                payTag(o),
              ],
            ),
          ),
          if (o.proofPath == null)
            const Panel(child: Text('Pesanan contoh ini tidak menyertakan foto bukti.'))
          else
            PhotoView(o.proofPath, label: 'Bukti pembayaran', height: 340),
          const SizedBox(height: 12),
          const Panel(
            child: Text(
              'Cocokkan nominal, nama pengirim, dan waktu dengan mutasi rekening sebelum menyetujui.',
            ),
          ),
        ],
      ),
      bottomNavigationBar: waiting
          ? BottomAction(
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                  onPressed: () {
                    if (attempt(context, () => store.approvePayment(o), 'Ditandai lunas.')) {
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Tandai lunas'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  onPressed: () async {
                    final reason = await askText(
                      context,
                      title: 'Tolak bukti',
                      label: 'Alasan',
                      action: 'Tolak',
                    );
                    if (reason == null || !context.mounted) return;
                    if (attempt(context, () => store.rejectPayment(o, reason), 'Bukti ditolak.')) {
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Tolak bukti'),
                ),
              ],
            )
          : null,
    );
  }
}

class MachinesScreen extends StatelessWidget {
  const MachinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final liters = store.data.detergentLiters;
    return Scaffold(
      appBar: AppBar(title: const Text('Mesin dan stok')),
      body: PageList(
        children: [
          Panel(
            color: liters < 5 ? AppColors.warningBg : Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Stok deterjen', style: Theme.of(context).textTheme.titleMedium),
                Text(
                  '${liters.toStringAsFixed(1).replaceAll('.', ',')} liter, cukup untuk sekitar ${(liters / Store.detergentPerKg).floor()} kg cucian.',
                ),
                if (liters < 5) const Text('Stok menipis. Pesan ulang ke pemasok.'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final v = await askText(
                      context,
                      title: 'Tambah stok',
                      label: 'Liter',
                      action: 'Tambah',
                      keyboard: TextInputType.number,
                    );
                    if (v != null && context.mounted) {
                      attempt(
                        context,
                        () => store.addDetergent(double.tryParse(v.replaceAll(',', '.')) ?? 0),
                        'Stok ditambah.',
                      );
                    }
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah stok'),
                ),
              ],
            ),
          ),
          for (final type in MachineType.values) ...[
            SectionTitle(type.label),
            for (final m in store.data.machines.where((m) => m.type == type)) _MachineRow(m),
          ],
        ],
      ),
    );
  }
}

class _MachineRow extends StatelessWidget {
  const _MachineRow(this.machine);
  final Machine machine;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderOnMachine(machine.id);
    return Panel(
      padding: EdgeInsets.zero,
      onTap: o == null ? null : () => openOrder(context, o),
      child: ListTile(
        title: Text(machine.name, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(
          o != null
              ? '${timeLeft(o, store.now())}\n${o.customerName}'
              : machine.maintenance
              ? 'Dalam perawatan'
              : 'Siap dipakai',
        ),
        trailing: o != null
            ? const Icon(Icons.chevron_right)
            : TextButton(
                onPressed: () => attempt(context, () => store.toggleMaintenance(machine)),
                child: Text(machine.maintenance ? 'Aktifkan' : 'Rawat'),
              ),
      ),
    );
  }
}
