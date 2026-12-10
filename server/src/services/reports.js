import { total } from '../domain/order.js';

const PERIOD_DAYS = { day: 1, week: 7, month: 30 };

/** Ringkasan keuangan pemilik. Semua angka dihitung dari pesanan tersimpan; batas hari mengikuti zona waktu outlet. */
export function createReportService({ repos, clock, config }) {
  const off = config.tzOffsetMin * 60_000;
  const localMidnight = (t, addDays = 0) => {
    const l = new Date(t.getTime() + off);
    return Date.UTC(l.getUTCFullYear(), l.getUTCMonth(), l.getUTCDate() + addDays) - off;
  };

  function summary(period = 'week', offset = 0) {
    const days = PERIOD_DAYS[period] ?? 7;
    const end = localMidnight(clock(), 1 - offset * days);
    const start = end - days * 86_400_000;
    const within = (iso) => iso && new Date(iso).getTime() >= start && new Date(iso).getTime() < end;
    const orders = repos.orders.all().filter((o) => !o.cancelled);
    const paid = orders.filter((o) => within(o.paidAt)).sort((a, b) => b.paidAt.localeCompare(a.paidAt));
    const created = orders.filter((o) => within(o.createdAt));
    const expenses = repos.expenses.all().filter((e) => within(e.at));
    const revenue = paid.reduce((s, o) => s + total(o), 0);
    const spent = expenses.reduce((s, e) => s + e.amount, 0);
    return {
      period, offset, from: new Date(start).toISOString(), to: new Date(end - 1).toISOString(),
      revenue, spent, profit: revenue - spent, kilos: created.reduce((s, o) => s + (o.weightKg ?? 0), 0),
      ordersCreated: created.length, ordersPaid: paid.length,
      paid: paid.map((o) => ({ id: o.id, customerName: o.customerName, service: o.service, payMethod: o.payMethod, paidAt: o.paidAt, total: total(o) })),
      expenses,
    };
  }

  function trend(days = 7) {
    const orders = repos.orders.all().filter((o) => !o.cancelled);
    const out = [];
    for (let i = days - 1; i >= 0; i--) {
      const s = localMidnight(clock(), -i);
      const e = s + 86_400_000;
      const inDay = (iso) => iso && new Date(iso).getTime() >= s && new Date(iso).getTime() < e;
      out.push({
        day: new Date(s).toISOString(),
        orders: orders.filter((o) => inDay(o.createdAt)).length,
        revenue: orders.filter((o) => inDay(o.paidAt)).reduce((sum, o) => sum + total(o), 0),
      });
    }
    return out;
  }

  const label = { reguler: 'Kiloan Reguler', express: 'Kiloan Express', satuan: 'Satuan' };
  const method = { qris: 'QRIS', transfer: 'Transfer Bank', tunai: 'Tunai di Kasir', cod: 'Tunai saat Diantar' };
  function csv(period, offset) {
    const cell = (v) => `"${String(v).replaceAll('"', '""')}"`;
    const fmt = (iso) => new Date(new Date(iso).getTime() + off).toISOString().replace('T', ' ').slice(0, 16);
    const rows = ['Tanggal,Kode,Pelanggan,Layanan,Metode,Nominal'];
    for (const o of summary(period, offset).paid) {
      rows.push([fmt(o.paidAt), o.id, o.customerName, label[o.service], method[o.payMethod] ?? '', o.total].map(cell).join(','));
    }
    return rows.join('\n');
  }

  return { summary, trend, csv };
}
