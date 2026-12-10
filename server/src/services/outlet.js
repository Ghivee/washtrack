import { require_ as must, notFound } from '../domain/errors.js';
import { announce } from '../events.js';

/** Operasional outlet: mesin, stok deterjen, pengeluaran, tarif, verifikasi KTM, notifikasi. */
export function createOutletService({ repos, notifier, clock }) {
  return {
    toggleMaintenance(machineId) {
      const m = repos.machines.byId(machineId);
      if (!m) throw notFound('Mesin tidak ditemukan.');
      must(!repos.orders.onMachine(m.id), 'Mesin sedang dipakai.');
      repos.machines.setMaintenance(m.id, !m.maintenance);
      announce(null);
      return repos.machines.byId(m.id);
    },
    addDetergent(liters) {
      must(liters >= 1 && liters <= 500, 'Isi 1 sampai 500 liter.');
      repos.settings.set('detergentLiters', repos.settings.detergent() + liters);
      announce(null);
      return repos.settings.detergent();
    },
    addExpense(label, amount) {
      must(label.trim().length > 0 && amount > 0, 'Isi keterangan dan nominal.');
      repos.expenses.insert({ label: label.trim(), amount, at: clock().toISOString() });
      announce(null);
    },
    savePrices(p) {
      must(p.regulerPerKg > 0 && p.expressPerKg > 0 && p.studentDiscountPct >= 0 && p.studentDiscountPct <= 100, 'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.');
      repos.settings.set('prices', p);
      announce(null);
      return p;
    },
    verifyStudent(userId) {
      const u = repos.users.byId(userId);
      if (!u || u.role !== 'student') throw notFound('Mahasiswa tidak ditemukan.');
      repos.users.setVerified(u.id);
      notifier.push(u.id, 'KTM terverifikasi', `Diskon mahasiswa ${repos.settings.prices().studentDiscountPct}% aktif untuk akunmu.`, 'status');
      announce(u.id);
    },
    markAllRead(user) {
      repos.notices.markAll(user.id);
      announce(user.id);
    },
    markRead(user, id) {
      if (!repos.notices.mark(id, user.id)) throw notFound('Notifikasi tidak ditemukan.');
      announce(user.id);
    },
  };
}
