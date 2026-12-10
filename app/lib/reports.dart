/// Perhitungan ringkasan pemilik. Semua angka berasal dari pesanan tersimpan.
library;

import 'domain.dart';
import 'format.dart';
import 'store.dart';

enum Period {
  day('Hari ini', 1),
  week('7 hari', 7),
  month('30 hari', 30);

  const Period(this.label, this.days);
  final String label;
  final int days;
}

class Summary {
  Summary._(this.from, this.to, this.paid, this.created, this.expenses);

  final DateTime from;
  final DateTime to;
  final List<Order> paid;
  final List<Order> created;
  final List<Expense> expenses;

  /// [offset] 1 berarti periode tepat sebelum periode berjalan.
  factory Summary.of(AppData data, Period period, DateTime now, {int offset = 0}) {
    final end = DateTime(now.year, now.month, now.day + 1 - offset * period.days);
    final start = DateTime(end.year, end.month, end.day - period.days);
    bool within(DateTime t) => !t.isBefore(start) && t.isBefore(end);
    return Summary._(
      start,
      DateTime(end.year, end.month, end.day - 1),
      data.orders.where((o) => !o.cancelled && o.paidAt != null && within(o.paidAt!)).toList()
        ..sort((a, b) => b.paidAt!.compareTo(a.paidAt!)),
      data.orders.where((o) => !o.cancelled && within(o.createdAt)).toList(),
      data.expenses.where((e) => within(e.at)).toList()..sort((a, b) => b.at.compareTo(a.at)),
    );
  }

  int get revenue => paid.fold(0, (s, o) => s + o.total);
  int get spent => expenses.fold(0, (s, e) => s + e.amount);
  int get profit => revenue - spent;
  double get kilos => created.fold(0, (s, o) => s + (o.weightKg ?? 0));
  String get range => from == to ? fullDate(from) : '${shortDate(from)} sampai ${fullDate(to)}';
}

class DayPoint {
  const DayPoint(this.day, this.orders, this.revenue);
  final DateTime day;
  final int orders;
  final int revenue;
}

List<DayPoint> dailyTrend(AppData data, DateTime now, {int days = 7}) => [
  for (var i = days - 1; i >= 0; i--)
    () {
      final d = DateTime(now.year, now.month, now.day - i);
      return DayPoint(
        d,
        data.orders.where((o) => !o.cancelled && sameDay(o.createdAt, d)).length,
        data.orders
            .where((o) => !o.cancelled && o.paidAt != null && sameDay(o.paidAt!, d))
            .fold(0, (s, o) => s + o.total),
      );
    }(),
];

String reportCsv(Summary s) {
  String cell(String v) => '"${v.replaceAll('"', '""')}"';
  final rows = [
    'Tanggal,Kode,Pelanggan,Layanan,Metode,Nominal',
    for (final o in s.paid)
      [
        dateTime(o.paidAt!),
        o.id,
        o.customerName,
        o.service.label,
        o.payMethod?.label ?? '',
        '${o.total}',
      ].map(cell).join(','),
  ];
  return rows.join('\n');
}
