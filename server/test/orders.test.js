import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { start, newOrder, PNG } from './helpers.js';

let t;
before(async () => { t = await start(); });
after(async () => { await t.close(); });

const err = (r, status, msg) => { assert.equal(r.status, status, JSON.stringify(r.body)); if (msg) assert.equal(r.body.error.message, msg); };
const weigh = (id, kg) => t.cashier.post(`/api/orders/${id}/weigh`, { weightKg: kg });
/** Memajukan pesanan sampai tahap siap lewat tiga mesin; setiap langkah harus berhasil. */
const toReady = async (id, machines) => {
  for (const m of machines) assert.equal((await t.cashier.post(`/api/orders/${id}/advance`, { machineId: m })).status, 200, `advance ${m}`);
  const r = await t.cashier.post(`/api/orders/${id}/advance`, {});
  assert.equal(r.status, 200);
  return r;
};
const pickupAndWeigh = async (over = {}, kg = 4) => {
  const o = (await newOrder(t, over)).body;
  await t.courier.post(`/api/orders/${o.id}/pickup`);
  const w = await weigh(o.id, kg);
  return { id: o.id, o: w.body, w };
};

test('BB-08 pesanan jemput kurir dibuat, belum ditimbang, kurir dapat notifikasi', async () => {
  const before = (await t.courier.get('/api/sync')).body.notices.length;
  const r = await newOrder(t);
  assert.equal(r.status, 201);
  assert.match(r.body.id, /^WT-20261210-\d{3}$/);
  assert.equal(r.body.stage, 'dibuat');
  assert.equal(r.body.weightKg, null);
  assert.equal((await t.courier.get('/api/sync')).body.notices.length, before + 1);
});

test('BB-09/10 pesanan satuan tanpa barang dan jemput tanpa alamat ditolak', async () => {
  err(await newOrder(t, { service: 'satuan', items: {} }), 422, 'Pilih minimal satu barang satuan.');
  const reg = (await t.call('POST', '/api/auth/register', { body: { name: 'Tanpa Alamat', phone: '0877-1111-2222', email: 'noaddr@contoh.test', password: 'rahasia1', address: '', landmark: '' } })).body;
  const r = await t.call('POST', '/api/orders', { token: reg.accessToken, body: { service: 'reguler', courierPickup: true, courierDelivery: false } });
  err(r, 422, 'Lengkapi alamat kos di profil dulu.');
});

test('BB-14 total reguler 4 kg, parfum premium, diskon mahasiswa, voucher = Rp20.800', async () => {
  const { o } = await pickupAndWeigh({ perfume: 'lavender', useVoucher: true }, 4);
  assert.deepEqual(o.bill, { subtotal: 28000, discount: 4200, perfumeFee: 2000, voucher: 5000 });
  assert.equal(o.stage, 'diterima');
});

test('BB-11/12 voucher memotong 1.000 poin dan pembatalan mengembalikannya', async () => {
  const pts = async () => (await t.student.get('/api/me')).body.points;
  const p0 = await pts();
  const o = (await newOrder(t, { useVoucher: true })).body;
  assert.equal(await pts(), p0 - 1000);
  const c = await t.student.post(`/api/orders/${o.id}/cancel`);
  assert.equal(c.status, 200);
  assert.equal(c.body.cancelled, true);
  assert.equal(await pts(), p0);
});

test('BB-13 pembatalan setelah dijemput ditolak', async () => {
  const o = (await newOrder(t)).body;
  await t.courier.post(`/api/orders/${o.id}/pickup`);
  err(await t.student.post(`/api/orders/${o.id}/cancel`), 422, 'Pesanan sudah diproses, tidak bisa dibatalkan.');
});

test('BB-15 express 3 kg dengan diskon mahasiswa = Rp30.600', async () => {
  const { o } = await pickupAndWeigh({ service: 'express' }, 3);
  assert.equal(o.bill.subtotal, 36000);
  assert.equal(o.bill.discount, 5400);
});

test('BB-16 satuan bedcover 1 + jaket 2 + parfum: subtotal 55.000', async () => {
  const { o } = await pickupAndWeigh({ service: 'satuan', items: { bedcover: 1, jaket: 2 }, perfume: 'ocean' }, 0);
  assert.equal(o.bill.subtotal, 55000);
  assert.equal(o.bill.perfumeFee, 2000);
});

test('BB-17/18/19 batas berat 0,5 sampai 50 kg', async () => {
  const o = (await newOrder(t, { courierPickup: false })).body;
  err(await weigh(o.id, 0.4), 422, 'Berat harus 0,5 sampai 50 kg.');
  err(await weigh(o.id, 51), 422, 'Berat harus 0,5 sampai 50 kg.');
  const ok = await weigh(o.id, 0.5);
  assert.equal(ok.status, 200);
  assert.equal(ok.body.bill.subtotal, 3500);
});

