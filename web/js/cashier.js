import { h, rupiah, SERVICE, UNITS, PERFUME, isActive, needsWeighing, STAGE_LABEL, toast } from './util.js';
import * as api from './api.js';
import { act, empty, orderCard, stat, notificationsView, profileView } from './shared.js';

function queue(ctx) {
  const { snap } = ctx;
  const live = snap.orders.filter(isActive);
  let filter = 'semua'; let q = '';
  const FILTERS = [['semua', 'Semua', () => true], ['timbang', 'Perlu timbang', (o) => needsWeighing(o)], ['proses', 'Diproses', (o) => ['diterima', 'pencucian', 'pengeringan', 'setrika'].includes(o.stage)], ['siap', 'Siap', (o) => o.stage === 'siap'], ['jemput', 'Menunggu jemput', (o) => o.stage === 'dibuat' && o.courierPickup && !o.pickedUp]];
  const tabs = h('div', { class: 'tabs' }); const box = h('div', { class: 'grid cols2' });
  const draw = () => {
    tabs.replaceChildren(...FILTERS.map(([k, l, f]) => h('button', { 'aria-pressed': k === filter, onclick: () => { filter = k; draw(); } }, `${l} (${live.filter(f).length})`)));
    const test = FILTERS.find((f) => f[0] === filter)[2];
    const rows = live.filter(test).filter((o) => !q || `${o.id} ${o.customerName} ${o.customerPhone}`.toLowerCase().includes(q));
    box.replaceChildren(...(rows.length ? rows.map((o) => orderCard(o, (x) => ctx.open(x.id), { showCustomer: true })) : [empty('Tidak ada pesanan.')]));
  };
  draw();
  const waiting = live.filter((o) => o.payStatus === 'menunggu').length;
  return h('div', { class: 'stack' }, h('h1', {}, `Halo, ${ctx.user.name.split(' ')[0]}`),
    h('div', { class: 'grid stats' }, stat('Perlu timbang', live.filter(needsWeighing).length), stat('Sedang diproses', live.filter((o) => ['diterima', 'pencucian', 'pengeringan', 'setrika'].includes(o.stage)).length), stat('Bukti menunggu', waiting), stat('Siap', live.filter((o) => o.stage === 'siap').length)),
    h('input', { type: 'search', placeholder: 'Cari kode, nama, atau nomor HP', 'aria-label': 'Cari pesanan', oninput: (e) => { q = e.target.value.toLowerCase(); draw(); } }), tabs, box);
}

function walkIn(ctx) {
  const st = { service: 'reguler', perfume: 'sakura', delivery: false, items: {} };
  const f = (id, label, type = 'text', extra = {}) => h('div', { class: 'field' }, h('label', { for: id }, label), h('input', { id, type, ...extra }));
  const units = h('div', { class: 'grid cols2', hidden: true }, Object.entries(UNITS).map(([k, l]) => h('div', {}, h('label', { for: `w-${k}` }, l), h('input', { id: `w-${k}`, type: 'number', min: 0, value: 0, oninput: (e) => { st.items[k] = Number(e.target.value) || 0; } }))));
  const service = h('select', { id: 'ws', onchange: (e) => { st.service = e.target.value; units.hidden = st.service !== 'satuan'; weight.hidden = st.service === 'satuan'; } }, Object.entries(SERVICE).map(([k, l]) => h('option', { value: k }, l)));
  const perfume = h('select', { id: 'wp', onchange: (e) => { st.perfume = e.target.value; } }, Object.entries(PERFUME).map(([k, l]) => h('option', { value: k }, l)));
  const weight = h('div', { class: 'field' }, h('label', { for: 'wk' }, 'Berat (kg)'), h('input', { id: 'wk', type: 'text', inputmode: 'decimal', placeholder: '2,5' }));
  const form = h('form', { class: 'card stack', onsubmit: async (e) => {
    e.preventDefault();
    const v = (id) => form.querySelector(`#${id}`).value;
    const ok = await act(ctx, () => api.post('/api/orders/walk-in', { name: v('wn'), phone: v('wh'), address: v('wa'), service: st.service, perfume: st.perfume, note: '', weightKg: Number(v('wk').replace(',', '.')) || 0, courierDelivery: st.delivery, items: st.items }), 'Pesanan walk-in dibuat.');
    if (ok) ctx.go('antrean');
  } }, f('wn', 'Nama pelanggan'), f('wh', 'Nomor HP', 'tel'), f('wa', 'Alamat (jika diantar)'),
  h('div', { class: 'field' }, h('label', { for: 'ws' }, 'Layanan'), service), units, weight,
  h('div', { class: 'field' }, h('label', { for: 'wp' }, 'Parfum'), perfume),
  h('label', { class: 'row' }, h('input', { type: 'checkbox', onchange: (e) => { st.delivery = e.target.checked; } }), 'Diantar kurir'),
  h('button', { class: 'btn', type: 'submit' }, 'Buat dan timbang'));
  return h('div', { class: 'stack' }, h('h1', {}, 'Input pesanan walk-in'), form);
}

