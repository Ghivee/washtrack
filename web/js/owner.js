import { h, rupiah, dateTime, shortDate, toast, SERVICE, METHOD, UNITS, STAGE_LABEL, STAGES, isActive } from './util.js';
import * as api from './api.js';
import { act, stat, empty, notificationsView, profileView } from './shared.js';

const PERIODS = [['day', 'Hari ini'], ['week', '7 hari'], ['month', '30 hari']];
let period = 'week';

function dashboard(ctx) {
  const root = h('div', { class: 'stack' }, h('h1', {}, `Halo, ${ctx.user.name.split(' ')[0]}`));
  const tabs = h('div', { class: 'tabs' }, PERIODS.map(([k, l]) => h('button', { 'aria-pressed': k === period, onclick: () => { period = k; ctx.render(); } }, l)));
  const body = h('div', { class: 'stack' }, h('p', { class: 'muted' }, 'Memuat…'));
  root.append(tabs, body);
  Promise.all([api.get(`/api/reports/summary?period=${period}`), api.get(`/api/reports/summary?period=${period}&offset=1`), api.get('/api/reports/trend?days=7')]).then(([cur, prev, trend]) => {
    const delta = prev.revenue ? Math.round(((cur.revenue - prev.revenue) / prev.revenue) * 100) : null;
    const max = Math.max(1, ...trend.map((d) => d.revenue));
    const live = ctx.snap.orders.filter(isActive);
    body.replaceChildren(
      h('div', { class: 'grid stats' }, stat('Pendapatan', rupiah(cur.revenue), delta == null ? 'Belum ada pembanding' : `${delta >= 0 ? 'Naik' : 'Turun'} ${Math.abs(delta)}% dari periode lalu`), stat('Pengeluaran', rupiah(cur.spent)), stat('Laba', rupiah(cur.profit)), stat('Pesanan masuk', cur.ordersCreated, `${cur.kilos.toFixed(1).replace('.', ',')} kg`), stat('Belum lunas', rupiah(live.filter((o) => o.bill && o.payStatus !== 'lunas').reduce((s, o) => s + Math.max(0, o.bill.subtotal - o.bill.discount + o.bill.perfumeFee - o.bill.voucher), 0)))),
      h('section', { class: 'card stack' }, h('h2', {}, 'Pendapatan 7 hari'), h('div', { class: 'bars', role: 'img', 'aria-label': `Pendapatan 7 hari terakhir, tertinggi ${rupiah(max)}` }, trend.map((d) => h('div', { class: d.revenue === max ? 'max' : '' }, h('small', {}, d.revenue >= 1000 ? `${Math.round(d.revenue / 1000)}rb` : d.revenue), h('span', { style: `height:${Math.max(3, Math.round((d.revenue / max) * 100))}px` }), h('small', {}, shortDate(d.day).split(' ')[0]))))),
      h('section', { class: 'card stack' }, h('h2', {}, `Beban kerja (${live.length} aktif)`), STAGES.slice(0, 6).map((s) => { const n = live.filter((o) => o.stage === s).length; return h('div', { class: 'stack' }, h('div', { class: 'row between small' }, h('span', {}, STAGE_LABEL[s]), h('strong', {}, n)), h('div', { class: 'meter' }, h('i', { style: `width:${live.length ? (n / live.length) * 100 : 0}%` }))); })));
  }).catch((e) => body.replaceChildren(h('p', { class: 'error' }, e.message)));
  return root;
}

function reports(ctx) {
  const body = h('div', { class: 'stack' }, h('p', { class: 'muted' }, 'Memuat…'));
  const tabs = h('div', { class: 'tabs' }, PERIODS.map(([k, l]) => h('button', { 'aria-pressed': k === period, onclick: () => { period = k; ctx.render(); } }, l)));
  api.get(`/api/reports/summary?period=${period}`).then((s) => {
    body.replaceChildren(h('div', { class: 'grid stats' }, stat('Pendapatan', rupiah(s.revenue)), stat('Pengeluaran', rupiah(s.spent)), stat('Laba', rupiah(s.profit))),
      h('div', { class: 'row wrap' }, h('button', { class: 'btn', onclick: async () => { try { const url = await api.blobUrl(`/api/reports/export.csv?period=${period}`); const a = h('a', { href: url, download: `laporan-washtrack-${period}.csv` }); document.body.append(a); a.click(); a.remove(); } catch (e) { toast(e.message, true); } } }, 'Unduh CSV'), h('button', { class: 'btn ghost', onclick: () => window.print() }, 'Cetak')),
      h('div', { class: 'card table-wrap' }, s.paid.length ? h('table', {}, h('thead', {}, h('tr', {}, ['Tanggal', 'Kode', 'Pelanggan', 'Metode', 'Nominal'].map((t) => h('th', {}, t)))), h('tbody', {}, s.paid.map((o) => h('tr', {}, h('td', {}, dateTime(o.paidAt)), h('td', {}, o.id), h('td', {}, o.customerName), h('td', {}, METHOD[o.payMethod] ?? ''), h('td', { class: 'right' }, rupiah(o.total)))))) : empty('Belum ada pembayaran pada periode ini.')));
  }).catch((e) => body.replaceChildren(h('p', { class: 'error' }, e.message)));
  return h('div', { class: 'stack' }, h('h1', {}, 'Laporan'), tabs, body);
}

