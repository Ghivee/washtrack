/// Komponen pesanan: kartu, lini masa, rincian biaya, nota, dan PDF.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'cashier.dart';
import 'courier.dart';
import 'domain.dart';
import 'format.dart';
import 'info.dart';
import 'store.dart';
import 'student.dart';
import 'theme.dart';
import 'ui.dart';

/// Membuka detail pesanan sesuai peran yang sedang masuk.
void openOrder(BuildContext context, Order o) {
  final store = AppScope.of(context);
  push(context, switch (store.user!.role) {
    Role.student => StudentOrderScreen(o.id),
    Role.cashier => CashierOrderScreen(o.id),
    Role.courier => CourierTaskScreen(o.id),
    Role.owner => OwnerOrderScreen(o.id),
  });
}

class OwnerOrderScreen extends StatelessWidget {
  const OwnerOrderScreen(this.orderId, {super.key});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final o = AppScope.of(context).orderById(orderId)!;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail pesanan')),
      body: PageList(children: [OrderHeader(o), OrderTimeline(o), BillPanel(o)]),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.order, {super.key, this.footer});
  final Order order;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = order;
    return Panel(
      onTap: () => openOrder(context, o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(o.id, style: t.titleSmall!.copyWith(color: AppColors.plum)),
          const SizedBox(height: 2),
          Text(o.customerName, style: t.titleMedium),
          Text(
            '${o.service.label} • ${o.quantityLabel}${o.bill == null ? '' : ' • ${rupiah(o.total)}'}',
            style: t.bodyMedium!.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Tag(stageText(o), tone: o.stage == Stage.selesai ? Tone.success : Tone.plum),
              payTag(o),
              if (o.deliveryIssue != null && o.isActive) const Tag('Ada kendala antar', tone: Tone.danger),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}

class StageDots extends StatelessWidget {
  const StageDots(this.stage, {super.key});
  final Stage stage;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tahap ${stage.index + 1} dari ${Stage.values.length}: ${stage.label}',
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final s in Stage.values) ...[
                if (s.index > 0)
                  Expanded(
                    child: Container(
                      height: 3,
                      color: s.index <= stage.index ? AppColors.plum : AppColors.line,
                    ),
                  ),
                Container(
                  width: s == stage ? 22 : 16,
                  height: s == stage ? 22 : 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.index <= stage.index ? AppColors.plum : Colors.white,
                    border: Border.all(
                      color: s.index <= stage.index ? AppColors.plum : AppColors.line,
                      width: 2,
                    ),
                  ),
                  child: s.index < stage.index
                      ? const Icon(Icons.check, size: 10, color: Colors.white)
                      : s == stage
                      ? const Icon(Icons.circle, size: 7, color: Colors.white)
                      : null,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tahap ${stage.index + 1} dari ${Stage.values.length}: ${stage.label}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}

class OrderHeader extends StatelessWidget {
  const OrderHeader(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final o = order;
    final machine = store.machineById(o.machineId);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(o.id, style: t.titleLarge),
                    Text('${o.service.label} • ${o.quantityLabel}'),
                    Text('Parfum ${o.perfume.label}', style: t.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Tampilkan kode QR pesanan',
                onPressed: () => showQr(context, o),
                icon: const Icon(Icons.qr_code_2, size: 32),
              ),
            ],
          ),
          const Divider(),
          Text(o.customerName, style: t.titleSmall),
          if (o.address.isNotEmpty) Text(o.address),
          if (o.landmark.isNotEmpty) Text('Patokan: ${o.landmark}', style: t.bodySmall),
          if (o.note.isNotEmpty) ...[const SizedBox(height: 8), Text('Catatan: ${o.note}')],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Tag(stageText(o), tone: Tone.plum),
              payTag(o),
              if (machine != null) Tag(machineStatus(machine, o, store.now())),
            ],
          ),
        ],
      ),
    );
  }
}

String timeLeft(Order o, DateTime now) {
  final end = o.machineEndsAt;
  if (end == null) return 'Sedang dipakai';
  final left = end.difference(now).inMinutes;
  return left > 0 ? '$left menit lagi' : 'Waktu habis';
}

String machineStatus(Machine m, Order o, DateTime now) => '${m.name}: ${timeLeft(o, now).toLowerCase()}';

void showQr(BuildContext context, Order o) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text(o.id),
    content: SizedBox(
      width: 260,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [OrderQr(o.id, size: 220), const Text('Tunjukkan ke kasir atau kurir.')],
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
  ),
);

class OrderQr extends StatelessWidget {
  const OrderQr(this.data, {super.key, this.size = 160});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    color: Colors.white,
    child: QrImageView(
      data: data,
      size: size,
      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: AppColors.ink,
      ),
      semanticsLabel: 'Kode QR pesanan $data',
    ),
  );
}

class OrderTimeline extends StatelessWidget {
  const OrderTimeline(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = order;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'Status cucian',
            trailing: o.isActive ? Text('Target ${dateTime(o.dueAt)}', style: t.bodySmall) : null,
          ),
          for (final s in Stage.values)
            Builder(
              builder: (context) {
                final done = !o.cancelled && s.index <= o.stage.index;
                final current = !o.cancelled && s == o.stage && o.isActive;
                final at = done ? o.reachedAt(s) : null;
                return MergeSemantics(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: current ? AppColors.blush : null,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          current
                              ? Icons.radio_button_checked
                              : done
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: done ? AppColors.plum : AppColors.pink,
                          semanticLabel: current
                              ? 'Sedang berjalan'
                              : done
                              ? 'Selesai'
                              : 'Belum',
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.label,
                            style: done ? t.titleSmall : t.bodyMedium!.copyWith(color: AppColors.muted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          at == null ? 'Menunggu' : dateTime(at),
                          style: t.bodySmall!.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (o.cancelled) const Tag('Pesanan dibatalkan', tone: Tone.danger),
        ],
      ),
    );
  }
}

