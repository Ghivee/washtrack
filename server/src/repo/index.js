// Lapisan repository: satu-satunya tempat yang menulis SQL. Service tidak menyentuh database langsung.
import { DEFAULT_PRICES } from '../domain/bill.js';

export const normPhone = (v) => {
  let d = String(v).replace(/\D/g, '');
  if (d.startsWith('62')) d = `0${d.slice(2)}`;
  return d;
};
export const normEmail = (v) => String(v).trim().toLowerCase();

const userOut = (r) => r && ({
  id: r.id, role: r.role, name: r.name, phone: r.phone, email: r.email, address: r.address,
  landmark: r.landmark, campus: r.campus, points: r.points, verified: !!r.verified, online: !!r.online,
});

export function createRepos(db) {
  const q = (sql) => db.prepare(sql);

  const users = {
    insert(u) {
      q(`INSERT INTO users (id, role, name, phone, phone_norm, email, email_norm, password_hash, address, landmark, campus, points, verified, online, created_at)
         VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`).run(
        u.id, u.role, u.name, u.phone, normPhone(u.phone), u.email, normEmail(u.email), u.passwordHash,
        u.address ?? '', u.landmark ?? '', u.campus ?? '', u.points ?? 0, u.verified ? 1 : 0, 1, u.createdAt,
      );
    },
    byId: (id) => q('SELECT * FROM users WHERE id = ?').get(id) ?? null,
    byLogin(login) {
      const l = normEmail(login);
      const p = normPhone(login);
      return (
        q('SELECT * FROM users WHERE email_norm = ?').get(l) ??
        (p.length >= 9 ? q('SELECT * FROM users WHERE phone_norm = ?').get(p) : null) ?? null
      );
    },
    clash(id, email, phone) {
      return !!q('SELECT 1 FROM users WHERE id != ? AND (email_norm = ? OR phone_norm = ?)').get(id, normEmail(email), normPhone(phone));
    },
    all: () => q('SELECT * FROM users ORDER BY id').all(),
    updateProfile(id, f) {
      q('UPDATE users SET name=?, phone=?, phone_norm=?, email=?, email_norm=?, address=?, landmark=? WHERE id=?')
        .run(f.name, f.phone, normPhone(f.phone), f.email, normEmail(f.email), f.address, f.landmark, id);
    },
    setPassword: (id, hash) => q('UPDATE users SET password_hash=? WHERE id=?').run(hash, id),
    setOnline: (id, on) => q('UPDATE users SET online=? WHERE id=?').run(on ? 1 : 0, id),
    setVerified: (id) => q('UPDATE users SET verified=1 WHERE id=?').run(id),
    addPoints: (id, delta) => q('UPDATE users SET points = MAX(0, points + ?) WHERE id=?').run(delta, id),
    count: () => q('SELECT COUNT(*) AS n FROM users').get().n,
    toPublic: userOut,
  };

  const parseOrder = (r) => (r ? JSON.parse(r.data) : null);
  const orders = {
    insert: (o) => orders.save(o),
    save(o) {
      q(`INSERT INTO orders (id, student_id, stage, pay_status, cancelled, created_at, paid_at, machine_id, data)
         VALUES (?,?,?,?,?,?,?,?,?)
         ON CONFLICT(id) DO UPDATE SET student_id=excluded.student_id, stage=excluded.stage, pay_status=excluded.pay_status,
           cancelled=excluded.cancelled, paid_at=excluded.paid_at, machine_id=excluded.machine_id, data=excluded.data`)
        .run(o.id, o.studentId ?? null, o.stage, o.payStatus, o.cancelled ? 1 : 0, o.createdAt, o.paidAt ?? null, o.machineId ?? null, JSON.stringify(o));
    },
    byId: (id) => parseOrder(q('SELECT data FROM orders WHERE id = ?').get(String(id).trim().toUpperCase())),
    all: () => q('SELECT data FROM orders ORDER BY created_at DESC').all().map(parseOrder),
    byStudent: (sid) => q('SELECT data FROM orders WHERE student_id = ? ORDER BY created_at DESC').all(sid).map(parseOrder),
    maxSeq(prefix) {
      const r = q('SELECT id FROM orders WHERE id LIKE ? ORDER BY id DESC LIMIT 1').get(`${prefix}%`);
      return r ? Number(r.id.slice(prefix.length)) || 0 : 0;
    },
    onMachine: (machineId) => parseOrder(q("SELECT data FROM orders WHERE machine_id = ? AND cancelled = 0 AND stage != 'selesai'").get(machineId)),
    count: () => q('SELECT COUNT(*) AS n FROM orders').get().n,
  };

  const mach = (r) => r && ({ id: r.id, name: r.name, type: r.type, maintenance: !!r.maintenance });
  const machines = {
    insert: (m) => q('INSERT INTO machines (id, name, type, maintenance) VALUES (?,?,?,?)').run(m.id, m.name, m.type, m.maintenance ? 1 : 0),
    all: () => q('SELECT * FROM machines ORDER BY id').all().map(mach),
    byId: (id) => mach(q('SELECT * FROM machines WHERE id = ?').get(id ?? '')),
    setMaintenance: (id, v) => q('UPDATE machines SET maintenance=? WHERE id=?').run(v ? 1 : 0, id),
  };

  const notice = (r) => ({ id: r.id, userId: r.user_id, title: r.title, body: r.body, at: r.at, kind: r.kind, orderId: r.order_id, read: !!r.read });
  const notices = {
    insert: (n) => q('INSERT INTO notices (user_id, title, body, at, kind, order_id, read) VALUES (?,?,?,?,?,?,?)')
      .run(n.userId, n.title, n.body, n.at, n.kind, n.orderId ?? null, n.read ? 1 : 0),
    forUser: (uid) => q('SELECT * FROM notices WHERE user_id = ? ORDER BY at DESC, id DESC LIMIT 200').all(uid).map(notice),
    markAll: (uid) => q('UPDATE notices SET read = 1 WHERE user_id = ?').run(uid),
    mark: (id, uid) => q('UPDATE notices SET read = 1 WHERE id = ? AND user_id = ?').run(id, uid).changes,
  };

  const expenses = {
    insert: (e) => q('INSERT INTO expenses (label, amount, at) VALUES (?,?,?)').run(e.label, e.amount, e.at),
    all: () => q('SELECT label, amount, at FROM expenses ORDER BY at DESC').all(),
  };

  const settings = {
    get(key, fallback) {
      const r = q('SELECT value FROM settings WHERE key = ?').get(key);
      return r ? JSON.parse(r.value) : fallback;
    },
    set: (key, value) => q('INSERT INTO settings (key, value) VALUES (?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value').run(key, JSON.stringify(value)),
    prices: () => settings.get('prices', DEFAULT_PRICES),
    detergent: () => settings.get('detergentLiters', 12),
  };

  const tokens = {
    insert: (hash, userId, expiresAt) => q('INSERT INTO refresh_tokens (token_hash, user_id, expires_at) VALUES (?,?,?)').run(hash, userId, expiresAt),
    find: (hash) => q('SELECT * FROM refresh_tokens WHERE token_hash = ?').get(hash) ?? null,
    revoke: (hash) => q('UPDATE refresh_tokens SET revoked = 1 WHERE token_hash = ?').run(hash),
    revokeAllFor: (uid) => q('UPDATE refresh_tokens SET revoked = 1 WHERE user_id = ?').run(uid),
    purge: (nowSec) => q('DELETE FROM refresh_tokens WHERE expires_at < ?').run(nowSec),
  };

  const idempotency = {
    get: (uid, key) => q('SELECT status, body FROM idempotency WHERE user_id = ? AND key = ?').get(uid, key) ?? null,
    put: (uid, key, status, body, at) => q('INSERT OR IGNORE INTO idempotency (user_id, key, status, body, created_at) VALUES (?,?,?,?,?)').run(uid, key, status, body, at),
    purge: (before) => q('DELETE FROM idempotency WHERE created_at < ?').run(before),
  };

  return { users, orders, machines, notices, expenses, settings, tokens, idempotency };
}
