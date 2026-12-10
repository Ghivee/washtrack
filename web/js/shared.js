import { h, rupiah, dateTime, STAGES, STAGE_LABEL, SERVICE, PAY, METHOD, PERFUME, total, quantity, isActive, needsPickup, needsWeighing, needsDelivery, canCancel, toast, modal, photoToBase64, ago } from './util.js';
import * as api from './api.js';

/** Menjalankan aksi API, menampilkan pesan hasilnya, lalu menyegarkan data. */
export async function act(ctx, fn, okMessage) {
  try {
    const r = await fn();
    if (okMessage) toast(okMessage);
    await ctx.refresh();
    return r ?? true;
  } catch (e) {
    toast(e.message, true);
    return false;
  }
}

export const empty = (text) => h('div', { class: 'empty' }, text);
export const stat = (label, value, sub) => h('div', { class: 'card stat' }, h('div', { class: 'muted small' }, label), h('div', { class: 'v' }, value), sub && h('div', { class: 'small muted' }, sub));
export const payChip = (o) => { const [t, c] = PAY[o.payStatus]; return h('span', { class: `chip ${c}` }, t); };

export function stepper(o) {
  const idx = STAGES.indexOf(o.stage);
  return h('div', { class: 'stepper', role: 'img', 'aria-label': `Tahap ${idx + 1} dari 7: ${STAGE_LABEL[o.stage]}` }, STAGES.map((_, i) => h('i', { class: i <= idx ? 'on' : '' })));
}

export function orderCard(o, onOpen, { showCustomer = false } = {}) {
  return h('button', { class: 'order', onclick: () => onOpen(o) },
    h('div', { class: 'row between' }, h('strong', {}, o.id), o.cancelled ? h('span', { class: 'chip bad' }, 'Dibatalkan') : h('span', { class: 'chip' }, STAGE_LABEL[o.stage])),
    h('div', { class: 'muted small' }, `${showCustomer ? `${o.customerName}, ` : ''}${SERVICE[o.service]} • ${quantity(o)}`),
    !o.cancelled && stepper(o),
    h('div', { class: 'row between small' }, h('span', { class: 'muted' }, o.bill ? rupiah(total(o)) : 'Tagihan belum terbit'), o.bill && payChip(o)));
}

async function proofImage(path) {
  const img = h('img', { class: 'proof', alt: 'Foto', width: 480 });
  api.blobUrl(path).then((u) => { img.src = u; }).catch(() => img.replaceWith(h('span', { class: 'muted small' }, '(foto tidak dapat dimuat)')));
  return img;
}

export function timeline(o) {
  return h('ol', { class: 'timeline' }, STAGES.map((s) => {
    const ev = [...o.history].reverse().find((e) => e.stage === s);
    return h('li', { class: ev ? 'done' : '' }, h('div', { class: ev ? 'bold' : '' }, STAGE_LABEL[s]), ev && h('div', { class: 'small muted' }, dateTime(ev.at)));
  }));
}

function billBlock(o) {
  if (!o.bill) return h('p', { class: 'muted' }, 'Tagihan terbit setelah cucian ditimbang.');
  const b = o.bill;
  return h('dl', { class: 'kv' },
    h('dt', {}, 'Subtotal'), h('dd', {}, rupiah(b.subtotal)),
    b.discount > 0 && [h('dt', {}, 'Diskon mahasiswa'), h('dd', {}, `-${rupiah(b.discount)}`)],
    b.perfumeFee > 0 && [h('dt', {}, 'Parfum premium'), h('dd', {}, `+${rupiah(b.perfumeFee)}`)],
    b.voucher > 0 && [h('dt', {}, 'Voucher poin'), h('dd', {}, `-${rupiah(b.voucher)}`)],
    h('dt', { class: 'bold' }, 'Total'), h('dd', {}, rupiah(total(o))));
}

export function showNota(o) {
  const body = h('div', { class: 'nota stack' },
    h('div', { class: 'bold' }, 'WashTrack Laundry'), h('div', {}, `Nota ${o.id}`), h('div', {}, dateTime(o.createdAt)),
    h('div', {}, `${o.customerName}`), h('div', {}, `${SERVICE[o.service]}, ${quantity(o)}`), billBlock(o),
    h('div', {}, `Metode: ${o.payMethod ? METHOD[o.payMethod] : '-'}`), h('div', {}, `Status: ${PAY[o.payStatus][0]}`),
    h('button', { class: 'btn noprint', onclick: () => window.print() }, 'Cetak nota'));
  modal('Nota digital', body);
}

