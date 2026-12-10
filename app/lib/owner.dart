import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'auth.dart';
import 'cashier.dart';
import 'domain.dart';
import 'format.dart';
import 'info.dart';
import 'orders.dart';
import 'reports.dart';
import 'shell.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';

class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key});

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user!;
    return RoleShell(
      index: _index,
      onSelect: (i) => setState(() => _index = i),
      destinations: [
        Destination(
          'Dasbor',
          Icons.dashboard_outlined,
          const _Dashboard(),
          subtitle: 'Pemilik • ${u.campus}',
        ),
        const Destination('Laporan', Icons.receipt_long_outlined, _Report()),
        Destination(
          'Profil',
          Icons.person_outline,
          ProfilePage(
            extra: [
              MenuTile(Icons.sell_outlined, 'Tarif dan rekening', () => push(context, const PricesScreen())),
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

class PeriodPicker extends StatelessWidget {
  const PeriodPicker({super.key, required this.value, required this.onChanged});
  final Period value;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final p in Period.values)
        ChoiceChip(label: Text(p.label), selected: value == p, onSelected: (_) => onChanged(p)),
    ],
  );
}

class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.points});
  final List<DayPoint> points;

  @override
  Widget build(BuildContext context) {
    final max = points.fold(0, (m, p) => p.revenue > m ? p.revenue : m);
    if (max == 0) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Belum ada pembayaran dalam 7 hari ini.'),
      );
    }
    const style = TextStyle(fontSize: 11, color: AppColors.muted);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final p in points)
          Expanded(
            child: Semantics(
              label: '${shortDate(p.day)}: ${rupiah(p.revenue)}, ${p.orders} pesanan',
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(rupiahShort(p.revenue), style: style),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 4 + 110 * p.revenue / max,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: p.revenue == max ? AppColors.plum : AppColors.pink,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${p.day.day}', style: style),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Dashboard extends StatefulWidget {
  const _Dashboard();

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  Period _period = Period.day;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final now = store.now();
    final s = Summary.of(store.data, _period, now);
    final before = Summary.of(store.data, _period, now, offset: 1);
    final active = store.ordersWhere((o) => o.isActive);
    final owed = store.ordersWhere((o) => !o.cancelled && o.bill != null && o.payStatus != PayStatus.lunas);
    final machines = store.data.machines;
    final busy = machines.where((m) => store.orderOnMachine(m.id) != null).length;
    final down = machines.where((m) => m.maintenance).length;
    final change = before.revenue == 0 ? null : ((s.revenue - before.revenue) / before.revenue * 100).round();
    final t = Theme.of(context).textTheme;
    return PageList(
      children: [
        Text('Halo, ${store.user!.firstName}', style: t.headlineSmall),
        const SizedBox(height: 8),
        PeriodPicker(value: _period, onChanged: (p) => setState(() => _period = p)),
        const SizedBox(height: 8),
        Panel(
          color: AppColors.blush,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pendapatan ${_period.label.toLowerCase()}'),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(rupiah(s.revenue), style: t.headlineMedium),
              ),
              Text(
                change == null
                    ? 'Belum ada pembanding.'
                    : '${change >= 0 ? 'Naik' : 'Turun'} ${change.abs()}% dari periode sebelumnya (${rupiah(before.revenue)}).',
                style: t.bodySmall,
              ),
            ],
          ),
        ),
        TilePairs([
          StatTile(
            '${s.created.length}',
            'Pesanan masuk',
            note: '${s.kilos.toStringAsFixed(1).replaceAll('.', ',')} kg',
          ),
          StatTile(
            rupiah(owed.fold(0, (a, o) => a + o.total)),
            'Belum lunas',
            note: '${owed.length} tagihan',
          ),
        ]),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Pendapatan 7 hari'),
              BarChart(points: dailyTrend(store.data, now)),
            ],
          ),
        ),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle('Beban kerja (${active.length} aktif)'),
              if (active.isEmpty)
                const Text('Tidak ada pesanan aktif.')
              else
                for (final stage in Stage.values.where((x) => x != Stage.selesai))
                  _LoadRow(stage.label, active.where((o) => o.stage == stage).length, active.length),
            ],
          ),
        ),
        Panel(
          padding: EdgeInsets.zero,
          onTap: () => push(context, const MachinesScreen()),
          child: ListTile(
            leading: const Icon(Icons.local_laundry_service_outlined, color: AppColors.plum),
            title: Text('$busy dari ${machines.length} unit dipakai', style: t.titleSmall),
            subtitle: Text(
              '$down dalam perawatan. Deterjen ${store.data.detergentLiters.toStringAsFixed(1).replaceAll('.', ',')} liter.',
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SectionTitle('Pesanan aktif terbaru'),
        for (final o in active.take(3)) OrderCard(o),
      ],
    );
  }
}

