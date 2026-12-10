import { h, isActive, needsPickup, needsDelivery } from './util.js';
import * as api from './api.js';
import { act, empty, orderCard, stat, notificationsView, profileView } from './shared.js';

function list(ctx, title, rows, subtitle) {
  return h('div', { class: 'stack' }, h('h1', {}, title), subtitle && h('p', { class: 'muted small' }, subtitle),
    rows.length ? h('div', { class: 'grid cols2' }, rows.map((o) => orderCard(o, (x) => ctx.open(x.id), { showCustomer: true }))) : empty('Tidak ada tugas.'));
}

const pickup = (ctx) => {
  const me = ctx.user;
  return h('div', { class: 'stack' },
    h('label', { class: 'card row between', for: 'on' }, h('div', {}, h('strong', {}, 'Status kurir'), h('div', { class: 'small muted' }, me.online ? 'Online, siap menerima tugas' : 'Offline')),
      h('input', { id: 'on', type: 'checkbox', checked: me.online, 'aria-label': 'Online', onchange: (e) => act(ctx, () => api.put('/api/me/online', { online: e.target.checked })).then(() => { ctx.user.online = e.target.checked; }) })),
    list(ctx, 'Jemput', ctx.snap.orders.filter(needsPickup), 'Pesanan yang menunggu dijemput di kos pelanggan.'));
};
const deliver = (ctx) => list(ctx, 'Antar', ctx.snap.orders.filter(needsDelivery), 'Pesanan siap diantar. Ambil foto serah terima di detail.');
const history = (ctx) => list(ctx, 'Riwayat', ctx.snap.orders.filter((o) => o.stage === 'selesai' && o.courierDelivery).slice(0, 30), 'Pengantaran terakhir.');

export const tabs = [
  { id: 'jemput', label: 'Jemput', icon: '↑', render: pickup, badge: (ctx) => ctx.snap.orders.filter(needsPickup).length },
  { id: 'antar', label: 'Antar', icon: '↓', render: deliver, badge: (ctx) => ctx.snap.orders.filter(needsDelivery).length },
  { id: 'riwayat', label: 'Riwayat', icon: '⟲', render: history },
  { id: 'notif', label: 'Notifikasi', icon: '🔔', render: notificationsView, badge: (ctx) => ctx.snap.notices.filter((n) => !n.read).length },
  { id: 'profil', label: 'Profil', icon: '☺', render: profileView },
];
