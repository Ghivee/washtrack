/** Snapshot data yang boleh dilihat satu pengguna, berbentuk sama dengan AppData di aplikasi Flutter. */
export function createSyncService({ repos, clock }) {
  return {
    snapshot(user) {
      const staff = user.role !== 'student';
      return {
        serverTime: clock().toISOString(),
        users: (staff ? repos.users.all() : [user]).map(repos.users.toPublic),
        orders: staff ? repos.orders.all() : repos.orders.byStudent(user.id),
        machines: repos.machines.all(),
        notices: repos.notices.forUser(user.id),
        expenses: user.role === 'owner' ? repos.expenses.all() : [],
        prices: repos.settings.prices(),
        detergentLiters: repos.settings.detergent(),
      };
    },
  };
}
