import bcrypt from 'bcryptjs';
import { calculateBill, DEFAULT_PRICES } from './domain/bill.js';
import { STAGES } from './domain/enums.js';
import { billTotal } from './domain/bill.js';

export const DEMO_PASSWORD = 'washtrack123';

function mulberry32(a) {
  return () => {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Mengisi data contoh bila database kosong: 4 akun demo, 13 mesin, riwayat 45 hari, dan beberapa pesanan aktif. */
export async function seedIfEmpty({ repos, config, clock }) {
  if (repos.users.count() > 0) return false;
  const now = clock();
  const iso = (d) => new Date(d).toISOString();
  const hash = await bcrypt.hash(DEMO_PASSWORD, config.bcryptCost);
  const base = { passwordHash: hash, createdAt: iso(now), address: '', landmark: '', campus: '' };
  const users = [
    { ...base, id: 's1', role: 'student', name: 'Aulia Rahma', phone: '0812-3456-7890', email: 'aulia@contoh.test', address: 'Kost Putri Melati, Jl. Kaliurang KM 5, Kamar 204', landmark: 'Pagar hitam depan warung Bu Siti', campus: 'UGM', points: 2450, verified: true },
    { ...base, id: 'c1', role: 'cashier', name: 'Siti Rahma', phone: '0813-1111-2222', email: 'kasir@contoh.test', campus: 'Depot Kampus Barat' },
    { ...base, id: 'k1', role: 'courier', name: 'Rizky Saputra', phone: '0813-3333-4444', email: 'kurir@contoh.test', campus: 'Area Kampus Bulaksumur' },
    { ...base, id: 'o1', role: 'owner', name: 'Hendra Wijaya', phone: '0813-5555-6666', email: 'pemilik@contoh.test', campus: 'Depot Kampus Barat' },
  ];
  users.forEach((u) => repos.users.insert(u));
  for (let i = 1; i <= 6; i++) repos.machines.insert({ id: `w${i}`, name: `Mesin Cuci #0${i}`, type: 'washer' });
  for (let i = 1; i <= 4; i++) repos.machines.insert({ id: `d${i}`, name: `Pengering #0${i}`, type: 'dryer', maintenance: i === 3 });
  for (let i = 1; i <= 3; i++) repos.machines.insert({ id: `i${i}`, name: `Meja Setrika #0${i}`, type: 'iron' });
  repos.settings.set('prices', DEFAULT_PRICES);
  repos.settings.set('detergentLiters', 12);

  const counters = {};
  const local = (d) => new Date(new Date(d).getTime() + config.tzOffsetMin * 60_000);
  const nextId = (d) => {
    const l = local(d);
    const key = `${l.getUTCFullYear()}${String(l.getUTCMonth() + 1).padStart(2, '0')}${String(l.getUTCDate()).padStart(2, '0')}`;
    counters[key] = (counters[key] ?? 0) + 1;
    return `WT-${key}-${String(counters[key]).padStart(3, '0')}`;
  };

  function add(o) {
    const o2 = {
      studentId: null, phone: '0812-0000-0000', landmark: '', service: 'reguler', kg: 4, items: {}, pay: 'belum', method: null,
      pickup: true, delivery: true, pickedUp: true, machine: null, minutesLeft: 30, note: '', perfume: 'sakura', ...o,
    };
    const created = new Date(o2.created);
    const stageIdx = STAGES.indexOf(o2.stage);
    const weighed = o2.stage !== 'dibuat';
    const elapsed = Math.min(Math.max((now - created) / 1000, 0), 86400);
    const history = STAGES.slice(0, stageIdx + 1).map((s, i) => ({
      stage: s, at: iso(created.getTime() + (stageIdx === 0 ? 0 : Math.round((elapsed * i) / (stageIdx + 1)) * 1000)),
    }));
    const order = {
      id: nextId(created), studentId: o2.studentId, customerName: o2.name, customerPhone: o2.phone, address: o2.address,
      landmark: o2.landmark, service: o2.service, createdAt: iso(created), items: o2.items,
      weightKg: weighed && o2.service !== 'satuan' ? o2.kg : null, perfume: o2.perfume, note: o2.note,
      courierPickup: o2.pickup, courierDelivery: o2.delivery, useVoucher: false, stage: o2.stage,
      pickedUp: o2.pickup && (o2.pickedUp || weighed), cancelled: false, payStatus: o2.pay, payMethod: o2.method,
      proofPath: null, rejectReason: null, paidAt: o2.pay === 'lunas' ? history.at(-1).at : null,
      bill: weighed ? calculateBill({ prices: DEFAULT_PRICES, service: o2.service, weightKg: o2.kg, items: o2.items, perfume: o2.perfume, studentDiscount: o2.studentId === 's1', useVoucher: false }) : null,
      machineId: o2.machine, machineEndsAt: o2.machine ? iso(now.getTime() + o2.minutesLeft * 60_000) : null,
      deliveryPhotoPath: null, deliveryIssue: null, history,
    };
    repos.orders.insert(order);
    return order;
  }

  const rnd = mulberry32(7);
  const people = [
    ['Nadia Putri', 'Kost Putri Melati #204'], ['Dimas Arya', 'Kost Putra Gardenia #12'], ['Anisa Maharani', 'Kost Bougenville #A-03'],
    ['Budi Santoso', 'Asrama Mahasiswa Blok C-108'], ['Kevin Sanjaya', 'Wisma Kartika No. 12, Pogung'], ['Maya Safitri', 'Kost Putri Sakura #305'],
  ];
  const day0 = local(now);
  for (let day = 45; day >= 1; day--) {
    const count = 3 + Math.floor(rnd() * 4);
    for (let i = 0; i < count; i++) {
      const p = people[Math.floor(rnd() * people.length)];
      const created = Date.UTC(day0.getUTCFullYear(), day0.getUTCMonth(), day0.getUTCDate() - day, 8 + i, Math.floor(rnd() * 60)) - config.tzOffsetMin * 60_000;
      add({ name: p[0], address: p[1], created, stage: 'selesai', service: Math.floor(rnd() * 4) === 0 ? 'express' : 'reguler', kg: 2 + Math.floor(rnd() * 11) / 2, pay: 'lunas', method: ['qris', 'transfer', 'tunai'][Math.floor(rnd() * 3)] });
    }
  }
  const ago = (min) => now.getTime() - min * 60_000;
  const au = { name: 'Aulia Rahma', studentId: 's1', phone: '0812-3456-7890', address: users[0].address };
  add({ ...au, created: ago(8 * 1440), stage: 'selesai', kg: 3.5, pay: 'lunas', method: 'qris' });
  const active = add({ ...au, landmark: users[0].landmark, created: ago(300), stage: 'pencucian', kg: 4.5, machine: 'w4', minutesLeft: 24, note: 'Deterjen hypoallergenic ya.' });
  add({ name: 'Nadia Putri', address: 'Kost Putri Melati #204', created: ago(360), stage: 'pencucian', kg: 4.5, pay: 'lunas', method: 'qris', machine: 'w1', minutesLeft: 12 });
  add({ name: 'Anisa Maharani', address: 'Kost Bougenville #A-03', phone: '0812-4421-8890', created: ago(1200), stage: 'setrika', kg: 5.2, pay: 'menunggu', method: 'transfer', machine: 'i2', perfume: 'lavender' });
  add({ name: 'Budi Santoso', address: 'Asrama Mahasiswa Blok C-108', created: ago(1560), stage: 'siap', kg: 6, pay: 'lunas', method: 'tunai', pickup: false, delivery: false });
  add({ name: 'Kevin Sanjaya', address: 'Wisma Kartika No. 12, Pogung Dalangan', landmark: 'Depan Warung Madura, kamar B-05 lantai bawah.', created: ago(1680), stage: 'siap', kg: 3.8, method: 'cod' });
  add({ name: 'Dimas Arya', address: 'Kost Putra Gardenia #12', landmark: 'Gerbang hitam seberang warung sate, samping masjid.', created: ago(120), stage: 'dibuat', note: 'Kemeja kotak-kotak disetrika licin, besok sidang.' });
  add({ name: 'Nabila Putri', address: 'Kost Griya Melati, Kamar 204', landmark: 'Pagar hitam samping warkop, masuk gang 20 m lalu belok kanan.', created: ago(10), stage: 'dibuat', service: 'express', pickedUp: false, note: 'Tolong jemput sebelum jam 15.00.' });
  add({ name: 'Arya Pratama', address: 'Wisma Kusuma Putra, Kamar A-03', landmark: 'Belakang warung sate Pogung Baru, gerbang kayu cokelat.', created: ago(60), stage: 'dibuat', pickedUp: false });

  const rp = (n) => `Rp${String(n).replace(/\B(?=(\d{3})+(?!\d))/g, '.')}`;
  repos.notices.insert({ userId: 's1', title: `Tagihan terbit: ${rp(billTotal(active.bill))}`, body: `4,5 kg untuk ${active.id}.`, at: iso(ago(180)), kind: 'bill', orderId: active.id, read: false });
  repos.notices.insert({ userId: 's1', title: 'Status: Pencucian', body: `${active.id} sedang dicuci di Mesin Cuci #04.`, at: iso(ago(20)), kind: 'status', orderId: active.id, read: false });
  repos.expenses.insert({ label: 'Deterjen dan pewangi', amount: 850000, at: iso(ago(12 * 1440)) });
  repos.expenses.insert({ label: 'Listrik dan air', amount: 1200000, at: iso(ago(6 * 1440)) });
  repos.expenses.insert({ label: 'Gas pengering', amount: 420000, at: iso(ago(1440)) });
  return true;
}