function expenses(ctx) {
  const label = h('input', { id: 'el', placeholder: 'Keterangan', required: true });
  const amount = h('input', { id: 'ea', inputmode: 'numeric', placeholder: 'Nominal (Rp)', required: true });
  return h('div', { class: 'stack' }, h('h1', {}, 'Pengeluaran'),
    h('form', { class: 'card stack', onsubmit: async (e) => { e.preventDefault(); if (await act(ctx, () => api.post('/api/outlet/expenses', { label: label.value, amount: Number(amount.value.replace(/\D/g, '')) }), 'Pengeluaran dicatat.')) { label.value = ''; amount.value = ''; } } },
      h('div', { class: 'grid cols2' }, h('div', {}, h('label', { for: 'el' }, 'Keterangan'), label), h('div', {}, h('label', { for: 'ea' }, 'Nominal'), amount)), h('button', { class: 'btn', type: 'submit' }, 'Catat')),
    h('div', { class: 'list' }, ctx.snap.expenses.length ? ctx.snap.expenses.map((x) => h('div', { class: 'card row between' }, h('div', {}, h('strong', {}, x.label), h('div', { class: 'small muted' }, dateTime(x.at))), h('strong', {}, rupiah(x.amount)))) : [empty('Belum ada pengeluaran.')]));
}

function prices(ctx) {
  const p = ctx.snap.prices;
  const num = (id, label, v) => h('div', { class: 'field' }, h('label', { for: id }, label), h('input', { id, inputmode: 'numeric', value: String(v) }));
  const form = h('form', { class: 'card stack', onsubmit: async (e) => {
    e.preventDefault();
    const n = (id) => Number(form.querySelector(`#${id}`).value.replace(/\D/g, ''));
    const s = (id) => form.querySelector(`#${id}`).value;
    await act(ctx, () => api.put('/api/outlet/prices', { regulerPerKg: n('p1'), expressPerKg: n('p2'), studentDiscountPct: n('p3'), premiumPerfume: n('p4'), units: { bedcover: n('u1'), selimut: n('u2'), jaket: n('u3'), sepatu: n('u4') }, bankName: s('b1'), bankAccount: s('b2'), bankHolder: s('b3') }), 'Tarif disimpan. Tagihan lama tidak berubah.');
  } }, h('div', { class: 'grid cols2' }, num('p1', 'Reguler per kg', p.regulerPerKg), num('p2', 'Express per kg', p.expressPerKg), num('p3', 'Diskon mahasiswa (%)', p.studentDiscountPct), num('p4', 'Parfum premium', p.premiumPerfume),
    num('u1', UNITS.bedcover, p.units.bedcover), num('u2', UNITS.selimut, p.units.selimut), num('u3', UNITS.jaket, p.units.jaket), num('u4', UNITS.sepatu, p.units.sepatu)),
  h('h2', {}, 'Rekening pembayaran'), h('div', { class: 'grid cols3' }, ...[['b1', 'Bank', p.bankName], ['b2', 'Nomor rekening', p.bankAccount], ['b3', 'Atas nama', p.bankHolder]].map(([id, l, v]) => h('div', { class: 'field' }, h('label', { for: id }, l), h('input', { id, value: v })))),
  h('button', { class: 'btn', type: 'submit' }, 'Simpan tarif'));
  return h('div', { class: 'stack' }, h('h1', {}, 'Tarif'), form);
}

export const tabs = [
  { id: 'dasbor', label: 'Dasbor', icon: '▤', render: dashboard },
  { id: 'laporan', label: 'Laporan', icon: '☰', render: reports },
  { id: 'biaya', label: 'Biaya', icon: 'Rp', render: expenses },
  { id: 'tarif', label: 'Tarif', icon: '✎', render: prices },
  { id: 'notif', label: 'Notifikasi', icon: '🔔', render: notificationsView, badge: (ctx) => ctx.snap.notices.filter((n) => !n.read).length },
  { id: 'profil', label: 'Profil', icon: '☺', render: profileView },
];
