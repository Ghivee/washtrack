import { rupiah } from '../domain/order.js';
export { rupiah };

/** Membuat notifikasi dalam aplikasi untuk pengguna atau satu peran penuh. */
export function createNotifier({ repos, clock }) {
  const push = (userId, title, body, kind, orderId = null) =>
    repos.notices.insert({ userId, title, body, kind, orderId, at: clock().toISOString(), read: false });
  return {
    push,
    toStudent(order, title, body, kind) {
      if (order.studentId) push(order.studentId, title, body, kind, order.id);
    },
    toRole(role, title, body, kind, orderId) {
      for (const u of repos.users.all().filter((x) => x.role === role)) push(u.id, title, body, kind, orderId);
    },
  };
}