class _LoadRow extends StatelessWidget {
  const _LoadRow(this.label, this.count, this.total);
  final String label;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text('$count', style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: count / total,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            backgroundColor: AppColors.mist,
          ),
        ],
      ),
    ),
  );
}

class _Report extends StatefulWidget {
  const _Report();

  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  Period _period = Period.month;
  PayMethod? _method;
  bool _showAll = false;

  Future<void> _share(Future<void> Function() job) async {
    try {
      await job();
    } catch (_) {
      if (mounted) toast(context, 'Laporan gagal dibuat. Coba lagi.');
    }
  }

  Future<void> _addExpense() async {
    final label = await askText(context, title: 'Catat pengeluaran', label: 'Keterangan', action: 'Lanjut');
    if (label == null || !mounted) return;
    final amount = await askText(
      context,
      title: label,
      label: 'Nominal (Rp)',
      action: 'Simpan',
      keyboard: TextInputType.number,
    );
    if (amount == null || !mounted) return;
    attempt(
      context,
      () => AppScope.of(context).addExpense(label, int.tryParse(amount.replaceAll(RegExp(r'\D'), '')) ?? 0),
      'Pengeluaran dicatat.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final s = Summary.of(store.data, _period, store.now());
    final filtered = s.paid.where((o) => _method == null || o.payMethod == _method).toList();
    final shown = _showAll ? filtered : filtered.take(8).toList();
    final t = Theme.of(context).textTheme;
    return PageList(
      children: [
        PeriodPicker(value: _period, onChanged: (p) => setState(() => _period = p)),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(s.range, style: t.bodySmall),
        ),
        Panel(
          child: Column(
            children: [
              KeyValue('Pendapatan', rupiah(s.revenue)),
              KeyValue('Beban operasional', rupiah(s.spent), color: AppColors.danger),
              const Divider(),
              KeyValue(
                'Laba bersih',
                rupiah(s.profit),
                strong: true,
                color: s.profit < 0 ? AppColors.danger : null,
              ),
            ],
          ),
        ),
        FilledButton.icon(
          onPressed: () => _share(
            () async => Printing.sharePdf(bytes: await reportPdf(s), filename: 'laporan-washtrack.pdf'),
          ),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Bagikan laporan PDF'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _share(
            () => SharePlus.instance.share(
              ShareParams(
                files: [XFile.fromData(utf8.encode(reportCsv(s)), mimeType: 'text/csv')],
                fileNameOverrides: ['laporan-washtrack.csv'],
              ),
            ),
          ),
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('Bagikan CSV'),
        ),
        SectionTitle(
          'Pengeluaran',
          trailing: TextButton.icon(
            onPressed: _addExpense,
            icon: const Icon(Icons.add),
            label: const Text('Catat'),
          ),
        ),
        Panel(
          child: s.expenses.isEmpty
              ? const Text('Belum ada pengeluaran pada periode ini.')
              : Column(
                  children: [
                    for (final e in s.expenses) KeyValue('${e.label}\n${shortDate(e.at)}', rupiah(e.amount)),
                  ],
                ),
        ),
        SectionTitle('Transaksi lunas (${filtered.length})'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Semua'),
              selected: _method == null,
              onSelected: (_) => setState(() => _method = null),
            ),
            for (final m in PayMethod.values)
              ChoiceChip(
                label: Text(m.label),
                selected: _method == m,
                onSelected: (_) => setState(() => _method = m),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (filtered.isEmpty) const Panel(child: Text('Tidak ada transaksi.')),
        for (final o in shown) OrderCard(o),
        if (filtered.length > 8)
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(_showAll ? 'Ringkas daftar' : 'Tampilkan semua ${filtered.length}'),
          ),
      ],
    );
  }
}