function pay(ctx) {
  const rows = ctx.snap.orders.filter((o) => isActive(o) && o.payStatus === 'menunggu');
  const unpaid = ctx.snap.orders.filter((o) => isActive(o) && o.bill && ['belum', 'ditolak'].includes(o.payStatus));
  return h('div', { class: 'stack' }, h('h1', {}, 'Pembayaran'),
    h('h2', {}, `Menunggu verifikasi (${rows.length})`), rows.length ? h('div', { class: 'grid cols2' }, rows.map((o) => orderCard(o, (x) => ctx.open(x.id), { showCustomer: true }))) : empty('Tidak ada bukti yang menunggu.'),
    h('h2', {}, `Belum lunas (${unpaid.length})`), unpaid.length ? h('div', { class: 'grid cols2' }, unpaid.map((o) => orderCard(o, (x) => ctx.open(x.id), { showCustomer: true }))) : empty('Semua tagihan terbit sudah lunas.'));
}

function machines(ctx) {
  const { snap } = ctx;
  const live = snap.orders.filter(isActive);
  const groups = [['washer', 'Mesin cuci'], ['dryer', 'Pengering'], ['iron', 'Meja setrika']];
  const stock = h('input', { id: 'dt', type: 'text', inputmode: 'decimal', placeholder: 'Liter' });
  return h('div', { class: 'stack' }, h('h1', {}, 'Mesin dan stok'),
    h('div', { class: 'card' }, h('div', { class: 'row between' }, h('div', {}, h('div', { class: 'muted small' }, 'Stok deterjen'), h('div', { class: 'bold', style: 'font-size:1.4rem' }, `${snap.detergentLiters.toFixed(2).replace('.', ',')} L`)),
      h('form', { class: 'row', onsubmit: async (e) => { e.preventDefault(); if (await act(ctx, () => api.post('/api/outlet/detergent', { liters: Number(stock.value.replace(',', '.')) }), 'Stok ditambah.')) stock.value = ''; } }, stock, h('button', { class: 'btn small', type: 'submit' }, 'Tambah')))),
    groups.map(([t, l]) => h('section', { class: 'stack' }, h('h2', {}, l), h('div', { class: 'grid cols3' }, snap.machines.filter((m) => m.type === t).map((m) => {
      const o = live.find((x) => x.machineId === m.id);
      return h('div', { class: 'card stack' }, h('div', { class: 'row between' }, h('strong', {}, m.name), h('span', { class: `chip ${o ? 'warn' : m.maintenance ? 'bad' : 'ok'}` }, o ? 'Dipakai' : m.maintenance ? 'Perawatan' : 'Kosong')),
        o && h('div', { class: 'small muted' }, `${o.id}, ${o.customerName}`),
        h('button', { class: 'btn ghost small', disabled: !!o, onclick: () => act(ctx, () => api.post(`/api/machines/${m.id}/maintenance`), 'Status mesin diubah.') }, m.maintenance ? 'Aktifkan' : 'Set perawatan'));
    })))));
}

function students(ctx) {
  const list = ctx.snap.users.filter((u) => u.role === 'student');
  return h('div', { class: 'stack' }, h('h1', {}, 'Mahasiswa'), h('p', { class: 'muted small' }, 'Cek KTM di meja kasir lalu aktifkan diskon.'),
    h('div', { class: 'grid cols2' }, list.map((u) => h('div', { class: 'card row between' }, h('div', {}, h('strong', {}, u.name), h('div', { class: 'small muted' }, u.phone)),
      u.verified ? h('span', { class: 'chip ok' }, 'Terverifikasi') : h('button', { class: 'btn small', onclick: () => act(ctx, () => api.post(`/api/users/${u.id}/verify`), 'Diskon mahasiswa diaktifkan.') }, 'Verifikasi KTM')))));
}

export const tabs = [
  { id: 'antrean', label: 'Antrean', icon: '☰', render: queue },
  { id: 'input', label: 'Input', icon: '+', render: walkIn },
  { id: 'bayar', label: 'Bayar', icon: 'Rp', render: pay, badge: (ctx) => ctx.snap.orders.filter((o) => isActive(o) && o.payStatus === 'menunggu').length },
  { id: 'mesin', label: 'Mesin', icon: '⚙', render: machines },
  { id: 'mhs', label: 'Mahasiswa', icon: '✓', render: students },
  { id: 'notif', label: 'Notifikasi', icon: '🔔', render: notificationsView, badge: (ctx) => ctx.snap.notices.filter((n) => !n.read).length },
  { id: 'profil', label: 'Profil', icon: '☺', render: profileView },
];