function photoInput(onPicked) {
  let data = null;
  const preview = h('img', { class: 'proof', alt: 'Pratinjau foto', hidden: true, width: 240 });
  const input = h('input', { type: 'file', accept: 'image/*', capture: 'environment', 'aria-label': 'Pilih foto', onchange: async (e) => {
    const f = e.target.files[0];
    if (!f) return;
    try { data = await photoToBase64(f); preview.src = data; preview.hidden = false; onPicked?.(data); } catch { toast('Foto tidak dapat dibaca.', true); }
  } });
  return { el: h('div', { class: 'stack' }, input, preview), get: () => data };
}

function promptDialog(title, label, onSubmit, { type = 'text', multiline = false } = {}) {
  const field = multiline ? h('textarea', { id: 'pf', required: true }) : h('input', { id: 'pf', type, required: true });
  const dlg = modal(title, h('form', { class: 'stack', onsubmit: async (e) => { e.preventDefault(); const ok = await onSubmit(field.value); if (ok) dlg.close(); } },
    h('div', {}, h('label', { for: 'pf' }, label), field), h('button', { class: 'btn block', type: 'submit' }, 'Simpan')));
}

/** Detail pesanan dengan aksi sesuai peran pengguna dan keadaan pesanan. */
export function openOrder(ctx, orderId) {
  const o = ctx.snap.orders.find((x) => x.id === orderId);
  if (!o) return;
  const role = ctx.user.role;
  const actions = h('div', { class: 'stack noprint' });
  const A = (label, fn, cls = '') => h('button', { class: `btn block ${cls}`, onclick: async () => { const r = await fn(); if (r !== false) dlg.close(); } }, label);
  const call = (fn, msg) => () => act(ctx, fn, msg);

  if (role === 'student') {
    if (canCancel(o)) actions.append(A('Batalkan pesanan', call(() => api.post(`/api/orders/${o.id}/cancel`), 'Pesanan dibatalkan.'), 'bad'));
    if (o.bill && !o.cancelled && o.payStatus !== 'lunas' && o.payStatus !== 'menunggu') actions.append(A('Bayar sekarang', async () => { dlg.close(); payDialog(ctx, o); return false; }));
    if (o.payStatus === 'lunas') actions.append(A('Lihat nota', async () => { showNota(o); return false; }, 'ghost'));
  }
  if (role === 'courier') {
    if (needsPickup(o)) actions.append(A('Konfirmasi dijemput', call(() => api.post(`/api/orders/${o.id}/pickup`), 'Pesanan dijemput.')));
    if (needsDelivery(o)) {
      const photo = photoInput();
      const cash = h('input', { type: 'checkbox', id: 'cash' });
      actions.append(h('div', { class: 'card stack' }, h('strong', {}, 'Serah terima'), photo.el,
        o.payStatus !== 'lunas' && h('label', { class: 'row', for: 'cash' }, cash, `Tunai ${rupiah(total(o))} sudah diterima`),
        h('button', { class: 'btn block', onclick: async () => { if (await act(ctx, () => api.post(`/api/orders/${o.id}/delivery`, { photo: photo.get() ?? undefined, cashReceived: cash.checked }), 'Pesanan diserahkan.')) dlg.close(); } }, 'Konfirmasi antar')));
      actions.append(A('Laporkan kendala', async () => { dlg.close(); promptDialog('Kendala pengantaran', 'Ceritakan kendalanya', (v) => act(ctx, () => api.post(`/api/orders/${o.id}/delivery-issue`, { issue: v }), 'Kendala dilaporkan.'), { multiline: true }); return false; }, 'ghost'));
    }
  }
  if (role === 'cashier') cashierActions(ctx, o, actions, A, call, () => dlg);

  const body = h('div', { class: 'stack' },
    h('div', { class: 'row wrap' }, o.cancelled ? h('span', { class: 'chip bad' }, 'Dibatalkan') : h('span', { class: 'chip' }, STAGE_LABEL[o.stage]), payChip(o)),
    h('dl', { class: 'kv' }, h('dt', {}, 'Pelanggan'), h('dd', {}, o.customerName), h('dt', {}, 'Layanan'), h('dd', {}, SERVICE[o.service]),
      h('dt', {}, 'Jumlah'), h('dd', {}, quantity(o)), h('dt', {}, 'Parfum'), h('dd', {}, PERFUME[o.perfume]),
      h('dt', {}, 'Jemput'), h('dd', {}, o.courierPickup ? 'Kurir' : 'Antar sendiri'), h('dt', {}, 'Antar'), h('dd', {}, o.courierDelivery ? 'Kurir' : 'Ambil sendiri')),
    role !== 'student' && o.address && h('p', { class: 'small' }, `${o.address}${o.landmark ? ` (${o.landmark})` : ''}`),
    o.note && h('p', { class: 'card tint small' }, `Catatan: ${o.note}`),
    o.deliveryIssue && h('p', { class: 'chip bad' }, `Kendala: ${o.deliveryIssue}`),
    o.machineId && o.machineEndsAt && h('p', { class: 'small muted' }, `Mesin ${o.machineId.toUpperCase()} sampai ${dateTime(o.machineEndsAt)}`),
    h('h3', {}, 'Rincian biaya'), billBlock(o),
    o.proofPath && [h('h3', {}, 'Bukti pembayaran'), o.rejectReason && h('p', { class: 'error small' }, `Ditolak: ${o.rejectReason}`), ...[]],
    h('h3', {}, 'Riwayat tahap'), timeline(o), actions);
  const dlg = modal(o.id, body);
  if (o.proofPath && role !== 'student') proofImage(o.proofPath).then((img) => body.insertBefore(img, body.querySelector('h3:nth-of-type(3)')));
  else if (o.proofPath) proofImage(o.proofPath).then((img) => body.insertBefore(img, body.querySelector('h3:nth-of-type(3)')));
}

