import { h, rupiah, SERVICE, UNITS, PERFUME, toast, isActive, total, quantity, STAGE_LABEL } from './util.js';
import * as api from './api.js';
import { act, empty, orderCard, stat, stepper, notificationsView, profileView } from './shared.js';

function home(ctx) {
  const { snap, user } = ctx;
  const active = snap.orders.filter(isActive);
  const p = snap.prices;
  return h('div', { class: 'gap-lg' },
    h('div', { class: 'row between wrap' }, h('div', {}, h('h1', {}, `Halo, ${user.name.split(' ')[0]}`), h('div', { class: 'muted small' }, user.address || 'Lengkapi alamat kos di Profil')), h('button', { class: 'btn', onclick: () => ctx.go('baru') }, 'Pesan laundry')),
    h('section', { class: 'stack' }, h('h2', {}, 'Pesanan aktif'),
      active.length ? h('div', { class: 'grid cols2' }, active.map((o) => orderCard(o, (x) => ctx.open(x.id)))) : empty('Tidak ada pesanan aktif.')),
    h('div', { class: 'grid cols2' },
      h('section', { class: 'card tint' }, h('h2', {}, 'Daftar harga'), h('dl', { class: 'kv' },
        h('dt', {}, 'Kiloan Reguler'), h('dd', {}, `${rupiah(p.regulerPerKg)}/kg`), h('dt', {}, 'Kiloan Express'), h('dd', {}, `${rupiah(p.expressPerKg)}/kg`),
        Object.entries(p.units).flatMap(([k, v]) => [h('dt', {}, UNITS[k]), h('dd', {}, rupiah(v))])),
      user.verified && h('p', { class: 'bold small' }, `Diskon mahasiswa ${p.studentDiscountPct}% aktif untukmu.`)),
      h('section', { class: 'card' }, h('h2', {}, 'Poin dan voucher'), h('div', { class: 'stat' }, h('div', { class: 'v' }, user.points.toLocaleString('id-ID')), h('div', { class: 'muted small' }, '1.000 poin = voucher Rp5.000. Poin bertambah 1 per Rp100 saat pesanan selesai.')))));
}

function orders(ctx) {
  const list = ctx.snap.orders;
  let filter = 'aktif';
  const box = h('div', { class: 'list' });
  const tabs = h('div', { class: 'tabs' });
  const draw = () => {
    tabs.replaceChildren(...[['aktif', 'Aktif'], ['selesai', 'Selesai'], ['semua', 'Semua']].map(([k, l]) => h('button', { 'aria-pressed': k === filter, onclick: () => { filter = k; draw(); } }, l)));
    const rows = list.filter((o) => (filter === 'aktif' ? isActive(o) : filter === 'selesai' ? !isActive(o) : true));
    box.replaceChildren(...(rows.length ? rows.map((o) => orderCard(o, (x) => ctx.open(x.id))) : [empty('Tidak ada pesanan.')]));
  };
  draw();
  return h('div', { class: 'stack' }, h('h1', {}, 'Pesanan'), tabs, box);
}

function newOrder(ctx) {
  const { user, snap } = ctx;
  const p = snap.prices;
  const st = { service: 'reguler', perfume: 'sakura', pickup: true, delivery: true, voucher: false, items: {} };
  const preview = h('div', { class: 'card tint small', 'aria-live': 'polite' });
  const unitBox = h('div', { class: 'grid cols2', hidden: true }, Object.entries(UNITS).map(([k, l]) => h('div', {}, h('label', { for: `u-${k}` }, `${l} (${rupiah(p.units[k])})`),
    h('input', { id: `u-${k}`, type: 'number', min: 0, max: 50, value: 0, oninput: (e) => { st.items[k] = Math.max(0, Math.min(50, Number(e.target.value) || 0)); draw(); } }))));
  const radio = (name, opts, key) => h('div', { class: 'tabs', role: 'radiogroup' }, opts.map(([v, l]) => h('button', { type: 'button', role: 'radio', 'aria-pressed': String(st[key] === v), 'aria-checked': String(st[key] === v), onclick: () => { st[key] = v; rerender(); } }, l)));
  const toggle = (id, label, key, disabled = false) => h('label', { class: 'row', for: id }, h('input', { id, type: 'checkbox', checked: st[key], disabled, onchange: (e) => { st[key] = e.target.checked; draw(); } }), label);
  const note = h('textarea', { id: 'note', placeholder: 'Catatan untuk kasir (opsional)', maxlength: 300 });
  const root = h('form', { class: 'stack', onsubmit: async (e) => {
    e.preventDefault();
    const ok = await act(ctx, () => api.post('/api/orders', { service: st.service, perfume: st.perfume, note: note.value, courierPickup: st.pickup, courierDelivery: st.delivery, items: st.service === 'satuan' ? st.items : {}, useVoucher: st.voucher }), 'Pesanan dibuat.');
    if (ok) ctx.go('pesanan');
  } });
  function draw() {
    const per = st.service === 'express' ? p.expressPerKg : p.regulerPerKg;
    const fee = st.perfume === 'sakura' ? 0 : p.premiumPerfume;
    const est = st.service === 'satuan' ? `Estimasi dihitung setelah ditimbang: ${Object.entries(st.items).filter(([, v]) => v > 0).map(([k, v]) => `${v} ${UNITS[k]}`).join(', ') || 'pilih barang'}` : `${rupiah(per)}/kg${fee ? ` + parfum ${rupiah(fee)}` : ''}. Total pasti setelah ditimbang.`;
    preview.textContent = est + (user.verified ? ` Diskon mahasiswa ${p.studentDiscountPct}% otomatis.` : '');
    unitBox.hidden = st.service !== 'satuan';
  }
  function rerender() {
    root.replaceChildren(h('h1', {}, 'Pesan laundry'),
      h('div', {}, h('label', {}, 'Layanan'), radio('service', Object.entries(SERVICE), 'service')),
      unitBox,
      h('div', {}, h('label', {}, 'Parfum'), radio('perfume', Object.entries(PERFUME), 'perfume')),
      toggle('pk', 'Dijemput kurir', 'pickup'), toggle('dl', 'Diantar kurir', 'delivery'),
      toggle('vc', `Pakai voucher Rp5.000 (1.000 poin, kamu punya ${user.points.toLocaleString('id-ID')})`, 'voucher', user.points < 1000),
      h('div', {}, h('label', { for: 'note' }, 'Catatan'), note), preview, h('button', { class: 'btn block', type: 'submit' }, 'Buat pesanan'));
    draw();
  }
  rerender();
  return root;
}

export const tabs = [
  { id: 'beranda', label: 'Beranda', icon: '⌂', render: home },
  { id: 'pesanan', label: 'Pesanan', icon: '☰', render: orders },
  { id: 'baru', label: 'Pesan', icon: '+', render: newOrder },
  { id: 'notif', label: 'Notifikasi', icon: '🔔', render: notificationsView, badge: (ctx) => ctx.snap.notices.filter((n) => !n.read).length },
  { id: 'profil', label: 'Profil', icon: '☺', render: profileView },
];
