/** Pembantu DOM tanpa framework: h() membuat elemen, rupiah/tanggal memformat angka. */
export function h(tag, attrs = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs ?? {})) {
    if (v == null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k === 'value') el.value = v;
    else if (v === true) el.setAttribute(k, '');
    else el.setAttribute(k, v);
  }
  for (const kid of kids.flat(Infinity)) {
    if (kid == null || kid === false) continue;
    el.append(kid instanceof Node ? kid : document.createTextNode(String(kid)));
  }
  return el;
}

export const rupiah = (n) => `${n < 0 ? '-' : ''}Rp${Math.abs(Math.round(n)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.')}`;
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const TZ_MS = 7 * 3600e3; // zona waktu outlet (WIB)
const local = (iso) => new Date(new Date(iso).getTime() + TZ_MS);
const p2 = (n) => String(n).padStart(2, '0');
export const shortDate = (iso) => { const d = local(iso); return `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}`; };
export const clock = (iso) => { const d = local(iso); return `${p2(d.getUTCHours())}:${p2(d.getUTCMinutes())}`; };
export const dateTime = (iso) => `${shortDate(iso)}, ${clock(iso)}`;
export const ago = (iso) => {
  const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (m < 1) return 'Baru saja';
  if (m < 60) return `${m} menit lalu`;
  if (m < 1440) return `${Math.floor(m / 60)} jam lalu`;
  return m < 2880 ? 'Kemarin' : shortDate(iso);
};

export const STAGES = ['dibuat', 'diterima', 'pencucian', 'pengeringan', 'setrika', 'siap', 'selesai'];
export const STAGE_LABEL = { dibuat: 'Pesanan Dibuat', diterima: 'Diterima & Ditimbang', pencucian: 'Pencucian', pengeringan: 'Pengeringan', setrika: 'Setrika & Lipat', siap: 'Siap Diantar / Diambil', selesai: 'Selesai' };
export const SERVICE = { reguler: 'Kiloan Reguler', express: 'Kiloan Express', satuan: 'Satuan' };
export const PAY = { belum: ['Belum Lunas', 'warn'], menunggu: ['Menunggu Verifikasi', 'warn'], lunas: ['Lunas', 'ok'], ditolak: ['Bukti Ditolak', 'bad'] };
export const METHOD = { qris: 'QRIS', transfer: 'Transfer Bank', tunai: 'Tunai di Kasir', cod: 'Tunai saat Diantar' };
export const UNITS = { bedcover: 'Bedcover', selimut: 'Selimut', jaket: 'Jaket', sepatu: 'Sepatu' };
export const PERFUME = { sakura: 'Sakura Breeze', lavender: 'Lavender Calm', ocean: 'Ocean Fresh' };

export const total = (o) => (o.bill ? Math.max(0, o.bill.subtotal - o.bill.discount + o.bill.perfumeFee - o.bill.voucher) : 0);
export const isActive = (o) => !o.cancelled && o.stage !== 'selesai';
export const needsPickup = (o) => isActive(o) && o.stage === 'dibuat' && o.courierPickup && !o.pickedUp;
export const needsWeighing = (o) => isActive(o) && o.stage === 'dibuat' && !needsPickup(o);
export const needsDelivery = (o) => isActive(o) && o.stage === 'siap' && o.courierDelivery;
export const canCancel = (o) => isActive(o) && o.stage === 'dibuat' && !o.pickedUp;
export function quantity(o) {
  if (o.service === 'satuan') return Object.entries(o.items).filter(([, v]) => v > 0).map(([k, v]) => `${v} ${UNITS[k]}`).join(', ');
  return o.weightKg == null ? 'Belum ditimbang' : `${o.weightKg.toFixed(1).replace('.', ',')} kg`;
}

export function toast(message, bad = false) {
  const box = document.getElementById('toasts');
  const t = h('div', { class: `toast${bad ? ' bad' : ''}` }, message);
  box.append(t);
  setTimeout(() => t.remove(), 3500);
}

/** Dialog modal berbasis <dialog>; mengembalikan elemennya agar pemanggil dapat menutupnya. */
export function modal(title, content) {
  const dlg = h('dialog', { 'aria-label': title }, h('div', { class: 'row between' }, h('h2', {}, title), h('button', { class: 'btn ghost small noprint', onclick: () => dlg.close(), 'aria-label': 'Tutup' }, 'Tutup')), content);
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
  return dlg;
}

/** Memperkecil foto di browser sebelum diunggah agar di bawah batas 2 MB server. */
export async function photoToBase64(file, maxSide = 1280) {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, maxSide / Math.max(bmp.width, bmp.height));
  const c = document.createElement('canvas');
  c.width = Math.round(bmp.width * scale);
  c.height = Math.round(bmp.height * scale);
  c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
  return c.toDataURL('image/jpeg', 0.82);
}
