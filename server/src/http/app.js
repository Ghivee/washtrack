import path from 'node:path';
import { fileURLToPath } from 'node:url';
import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import rateLimit from 'express-rate-limit';
import { transaction } from '../db.js';
import { badRequest } from '../domain/errors.js';
import { allow, authenticate, errorHandler, idempotency, notFoundHandler, schemas as S, validate } from './middleware.js';

const here = path.dirname(fileURLToPath(import.meta.url));

export function createApp({ db, repos, services, auth, uploads, config, clock, log = console.error }) {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 1);
  app.use(helmet({
    contentSecurityPolicy: {
      useDefaults: true,
      directives: { 'img-src': ["'self'", 'data:', 'blob:'], 'connect-src': ["'self'", 'ws:', 'wss:'], 'script-src': ["'self'"], 'style-src': ["'self'", "'unsafe-inline'"] },
    },
    crossOriginEmbedderPolicy: false,
  }));
  app.use(cors({
    origin: config.corsOrigins.includes('*') ? true : config.corsOrigins,
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'], allowedHeaders: ['Content-Type', 'Authorization', 'Idempotency-Key'],
    exposedHeaders: ['Idempotent-Replay'], maxAge: 600,
  }));
  app.use(express.json({ limit: '4mb' }));
  app.use('/api', rateLimit({ windowMs: config.rateLimit.windowMs, limit: config.rateLimit.general, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: { code: 'rate_limit', message: 'Terlalu banyak permintaan, coba lagi sebentar.' } } }));
  const authLimiter = rateLimit({ windowMs: config.rateLimit.windowMs, limit: config.rateLimit.auth, standardHeaders: 'draft-7', legacyHeaders: false, message: { error: { code: 'rate_limit', message: 'Terlalu banyak percobaan masuk, coba lagi sebentar.' } } });

  const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res)).catch(next);
  /** Aksi tulis dijalankan dalam transaksi database: semua perubahan atau tidak sama sekali. */
  const tx = (fn) => wrap((req, res) => transaction(db, () => fn(req, res)));
  const txAsync = (fn) => wrap(async (req, res) => { const r = await fn(req, res); return r; });
  const needAuth = authenticate(auth);
  const idem = idempotency(repos, clock);
  const secured = [needAuth, idem];

  const { orders, outlet, reports, sync } = services;
  const r = express.Router();

  r.get('/health', (_q, res) => res.json({ status: 'ok', time: clock().toISOString(), version: '3.0.0', users: repos.users.count(), orders: repos.orders.count() }));

  // ---- Autentikasi
  r.post('/auth/login', authLimiter, validate(S.login), txAsync(async (req, res) => res.json(await auth.login(req.body.login, req.body.password))));
  r.post('/auth/register', authLimiter, validate(S.register), txAsync(async (req, res) => res.status(201).json(await auth.register(req.body))));
  r.post('/auth/refresh', authLimiter, validate(S.refresh), wrap((req, res) => res.json(auth.refresh(req.body.refreshToken)))); // tanpa transaksi: pencabutan sesi saat deteksi pencurian harus tetap tersimpan walau permintaan ditolak
  r.post('/auth/logout', validate(S.refresh.partial()), wrap((req, res) => { auth.logout(req.body.refreshToken); res.status(204).end(); }));
  r.post('/auth/reset-password', authLimiter, validate(S.reset), txAsync(async (req, res) => { await auth.resetPassword(req.body); res.status(204).end(); }));

  // ---- Profil
  r.get('/me', needAuth, (req, res) => res.json(repos.users.toPublic(req.user)));
  r.patch('/me', ...secured, validate(S.profile), tx((req, res) => res.json(auth.updateProfile(req.user, req.body))));
  r.put('/me/online', ...secured, allow('courier'), validate(S.online), tx((req, res) => { auth.setOnline(req.user, req.body.online); res.status(204).end(); }));

  // ---- Sinkronisasi
  r.get('/sync', needAuth, (req, res) => res.json(sync.snapshot(req.user)));

  // ---- Pesanan
  r.get('/orders', needAuth, validate(S.orderQuery, 'query'), (req, res) => res.json(orders.list(req.user, req.query)));
  r.post('/orders', ...secured, allow('student'), validate(S.order), tx((req, res) => res.status(201).json(orders.create(req.user, req.body))));
  r.post('/orders/walk-in', ...secured, allow('cashier'), validate(S.walkIn), tx((req, res) => res.status(201).json(orders.createWalkIn(req.body))));
  r.get('/orders/:id', needAuth, (req, res) => res.json(orders.get(req.user, req.params.id)));
  r.post('/orders/:id/pickup', ...secured, allow('courier'), tx((req, res) => res.json(orders.confirmPickup(req.params.id))));
  r.post('/orders/:id/weigh', ...secured, allow('cashier'), validate(S.weigh), tx((req, res) => res.json(orders.weigh(req.params.id, req.body.weightKg))));
  r.post('/orders/:id/advance', ...secured, allow('cashier'), validate(S.advance), tx((req, res) => res.json(orders.advance(req.params.id, req.body))));
  r.post('/orders/:id/handover', ...secured, allow('cashier'), tx((req, res) => res.json(orders.handOver(req.params.id))));
  r.post('/orders/:id/delivery', ...secured, allow('courier'), validate(S.delivery), tx((req, res) => res.json(orders.confirmDelivery(req.params.id, req.body))));
  r.post('/orders/:id/delivery-issue', ...secured, allow('courier'), validate(S.issue), tx((req, res) => res.json(orders.reportDeliveryIssue(req.params.id, req.body.issue))));
  r.post('/orders/:id/cancel', ...secured, allow('student'), tx((req, res) => res.json(orders.cancel(req.user, req.params.id))));
  r.post('/orders/:id/proof', ...secured, allow('student'), validate(S.proof), tx((req, res) => res.json(orders.submitProof(req.user, req.params.id, req.body))));
  r.post('/orders/:id/cod', ...secured, allow('student'), tx((req, res) => res.json(orders.chooseCod(req.user, req.params.id))));
  r.post('/orders/:id/payment/approve', ...secured, allow('cashier'), tx((req, res) => res.json(orders.approvePayment(req.params.id))));
  r.post('/orders/:id/payment/reject', ...secured, allow('cashier'), validate(S.reject), tx((req, res) => res.json(orders.rejectPayment(req.params.id, req.body.reason))));
  r.post('/orders/:id/payment/cash', ...secured, allow('cashier'), tx((req, res) => res.json(orders.receiveCash(req.params.id))));

  // ---- Outlet
  r.post('/users/:id/verify', ...secured, allow('cashier'), tx((req, res) => { outlet.verifyStudent(req.params.id); res.status(204).end(); }));
  r.post('/machines/:id/maintenance', ...secured, allow('cashier', 'owner'), tx((req, res) => res.json(outlet.toggleMaintenance(req.params.id))));
  r.post('/outlet/detergent', ...secured, allow('cashier', 'owner'), validate(S.detergent), tx((req, res) => res.json({ detergentLiters: outlet.addDetergent(req.body.liters) })));
  r.post('/outlet/expenses', ...secured, allow('owner'), validate(S.expense), tx((req, res) => { outlet.addExpense(req.body.label, req.body.amount); res.status(201).json({ ok: true }); }));
  r.put('/outlet/prices', ...secured, allow('owner'), validate(S.prices), tx((req, res) => res.json(outlet.savePrices(req.body))));

  // ---- Notifikasi
  r.post('/notices/read-all', ...secured, tx((req, res) => { outlet.markAllRead(req.user); res.status(204).end(); }));
  r.post('/notices/:id/read', ...secured, tx((req, res) => { outlet.markRead(req.user, Number(req.params.id)); res.status(204).end(); }));

  // ---- Laporan (pemilik)
  r.get('/reports/summary', needAuth, allow('owner'), validate(S.reportQuery, 'query'), (req, res) => res.json(reports.summary(req.query.period, req.query.offset)));
  r.get('/reports/trend', needAuth, allow('owner'), validate(S.trendQuery, 'query'), (req, res) => res.json(reports.trend(req.query.days)));
  r.get('/reports/export.csv', needAuth, allow('owner'), validate(S.reportQuery, 'query'), (req, res) => res.type('text/csv').attachment('laporan-washtrack.csv').send(reports.csv(req.query.period, req.query.offset)));

  r.get('/openapi.yaml', (_q, res) => res.sendFile(path.resolve(here, '../../openapi.yaml')));
  app.use('/api', r);

  // Foto bukti hanya untuk pengguna yang masuk.
  app.get('/uploads/:name', needAuth, wrap((req, res) => res.sendFile(path.resolve(uploads.resolve(req.params.name)))));

  // Klien web statis
  const webDir = path.resolve(here, config.webDir ?? '../../../web');
  app.use(express.static(webDir, { maxAge: config.isProd ? '1h' : 0, extensions: ['html'] }));
  app.use('/api', notFoundHandler);
  app.get(/^\/(?!api|uploads|ws).*/, (_q, res) => res.sendFile(path.join(webDir, 'index.html')));
  app.use(errorHandler(log));
  app.badRequest = badRequest;
  return app;
}
