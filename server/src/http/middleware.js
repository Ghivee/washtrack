import { z } from 'zod';
import { AppError, badRequest, forbidden, unauthorized } from '../domain/errors.js';

/** Memastikan header Authorization: Bearer <JWT akses> valid dan memuat user ke req.user. */
export const authenticate = (auth) => (req, _res, next) => {
  const h = req.headers.authorization ?? '';
  if (!h.startsWith('Bearer ')) return next(unauthorized('Perlu masuk terlebih dahulu.'));
  try {
    req.user = auth.verifyAccess(h.slice(7));
    next();
  } catch (e) {
    next(e);
  }
};

/** Kontrol akses berbasis peran (RBAC). */
export const allow = (...roles) => (req, _res, next) =>
  roles.includes(req.user.role) ? next() : next(forbidden());

/** Validasi body, query, atau params dengan skema zod; hasil bersih menggantikan nilai asli. */
export const validate = (schema, where = 'body') => (req, _res, next) => {
  const r = schema.safeParse(req[where]);
  if (!r.success) {
    const first = r.error.issues[0];
    return next(badRequest(`${first.path.join('.') || 'data'}: ${first.message}`));
  }
  Object.defineProperty(req, where, { value: r.data, writable: true, configurable: true });
  next();
};

/**
 * Idempotensi: klien (terutama antrean offline di aplikasi seluler) mengirim header Idempotency-Key.
 * Permintaan yang diulang dengan kunci sama mengembalikan respons pertama tanpa menjalankan aksi dua kali.
 */
export const idempotency = (repos, clock) => (req, res, next) => {
  const key = req.get('Idempotency-Key');
  if (!key || req.method === 'GET' || !req.user) return next();
  if (key.length > 100) return next(badRequest('Idempotency-Key terlalu panjang.'));
  const hit = repos.idempotency.get(req.user.id, key);
  if (hit) {
    res.set('Idempotent-Replay', 'true');
    return res.status(hit.status).type('json').send(hit.body);
  }
  const json = res.json.bind(res);
  res.json = (body) => {
    const text = JSON.stringify(body);
    repos.idempotency.put(req.user.id, key, res.statusCode, text, clock().getTime());
    return res.type('json').send(text);
  };
  next();
};

export const notFoundHandler = (_req, _res, next) => next(new AppError(404, 'Endpoint tidak ditemukan.', 'not_found'));

// eslint-disable-next-line no-unused-vars
export const errorHandler = (log) => (err, _req, res, _next) => {
  if (err instanceof AppError) return res.status(err.status).json({ error: { code: err.code, message: err.message } });
  if (err?.type === 'entity.too.large') return res.status(413).json({ error: { code: 'too_large', message: 'Data terlalu besar.' } });
  if (err instanceof SyntaxError && 'body' in err) return res.status(400).json({ error: { code: 'validation', message: 'JSON tidak valid.' } });
  log(err);
  res.status(500).json({ error: { code: 'internal', message: 'Terjadi kesalahan di server.' } });
};

export const schemas = {
  login: z.object({ login: z.string().min(3).max(120), password: z.string().min(1).max(200) }),
  register: z.object({
    name: z.string().trim().min(2).max(80), phone: z.string().trim().min(9).max(20),
    email: z.email().max(120), password: z.string().min(6).max(200),
    address: z.string().trim().max(250), landmark: z.string().trim().max(250),
  }),
  refresh: z.object({ refreshToken: z.string().min(20).max(200) }),
  reset: z.object({ phone: z.string().min(9).max(20), email: z.email(), newPassword: z.string().min(6).max(200) }),
  profile: z.object({
    name: z.string().trim().min(2).max(80), phone: z.string().trim().min(9).max(20), email: z.email().max(120),
    address: z.string().max(250).optional(), landmark: z.string().max(250).optional(),
  }),
  online: z.object({ online: z.boolean() }),
  order: z.object({
    service: z.enum(['reguler', 'express', 'satuan']), perfume: z.enum(['sakura', 'lavender', 'ocean']).default('sakura'),
    note: z.string().max(300).default(''), courierPickup: z.boolean(), courierDelivery: z.boolean(),
    items: z.record(z.string(), z.number().int().min(0).max(50)).default({}), useVoucher: z.boolean().default(false),
  }),
  walkIn: z.object({
    name: z.string().max(80), phone: z.string().max(20), address: z.string().max(250).default(''),
    service: z.enum(['reguler', 'express', 'satuan']), perfume: z.enum(['sakura', 'lavender', 'ocean']).default('sakura'),
    note: z.string().max(300).default(''), weightKg: z.number().min(0).max(1000).default(0),
    courierDelivery: z.boolean().default(false), items: z.record(z.string(), z.number().int().min(0).max(50)).default({}),
  }),
  weigh: z.object({ weightKg: z.number() }),
  advance: z.object({ machineId: z.string().max(10).optional(), minutes: z.number().int().min(5).max(240).default(45) }),
  delivery: z.object({ photo: z.string().max(3_000_000).optional(), cashReceived: z.boolean().default(false) }),
  issue: z.object({ issue: z.string().max(300) }),
  proof: z.object({ method: z.enum(['qris', 'transfer']), photo: z.string().max(3_000_000).optional() }),
  reject: z.object({ reason: z.string().max(300) }),
  detergent: z.object({ liters: z.number() }),
  expense: z.object({ label: z.string().max(100), amount: z.number().int() }),
  prices: z.object({
    regulerPerKg: z.number().int(), expressPerKg: z.number().int(), studentDiscountPct: z.number().int(),
    premiumPerfume: z.number().int().min(0),
    units: z.object({ bedcover: z.number().int().min(0), selimut: z.number().int().min(0), jaket: z.number().int().min(0), sepatu: z.number().int().min(0) }),
    bankName: z.string().max(40), bankAccount: z.string().max(40), bankHolder: z.string().max(80),
  }),
  orderQuery: z.object({ stage: z.string().optional(), q: z.string().max(60).optional() }),
  reportQuery: z.object({ period: z.enum(['day', 'week', 'month']).default('week'), offset: z.coerce.number().int().min(0).max(24).default(0) }),
  trendQuery: z.object({ days: z.coerce.number().int().min(1).max(90).default(7) }),
};