test('BB-20 menimbang pesanan yang tidak menunggu timbangan ditolak', async () => {
  const { id } = await pickupAndWeigh();
  err(await weigh(id, 3), 422, 'Pesanan ini tidak menunggu timbangan.');
  const fresh = (await newOrder(t)).body; // jemput belum dikonfirmasi
  err(await weigh(fresh.id, 3), 422, 'Pesanan ini tidak menunggu timbangan.');
});

test('BB-21/22/23/24 mesin: wajib kosong, durasi tersimpan, deterjen 0,03 L/kg', async () => {
  const a = await pickupAndWeigh({ courierDelivery: false }, 4);
  const b = await pickupAndWeigh({ courierDelivery: false }, 2);
  err(await t.cashier.post(`/api/orders/${a.id}/advance`, {}), 422, 'Pilih mesin cuci yang sedang kosong.');
  const before = (await t.cashier.get('/api/sync')).body.detergentLiters;
  const adv = await t.cashier.post(`/api/orders/${a.id}/advance`, { machineId: 'w5', minutes: 30 });
  assert.equal(adv.status, 200);
  assert.equal(adv.body.stage, 'pencucian');
  assert.equal(new Date(adv.body.machineEndsAt) - t.time.now, 30 * 60_000);
  const after = (await t.cashier.get('/api/sync')).body.detergentLiters;
  assert.ok(Math.abs(before - after - 0.12) < 1e-9);
  err(await t.cashier.post(`/api/orders/${b.id}/advance`, { machineId: 'w5' }), 422, 'Pilih mesin cuci yang sedang kosong.');
  const next = await t.cashier.post(`/api/orders/${a.id}/advance`, { machineId: 'd1' });
  assert.equal(next.body.stage, 'pengeringan');
  err(await t.cashier.post(`/api/orders/${b.id}/advance`, { machineId: 'w5' }).then(async () => t.cashier.post(`/api/orders/${b.id}/advance`, { machineId: 'd1' })), 422, 'Pilih pengering yang sedang kosong.');
  err(await t.cashier.post(`/api/orders/${b.id}/advance`, { machineId: 'd3' }), 422, 'Pilih pengering yang sedang kosong.');
});

test('BB-25 penambahan deterjen: 0, 0.5, dan 501 ditolak, 1 diterima', async () => {
  const b = (await t.cashier.get('/api/sync')).body.detergentLiters;
  err(await t.cashier.post('/api/outlet/detergent', { liters: 0 }), 422, 'Isi 1 sampai 500 liter.');
  err(await t.cashier.post('/api/outlet/detergent', { liters: 0.5 }), 422, 'Isi 1 sampai 500 liter.');
  err(await t.cashier.post('/api/outlet/detergent', { liters: 501 }), 422, 'Isi 1 sampai 500 liter.');
  const ok = await t.cashier.post('/api/outlet/detergent', { liters: 1 });
  assert.equal(ok.body.detergentLiters, b + 1);
});

test('BB-26..30 alur bukti transfer: tanpa foto, menunggu, tolak tanpa alasan, tolak, setujui', async () => {
  const { id } = await pickupAndWeigh();
  err(await t.student.post(`/api/orders/${id}/proof`, { method: 'transfer' }), 422, 'Pilih foto bukti pembayaran dulu.');
  const up = await t.student.post(`/api/orders/${id}/proof`, { method: 'transfer', photo: PNG });
  assert.equal(up.body.payStatus, 'menunggu');
  assert.match(up.body.proofPath, /^\/uploads\/.+\.png$/);
  err(await t.cashier.post(`/api/orders/${id}/payment/reject`, { reason: '  ' }), 422, 'Tuliskan alasan penolakan.');
  const rej = await t.cashier.post(`/api/orders/${id}/payment/reject`, { reason: 'Nominal tidak sesuai' });
  assert.equal(rej.body.payStatus, 'ditolak');
  assert.equal(rej.body.rejectReason, 'Nominal tidak sesuai');
  await t.student.post(`/api/orders/${id}/proof`, { method: 'transfer', photo: PNG });
  const ok = await t.cashier.post(`/api/orders/${id}/payment/approve`);
  assert.equal(ok.body.payStatus, 'lunas');
  assert.equal(ok.body.paidAt, t.time.now.toISOString());
});

test('BB-31 COD hanya untuk antar kurir', async () => {
  const { id } = await pickupAndWeigh({ courierDelivery: false });
  err(await t.student.post(`/api/orders/${id}/cod`), 422, 'Bayar saat diantar hanya untuk antar kurir.');
});