function cashierActions(ctx, o, actions, A, call, dlg) {
  const machinesFor = (type) => ctx.snap.machines.filter((m) => m.type === type && !m.maintenance && !ctx.snap.orders.some((x) => x.id !== o.id && isActive(x) && x.machineId === m.id));
  if (needsWeighing(o)) {
    actions.append(A(o.service === 'satuan' ? 'Terbitkan tagihan' : 'Timbang dan terbitkan tagihan', async () => {
      if (o.service === 'satuan') { await act(ctx, () => api.post(`/api/orders/${o.id}/weigh`, { weightKg: 0 }), 'Tagihan terbit.'); return true; }
      dlg().close();
      promptDialog('Berat cucian (kg)', 'Berat 0,5 sampai 50 kg', (v) => act(ctx, () => api.post(`/api/orders/${o.id}/weigh`, { weightKg: Number(v.replace(',', '.')) }), 'Tagihan terbit.'), { type: 'text' });
      return false;
    }));
  }
  const need = { diterima: ['washer', 'Mesin cuci'], pencucian: ['dryer', 'Pengering'], pengeringan: ['iron', 'Meja setrika'] }[o.stage];
  if (isActive(o) && ['diterima', 'pencucian', 'pengeringan', 'setrika'].includes(o.stage)) {
    if (need) {
      const free = machinesFor(need[0]);
      const sel = h('select', { 'aria-label': need[1] }, free.map((m) => h('option', { value: m.id }, m.name)));
      const dur = h('select', { 'aria-label': 'Durasi' }, [20, 30, 45, 60].map((m) => h('option', { value: m, selected: m === 45 }, `${m} menit`)));
      actions.append(h('div', { class: 'card stack' }, h('strong', {}, `Lanjut: pakai ${need[1].toLowerCase()}`),
        free.length ? h('div', { class: 'grid cols2' }, sel, dur) : h('p', { class: 'error small' }, `Tidak ada ${need[1].toLowerCase()} kosong.`),
        h('button', { class: 'btn block', disabled: !free.length, onclick: async () => { if (await act(ctx, () => api.post(`/api/orders/${o.id}/advance`, { machineId: sel.value, minutes: Number(dur.value) }), 'Tahap dimajukan.')) dlg().close(); } }, 'Majukan tahap')));
    } else actions.append(A('Selesai setrika, tandai siap', call(() => api.post(`/api/orders/${o.id}/advance`, {}), 'Pesanan siap.')));
  }
  if (o.payStatus === 'menunggu') {
    actions.append(A('Setujui bukti bayar', call(() => api.post(`/api/orders/${o.id}/payment/approve`), 'Pembayaran disetujui.'), 'ok'));
    actions.append(A('Tolak bukti', async () => { dlg().close(); promptDialog('Tolak bukti', 'Alasan penolakan', (v) => act(ctx, () => api.post(`/api/orders/${o.id}/payment/reject`, { reason: v }), 'Bukti ditolak.'), { multiline: true }); return false; }, 'bad'));
  }
  if (o.bill && !o.cancelled && o.payStatus !== 'lunas' && o.payStatus !== 'menunggu') actions.append(A('Terima tunai di kasir', call(() => api.post(`/api/orders/${o.id}/payment/cash`), 'Pembayaran dicatat.'), 'ghost'));
  if (isActive(o) && o.stage === 'siap' && !o.courierDelivery) actions.append(A('Serahkan ke pelanggan', call(() => api.post(`/api/orders/${o.id}/handover`), 'Pesanan diserahkan.')));
  if (o.payStatus === 'lunas') actions.append(A('Lihat nota', async () => { showNota(o); return false; }, 'ghost'));
}

