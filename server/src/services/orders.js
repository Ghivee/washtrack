import { badRequest, notFound, forbidden, require_ as must } from '../domain/errors.js';
import { calculateBill, validItems } from '../domain/bill.js';
import { DETERGENT_PER_KG, MACHINE_FOR_STAGE, MACHINE_LABEL, STAGES, STAGE_LABEL, VOUCHER_POINTS } from '../domain/enums.js';
import { canCancel, isActive, needsDelivery, needsPickup, needsWeighing, quantityLabel, rupiah, total } from '../domain/order.js';
import { normPhone } from '../repo/index.js';
import { announce } from '../events.js';

const pad = (n, w = 2) => String(n).padStart(w, '0');

/** Seluruh aturan bisnis alur pesanan. Setara dengan kelas Store pada aplikasi Flutter, dijalankan di server sebagai sumber kebenaran. */
export function createOrderService({ repos, notifier, uploads, clock, config }) {
  const now = () => clock().toISOString();

  function nextId() {
    const local = new Date(clock().getTime() + config.tzOffsetMin * 60_000);
    const prefix = `WT-${local.getUTCFullYear()}${pad(local.getUTCMonth() + 1)}${pad(local.getUTCDate())}-`;
    return `${prefix}${pad(repos.orders.maxSeq(prefix) + 1, 3)}`;
  }

  function load(id) {
    const o = repos.orders.byId(id);
    if (!o) throw notFound('Pesanan tidak ditemukan.');
    return o;
  }

  /** Mahasiswa hanya boleh menyentuh pesanannya sendiri. */
  function loadOwned(user, id) {
    const o = load(id);
    if (user.role === 'student' && o.studentId !== user.id) throw forbidden('Ini bukan pesananmu.');
    return o;
  }

  const enter = (o, stage) => {
    o.stage = stage;
    o.history.push({ stage, at: now() });
  };

  function estimate(o, weightKg) {
    const student = o.studentId ? repos.users.byId(o.studentId) : null;
    return calculateBill({
      prices: repos.settings.prices(), service: o.service, weightKg, items: o.items, perfume: o.perfume,
      studentDiscount: !!student?.verified, useVoucher: o.useVoucher,
    });
  }

  function applyWeight(o, weightKg) {
    if (o.service === 'satuan') {
      must(Object.values(o.items).some((v) => v > 0), 'Belum ada barang satuan.');
    } else {
      must(typeof weightKg === 'number' && weightKg >= 0.5 && weightKg <= 50, 'Berat harus 0,5 sampai 50 kg.');
      o.weightKg = weightKg;
    }
    o.bill = estimate(o, weightKg);
    enter(o, 'diterima');
    notifier.toStudent(o, `Tagihan terbit: ${rupiah(total(o))}`, `${quantityLabel(o)} untuk ${o.id}. Bayar lewat halaman pesanan.`, 'bill');
  }

  function markPaid(o, method) {
    o.payMethod = method;
    o.payStatus = 'lunas';
    o.rejectReason = null;
    o.paidAt = now();
    notifier.toStudent(o, 'Pembayaran diterima', `${rupiah(total(o))} untuk ${o.id} sudah lunas.`, 'bill');
  }

  function complete(o) {
    o.machineId = null;
    o.machineEndsAt = null;
    enter(o, 'selesai');
    if (o.studentId) repos.users.addPoints(o.studentId, Math.floor(total(o) / 100));
    notifier.toStudent(o, 'Pesanan selesai', `${o.id} sudah diterima. Nota digital tersedia.`, 'done');
  }

  const save = (o) => {
    repos.orders.save(o);
    announce(o.studentId);
    return o;
  };

  return {
    get: loadOwned,
    list(user, { stage, q } = {}) {
      let rows = user.role === 'student' ? repos.orders.byStudent(user.id) : repos.orders.all();
      if (stage) rows = rows.filter((o) => o.stage === stage);
      if (q) {
        const needle = q.toLowerCase();
        rows = rows.filter((o) => o.id.toLowerCase().includes(needle) || o.customerName.toLowerCase().includes(needle) || normPhone(o.customerPhone).includes(normPhone(needle) || '\0'));
      }
      return rows;
    },

    create(user, f) {
      const items = validItems(f.items);
      must(!(f.service === 'satuan' && !Object.keys(items).length), 'Pilih minimal satu barang satuan.');
      must(!((f.courierPickup || f.courierDelivery) && !user.address.trim()), 'Lengkapi alamat kos di profil dulu.');
      if (f.useVoucher) {
        must(user.points >= VOUCHER_POINTS, 'Poin belum cukup untuk voucher.');
        repos.users.addPoints(user.id, -VOUCHER_POINTS);
      }
      const o = {
        id: nextId(), studentId: user.id, customerName: user.name, customerPhone: user.phone,
        address: user.address, landmark: user.landmark, service: f.service, createdAt: now(),
        items: f.service === 'satuan' ? items : {}, weightKg: null, perfume: f.perfume, note: f.note.trim(),
        courierPickup: f.courierPickup, courierDelivery: f.courierDelivery, useVoucher: !!f.useVoucher,
        stage: 'dibuat', pickedUp: false, cancelled: false, payStatus: 'belum', payMethod: null, proofPath: null,
        rejectReason: null, paidAt: null, bill: null, machineId: null, machineEndsAt: null,
        deliveryPhotoPath: null, deliveryIssue: null, history: [{ stage: 'dibuat', at: now() }],
      };
      repos.orders.insert(o);
      notifier.toRole(f.courierPickup ? 'courier' : 'cashier', f.courierPickup ? 'Jemputan baru' : 'Pesanan antar sendiri', `${o.customerName}, ${o.id}`, 'courier', o.id);
      announce(user.id);
      return o;
    },

    createWalkIn(f) {
      must(f.name.trim() && normPhone(f.phone).length >= 9, 'Isi nama dan nomor HP yang valid.');
      must(!(f.courierDelivery && !f.address.trim()), 'Alamat wajib untuk pengantaran kurir.');
      const account = repos.users.byLogin(f.phone);
      const items = validItems(f.items);
      const o = {
        id: nextId(), studentId: account?.role === 'student' ? account.id : null, customerName: f.name.trim(),
        customerPhone: f.phone.trim(), address: f.address.trim(), landmark: '', service: f.service, createdAt: now(),
        items: f.service === 'satuan' ? items : {}, weightKg: null, perfume: f.perfume, note: f.note.trim(),
        courierPickup: false, courierDelivery: f.courierDelivery, useVoucher: false, stage: 'dibuat', pickedUp: false,
        cancelled: false, payStatus: 'belum', payMethod: null, proofPath: null, rejectReason: null, paidAt: null,
        bill: null, machineId: null, machineEndsAt: null, deliveryPhotoPath: null, deliveryIssue: null,
        history: [{ stage: 'dibuat', at: now() }],
      };
      applyWeight(o, f.weightKg);
      repos.orders.insert(o);
      announce(o.studentId);
      return o;
    },

    confirmPickup(id) {
      const o = load(id);
      must(needsPickup(o), 'Pesanan ini tidak menunggu jemputan.');
      o.pickedUp = true;
      notifier.toStudent(o, 'Cucian sudah dijemput', `Kurir membawa ${o.id} ke outlet untuk ditimbang.`, 'courier');
      notifier.toRole('cashier', 'Perlu ditimbang', `${o.customerName}, ${o.id}`, 'status', o.id);
      return save(o);
    },

    weigh(id, weightKg) {
      const o = load(id);
      must(needsWeighing(o), 'Pesanan ini tidak menunggu timbangan.');
      applyWeight(o, weightKg);
      return save(o);
    },

    advance(id, { machineId, minutes = 45 }) {
      const o = load(id);
      must(isActive(o) && STAGES.indexOf(o.stage) >= STAGES.indexOf('diterima') && o.stage !== 'siap', 'Tahap pesanan ini tidak bisa dimajukan dari sini.');
      const next = STAGES[STAGES.indexOf(o.stage) + 1];
      const needed = MACHINE_FOR_STAGE[next];
      if (needed) {
        const m = repos.machines.byId(machineId);
        must(m && m.type === needed && !m.maintenance && !repos.orders.onMachine(m.id), `Pilih ${MACHINE_LABEL[needed].toLowerCase()} yang sedang kosong.`);
        o.machineId = m.id;
        o.machineEndsAt = new Date(clock().getTime() + minutes * 60_000).toISOString();
      } else {
        o.machineId = null;
        o.machineEndsAt = null;
      }
      if (next === 'pencucian' && o.weightKg != null) {
        repos.settings.set('detergentLiters', Math.max(0, repos.settings.detergent() - o.weightKg * DETERGENT_PER_KG));
      }
      enter(o, next);
      notifier.toStudent(o, `Status: ${STAGE_LABEL[next]}`, next === 'siap' ? `${o.id} selesai dikemas.` : `${o.id} sekarang di tahap ${STAGE_LABEL[next].toLowerCase()}.`, 'status');
      if (next === 'siap' && o.courierDelivery) notifier.toRole('courier', 'Siap diantar', `${o.customerName}, ${o.id}`, 'courier', o.id);
      return save(o);
    },

    handOver(id) {
      const o = load(id);
      must(isActive(o) && o.stage === 'siap' && !o.courierDelivery, 'Pesanan ini tidak menunggu diambil.');
      must(o.payStatus === 'lunas', 'Tagihan belum lunas.');
      complete(o);
      return save(o);
    },

    confirmDelivery(id, { photo, cashReceived }) {
      const o = load(id);
      must(needsDelivery(o), 'Pesanan ini tidak menunggu pengantaran.');
      must(!!photo, 'Ambil foto bukti serah terima dulu.');
      must(o.payStatus !== 'menunggu', 'Bukti transfer masih diperiksa kasir.');
      if (o.payStatus !== 'lunas') {
        must(!!cashReceived, 'Terima pembayaran tunai sebelum menyerahkan.');
        markPaid(o, 'cod');
      }
      o.deliveryPhotoPath = uploads.saveBase64(photo);
      o.deliveryIssue = null;
      complete(o);
      return save(o);
    },

    reportDeliveryIssue(id, issue) {
      must(issue.trim().length > 0, 'Tuliskan kendalanya.');
      const o = load(id);
      o.deliveryIssue = issue.trim();
      notifier.toStudent(o, 'Pengantaran terkendala', issue.trim(), 'courier');
      notifier.toRole('cashier', `Kendala antar ${o.id}`, issue.trim(), 'courier', o.id);
      return save(o);
    },

    cancel(user, id) {
      const o = loadOwned(user, id);
      must(canCancel(o), 'Pesanan sudah diproses, tidak bisa dibatalkan.');
      o.cancelled = true;
      if (o.useVoucher && o.studentId) repos.users.addPoints(o.studentId, VOUCHER_POINTS);
      return save(o);
    },

    submitProof(user, id, { method, photo }) {
      const o = loadOwned(user, id);
      must(!!o.bill && !o.cancelled, 'Tagihan belum terbit.');
      must(o.payStatus !== 'lunas', 'Tagihan sudah lunas.');
      must(!!photo, 'Pilih foto bukti pembayaran dulu.');
      o.payMethod = method;
      o.proofPath = uploads.saveBase64(photo);
      o.rejectReason = null;
      o.payStatus = 'menunggu';
      notifier.toRole('cashier', 'Bukti bayar baru', `${o.customerName}, ${rupiah(total(o))}`, 'bill', o.id);
      return save(o);
    },

    chooseCod(user, id) {
      const o = loadOwned(user, id);
      must(o.courierDelivery, 'Bayar saat diantar hanya untuk antar kurir.');
      must(o.payStatus === 'belum' || o.payStatus === 'ditolak', 'Status pembayaran tidak bisa diubah.');
      o.payMethod = 'cod';
      o.payStatus = 'belum';
      o.rejectReason = null;
      return save(o);
    },

    approvePayment(id) {
      const o = load(id);
      must(o.payStatus === 'menunggu', 'Tidak ada bukti yang menunggu.');
      markPaid(o, o.payMethod ?? 'transfer');
      return save(o);
    },

    rejectPayment(id, reason) {
      const o = load(id);
      must(o.payStatus === 'menunggu', 'Tidak ada bukti yang menunggu.');
      must(reason.trim().length > 0, 'Tuliskan alasan penolakan.');
      o.payStatus = 'ditolak';
      o.rejectReason = reason.trim();
      notifier.toStudent(o, 'Bukti bayar ditolak', reason.trim(), 'bill');
      return save(o);
    },

    receiveCash(id) {
      const o = load(id);
      must(!!o.bill && !o.cancelled, 'Tagihan belum terbit.');
      must(o.payStatus !== 'lunas', 'Tagihan sudah lunas.');
      markPaid(o, 'tunai');
      return save(o);
    },

    estimate,
    badRequest,
  };
}