test('BB-32 serah terima di outlet butuh lunas', async () => {
  const { id } = await pickupAndWeigh({ courierDelivery: false });
  const siap = await toReady(id, ['w6', 'd2', 'i1']);
  assert.equal(siap.body.stage, 'siap');
  err(await t.cashier.post(`/api/orders/${id}/handover`), 422, 'Tagihan belum lunas.');
  await t.cashier.post(`/api/orders/${id}/payment/cash`);
  const done = await t.cashier.post(`/api/orders/${id}/handover`);
  assert.equal(done.body.stage, 'selesai');
});

test('BB-33..36 pengantaran: foto wajib, tunai wajib, transfer diperiksa, poin bertambah', async () => {
  const { id, o } = await pickupAndWeigh({}, 4);
  await toReady(id, ['w3', 'd4', 'i1']);
  err(await t.courier.post(`/api/orders/${id}/delivery`, { cashReceived: true }), 422, 'Ambil foto bukti serah terima dulu.');
  err(await t.courier.post(`/api/orders/${id}/delivery`, { photo: PNG }), 422, 'Terima pembayaran tunai sebelum menyerahkan.');
  await t.student.post(`/api/orders/${id}/proof`, { method: 'qris', photo: PNG });
  err(await t.courier.post(`/api/orders/${id}/delivery`, { photo: PNG }), 422, 'Bukti transfer masih diperiksa kasir.');
  await t.cashier.post(`/api/orders/${id}/payment/approve`);
  const pts0 = (await t.student.get('/api/me')).body.points;
  const done = await t.courier.post(`/api/orders/${id}/delivery`, { photo: PNG });
  assert.equal(done.body.stage, 'selesai');
  const total = o.bill.subtotal - o.bill.discount + o.bill.perfumeFee - o.bill.voucher;
  assert.equal((await t.student.get('/api/me')).body.points, pts0 + Math.floor(total / 100));
});

test('COD: kurir menerima tunai lalu pesanan lunas dengan metode cod', async () => {
  const { id } = await pickupAndWeigh();
  await toReady(id, ['w2', 'd2', 'i3']);
  const done = await t.courier.post(`/api/orders/${id}/delivery`, { photo: PNG, cashReceived: true });
  assert.equal(done.body.payStatus, 'lunas');
  assert.equal(done.body.payMethod, 'cod');
});

test('BB-37/38 laporan kendala antar', async () => {
  const { id } = await pickupAndWeigh();
  err(await t.courier.post(`/api/orders/${id}/delivery-issue`, { issue: ' ' }), 422, 'Tuliskan kendalanya.');
  const n0 = (await t.student.get('/api/sync')).body.notices.length;
  const r = await t.courier.post(`/api/orders/${id}/delivery-issue`, { issue: 'Pagar kos terkunci' });
  assert.equal(r.body.deliveryIssue, 'Pagar kos terkunci');
  assert.equal((await t.student.get('/api/sync')).body.notices.length, n0 + 1);
});

test('BB-39 verifikasi KTM mengaktifkan diskon dan memberi notifikasi', async () => {
  const reg = (await t.call('POST', '/api/auth/register', { body: { name: 'Mahasiswa Baru', phone: '0856-1111-3333', email: 'baru@contoh.test', password: 'rahasia1', address: 'Kos Baru 5', landmark: '' } })).body;
  const me = (tok) => t.call('GET', '/api/me', { token: tok });
  assert.equal((await me(reg.accessToken)).body.verified, false);
  assert.equal((await t.cashier.post(`/api/users/${reg.user.id}/verify`)).status, 204);
  assert.equal((await me(reg.accessToken)).body.verified, true);
  const snap = (await t.call('GET', '/api/sync', { token: reg.accessToken })).body;
  assert.equal(snap.notices[0].title, 'KTM terverifikasi');
});

test('BB-40/41 walk-in langsung diterima; nomor tidak valid ditolak', async () => {
  const ok = await t.cashier.post('/api/orders/walk-in', { name: 'Pelanggan Walk-in', phone: '0899-9999-1111', address: '', service: 'reguler', weightKg: 2.5 });
  assert.equal(ok.status, 201);
  assert.equal(ok.body.stage, 'diterima');
  assert.equal(ok.body.bill.subtotal, 17500);
  err(await t.cashier.post('/api/orders/walk-in', { name: 'X', phone: '12', service: 'reguler', weightKg: 2 }), 422, 'Isi nama dan nomor HP yang valid.');
});