class BillRows extends StatelessWidget {
  const BillRows(this.order, this.bill, {super.key, this.quantity});
  final Order order;
  final Bill bill;
  final String? quantity;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      KeyValue('${order.service.label} (${quantity ?? order.quantityLabel})', rupiah(bill.subtotal)),
      if (bill.discount > 0) KeyValue('Diskon mahasiswa', rupiah(-bill.discount), color: AppColors.success),
      if (bill.perfumeFee > 0) KeyValue('Parfum ${order.perfume.label}', rupiah(bill.perfumeFee)),
      if (bill.voucher > 0) KeyValue('Voucher poin', rupiah(-bill.voucher), color: AppColors.success),
      if (order.courierPickup || order.courierDelivery) const KeyValue('Antar-jemput kurir', 'Gratis'),
      const Divider(),
      KeyValue('Total', rupiah(bill.total), strong: true),
    ],
  );
}

class BillPanel extends StatelessWidget {
  const BillPanel(this.order, {super.key});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('Rincian biaya', trailing: payTag(o)),
          if (o.bill == null)
            const Text('Tagihan terbit setelah cucian ditimbang kasir.')
          else ...[
            BillRows(o, o.bill!),
            if (o.payMethod != null) Text('Metode: ${o.payMethod!.label}'),
            if (o.rejectReason != null)
              Text('Alasan ditolak: ${o.rejectReason}', style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
    );
  }
}

class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen(this.orderId, {super.key});
  final String orderId;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } catch (_) {
      if (mounted) toast(context, 'Nota gagal dibuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = AppScope.of(context).orderById(widget.orderId)!;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Nota digital')),
      body: PageList(
        children: [
          Panel(
            child: Column(
              children: [
                Text('WashTrack', style: t.headlineSmall),
                SelectableText(o.id, style: t.titleSmall),
                const Divider(),
                KeyValue('Tanggal', dateTime(o.createdAt)),
                KeyValue('Pelanggan', o.customerName),
                const Divider(),
                BillRows(o, o.bill!),
                const SizedBox(height: 8),
                payTag(o),
                if (o.paidAt != null)
                  Text(
                    'Dibayar ${dateTime(o.paidAt!)} via ${o.payMethod?.label ?? '-'}',
                    textAlign: TextAlign.center,
                    style: t.bodySmall,
                  ),
                const SizedBox(height: 12),
                OrderQr(o.id),
                const Text('Pindai untuk verifikasi dan pengambilan.'),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAction(
        children: [
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _run(
                    () async => Printing.sharePdf(bytes: await receiptPdf(o), filename: '${o.id}.pdf'),
                  ),
            icon: const Icon(Icons.share_outlined),
            label: Text(_busy ? 'Menyiapkan...' : 'Bagikan atau simpan PDF'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() => Printing.layoutPdf(onLayout: (_) => receiptPdf(o), name: o.id)),
            icon: const Icon(Icons.print_outlined),
            label: const Text('Cetak nota'),
          ),
        ],
      ),
    );
  }
}

const roll58 = PdfPageFormat(58 * PdfPageFormat.mm, double.infinity, marginAll: 3 * PdfPageFormat.mm);

pw.Widget _row(String a, String b, {bool bold = false}) {
  final style = pw.TextStyle(fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : null);
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: pw.Text(a, style: style)),
      pw.SizedBox(width: 4),
      pw.Text(b, style: style),
    ],
  );
}

pw.Widget _qr(String data) => pw.Center(
  child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: data, width: 90, height: 90),
);

Future<Uint8List> receiptPdf(Order o) {
  final b = o.bill!;
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: roll58,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Text('WashTrack', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Center(child: pw.Text(o.id, style: const pw.TextStyle(fontSize: 9))),
          pw.Divider(),
          _row('Tanggal', dateTime(o.createdAt)),
          _row('Pelanggan', o.customerName),
          pw.Divider(),
          _row('${o.service.label} ${o.quantityLabel}', rupiah(b.subtotal)),
          if (b.discount > 0) _row('Diskon', rupiah(-b.discount)),
          if (b.perfumeFee > 0) _row('Parfum', rupiah(b.perfumeFee)),
          if (b.voucher > 0) _row('Voucher', rupiah(-b.voucher)),
          pw.Divider(),
          _row('TOTAL', rupiah(b.total), bold: true),
          _row('Status', o.payStatus.label),
          pw.SizedBox(height: 8),
          _qr(o.id),
        ],
      ),
    ),
  );
  return doc.save();
}

Future<Uint8List> labelPdf(Order o) {
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: roll58,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(child: pw.Text('LABEL KANTONG', style: const pw.TextStyle(fontSize: 8))),
          pw.Center(
            child: pw.Text(o.id, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 4),
          pw.Text(o.customerName, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.Text(o.address, style: const pw.TextStyle(fontSize: 8)),
          _row(o.service.label, o.quantityLabel),
          _row('Janji selesai', dateTime(o.dueAt)),
          _row('Parfum', o.perfume.label),
          if (o.note.isNotEmpty) pw.Text('Catatan: ${o.note}', style: const pw.TextStyle(fontSize: 8)),
          pw.SizedBox(height: 8),
          _qr(o.id),
        ],
      ),
    ),
  );
  return doc.save();
}