function payDialog(ctx, o) {
  const p = ctx.snap.prices;
  let method = 'transfer';
  const photo = photoInput();
  const methodBox = h('div', { class: 'tabs' }, [['transfer', 'Transfer'], ['qris', 'QRIS']].map(([k, l]) => h('button', { type: 'button', 'aria-pressed': k === method, onclick: (e) => { method = k; methodBox.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', b === e.currentTarget)); } }, l)));
  const dlg = modal(`Bayar ${rupiah(total(o))}`, h('div', { class: 'stack' },
    h('p', { class: 'card tint small' }, `Transfer ke ${p.bankName} ${p.bankAccount} a.n. ${p.bankHolder}`), methodBox,
    h('label', {}, 'Foto bukti pembayaran'), photo.el,
    h('button', { class: 'btn block', onclick: async () => { if (await act(ctx, () => api.post(`/api/orders/${o.id}/proof`, { method, photo: photo.get() ?? undefined }), 'Bukti terkirim, menunggu kasir.')) dlg.close(); } }, 'Kirim bukti'),
    o.courierDelivery && h('button', { class: 'btn ghost block', onclick: async () => { if (await act(ctx, () => api.post(`/api/orders/${o.id}/cod`), 'Bayar tunai saat diantar.')) dlg.close(); } }, 'Bayar tunai saat diantar')));
}

export function notificationsView(ctx) {
  const list = ctx.snap.notices;
  return h('div', { class: 'stack' },
    h('div', { class: 'row between' }, h('h1', {}, 'Notifikasi'), list.some((n) => !n.read) && h('button', { class: 'btn ghost small', onclick: () => act(ctx, () => api.post('/api/notices/read-all')) }, 'Tandai semua dibaca')),
    list.length ? h('div', { class: 'list' }, list.map((n) => h('button', { class: 'order', onclick: async () => { if (!n.read) await act(ctx, () => api.post(`/api/notices/${n.id}/read`)); if (n.orderId) ctx.open(n.orderId); } },
      h('div', { class: 'row between' }, h('strong', {}, n.title), !n.read && h('span', { class: 'chip' }, 'Baru')), h('div', { class: 'small muted' }, n.body), h('div', { class: 'small muted' }, ago(n.at))))) : empty('Belum ada notifikasi.'));
}

export function profileView(ctx) {
  const u = ctx.user;
  const f = (id, label, val, type = 'text') => h('div', { class: 'field' }, h('label', { for: id }, label), h('input', { id, type, value: val ?? '', autocomplete: 'off' }));
  const form = h('form', { class: 'card stack', onsubmit: async (e) => {
    e.preventDefault();
    const v = (id) => form.querySelector(`#${id}`)?.value ?? undefined;
    await act(ctx, () => api.patch('/api/me', { name: v('pn'), phone: v('pp'), email: v('pe'), address: v('pa'), landmark: v('pl') }), 'Profil disimpan.');
  } }, f('pn', 'Nama', u.name), f('pp', 'Nomor HP', u.phone), f('pe', 'Email', u.email, 'email'),
  u.role === 'student' && [f('pa', 'Alamat kos', u.address), f('pl', 'Patokan', u.landmark)], h('button', { class: 'btn', type: 'submit' }, 'Simpan'));
  return h('div', { class: 'stack' }, h('h1', {}, 'Profil'),
    h('div', { class: 'card tint row between wrap' }, h('div', {}, h('strong', {}, u.name), h('div', { class: 'small muted' }, `${u.role} • ${u.campus || 'WashTrack'}`)),
      u.role === 'student' && h('div', { class: 'right' }, h('div', { class: 'bold' }, `${u.points.toLocaleString('id-ID')} poin`), h('div', { class: 'small muted' }, u.verified ? 'KTM terverifikasi, diskon aktif' : 'KTM belum diverifikasi'))),
    form, h('button', { class: 'btn ghost', onclick: () => ctx.logout() }, 'Keluar'));
}