test('mahasiswa hanya melihat dan menyentuh pesanannya sendiri', async () => {
  const snap = (await t.student.get('/api/sync')).body;
  assert.ok(snap.orders.every((o) => o.studentId === 's1'));
  assert.equal(snap.users.length, 1);
  const other = (await t.cashier.get('/api/orders?q=Nadia')).body[0];
  assert.equal((await t.student.get(`/api/orders/${other.id}`)).status, 403);
  err(await t.student.post(`/api/orders/${other.id}/cancel`), 403);
});

test('BB-48/49 tarif baru tidak mengubah tagihan lama; validasi tarif', async () => {
  const { id, o } = await pickupAndWeigh({}, 4);
  const prices = (await t.owner.get('/api/sync')).body.prices;
  const upd = await t.owner.put('/api/outlet/prices', { ...prices, regulerPerKg: 7500 });
  assert.equal(upd.status, 200);
  assert.equal((await t.cashier.get(`/api/orders/${id}`)).body.bill.subtotal, o.bill.subtotal);
  err(await t.owner.put('/api/outlet/prices', { ...prices, regulerPerKg: 0 }), 422, 'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.');
  err(await t.owner.put('/api/outlet/prices', { ...prices, studentDiscountPct: 101 }), 422, 'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.');
});

test('BB-45/46/47 laporan pemilik: rentang, pengeluaran mengurangi laba, ekspor CSV', async () => {
  const s30 = (await t.owner.get('/api/reports/summary?period=month')).body;
  assert.ok(s30.ordersPaid > 50);
  assert.equal(s30.profit, s30.revenue - s30.spent);
  const today = (await t.owner.get('/api/reports/summary?period=day')).body;
  assert.ok(today.paid.every((o) => o.paidAt >= '2026-12-09T17:00:00.000Z'), 'hanya pembayaran hari ini');
  assert.ok(today.ordersPaid < s30.ordersPaid, 'riwayat seed tidak masuk rentang hari ini');
  err(await t.owner.post('/api/outlet/expenses', { label: ' ', amount: 5 }), 422, 'Isi keterangan dan nominal.');
  const ex = await t.owner.post('/api/outlet/expenses', { label: 'Plastik kemasan', amount: 50000 });
  assert.equal(ex.status, 201);
  const after = (await t.owner.get('/api/reports/summary?period=month')).body;
  assert.equal(after.profit, s30.profit - 50000);
  const csv = await t.owner.get('/api/reports/export.csv?period=month');
  assert.match(csv.headers.get('content-type'), /text\/csv/);
  const lines = csv.text.split('\n');
  assert.equal(lines[0], 'Tanggal,Kode,Pelanggan,Layanan,Metode,Nominal');
  assert.equal(lines.length, s30.ordersPaid + 1);
  const trend = (await t.owner.get('/api/reports/trend?days=7')).body;
  assert.equal(trend.length, 7);
});

test('idempotensi: Idempotency-Key yang sama tidak menjalankan aksi dua kali', async () => {
  const hdr = { 'Idempotency-Key': 'abc-123' };
  const n0 = (await t.student.get('/api/orders')).body.length;
  const a = await t.student.post('/api/orders', { service: 'reguler', courierPickup: false, courierDelivery: false }, hdr);
  const b = await t.student.post('/api/orders', { service: 'reguler', courierPickup: false, courierDelivery: false }, hdr);
  assert.equal(a.status, 201);
  assert.equal(b.headers.get('idempotent-replay'), 'true');
  assert.equal(b.body.id, a.body.id);
  assert.equal((await t.student.get('/api/orders')).body.length, n0 + 1);
});

test('unggah: berkas bukan gambar ditolak, gambar tersimpan dan hanya dapat diunduh pengguna masuk', async () => {
  const { id } = await pickupAndWeigh();
  const bad = await t.student.post(`/api/orders/${id}/proof`, { method: 'transfer', photo: Buffer.from('<?php echo 1; ?> bukan gambar sama sekali').toString('base64') });
  err(bad, 400, 'Format foto harus JPEG atau PNG.');
  const ok = await t.student.post(`/api/orders/${id}/proof`, { method: 'qris', photo: PNG });
  assert.equal((await t.call('GET', ok.body.proofPath)).status, 401);
  const img = await fetch(t.base + ok.body.proofPath, { headers: { authorization: `Bearer ${t.tokens.c}` } });
  assert.equal(img.status, 200);
  assert.equal((await t.call('GET', '/uploads/..%2F..%2Fetc%2Fpasswd', { token: t.tokens.c })).status, 404);
});

test('kegagalan aturan di tengah aksi membatalkan seluruh perubahan (transaksi)', async () => {
  const p0 = (await t.student.get('/api/me')).body.points;
  const r = await newOrder(t, { service: 'satuan', items: {}, useVoucher: true });
  err(r, 422);
  assert.equal((await t.student.get('/api/me')).body.points, p0, 'poin tidak boleh terpotong');
});