Future<Uint8List> reportPdf(Summary s) {
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      build: (_) => [
        pw.Header(level: 0, text: 'Laporan Keuangan WashTrack'),
        pw.Text(s.range),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          data: [
            ['Pendapatan', rupiah(s.revenue)],
            ['Beban operasional', rupiah(s.spent)],
            ['Laba bersih', rupiah(s.profit)],
          ],
        ),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headers: ['Tanggal', 'Kode', 'Pelanggan', 'Metode', 'Nominal'],
          data: [
            for (final o in s.paid)
              [dateTime(o.paidAt!), o.id, o.customerName, o.payMethod?.label ?? '-', rupiah(o.total)],
          ],
          cellStyle: const pw.TextStyle(fontSize: 8),
        ),
      ],
    ),
  );
  return doc.save();
}

class PricesScreen extends StatefulWidget {
  const PricesScreen({super.key});

  @override
  State<PricesScreen> createState() => _PricesScreenState();
}

class _PricesScreenState extends State<PricesScreen> {
  final _fields = <String, TextEditingController>{};

  TextEditingController _f(String key, Object initial) =>
      _fields.putIfAbsent(key, () => TextEditingController(text: '$initial'));

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final p = store.data.prices;
    final inputs = <(String, String, Object, bool)>[
      ('reguler', 'Kiloan reguler per kg', p.regulerPerKg, true),
      ('express', 'Kiloan express per kg', p.expressPerKg, true),
      ('discount', 'Diskon mahasiswa (%)', p.studentDiscountPct, true),
      ('perfume', 'Parfum premium', p.premiumPerfume, true),
      for (final u in UnitItem.values) (u.name, '${u.label} per barang', p.units[u]!, true),
      ('bank', 'Nama bank', p.bankName, false),
      ('account', 'Nomor rekening', p.bankAccount, false),
      ('holder', 'Nama pemilik rekening', p.bankHolder, false),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Tarif dan rekening')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Perubahan tarif berlaku untuk timbangan berikutnya.'),
            ),
            for (final (key, label, value, numeric) in inputs)
              LabeledField(
                label,
                _f(key, value),
                keyboard: numeric ? TextInputType.number : TextInputType.text,
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomAction(
        children: [
          FilledButton(
            onPressed: () {
              int n(String k) => int.tryParse(_fields[k]!.text.trim()) ?? -1;
              if (UnitItem.values.any((u) => n(u.name) <= 0) || n('perfume') < 0) {
                toast(context, 'Isi semua tarif dengan angka yang benar.');
                return;
              }
              final ok = attempt(
                context,
                () => store.savePrices(
                  PriceList(
                    regulerPerKg: n('reguler'),
                    expressPerKg: n('express'),
                    studentDiscountPct: n('discount'),
                    premiumPerfume: n('perfume'),
                    units: {for (final u in UnitItem.values) u: n(u.name)},
                    bankName: _fields['bank']!.text.trim(),
                    bankAccount: _fields['account']!.text.trim(),
                    bankHolder: _fields['holder']!.text.trim(),
                  ),
                ),
                'Tarif disimpan.',
              );
              if (ok) Navigator.pop(context);
            },
            child: const Text('Simpan tarif'),
          ),
        ],
      ),
    );
  }
}
