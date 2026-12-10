import { build } from '../src/index.js';

export const PNG = 'data:image/png;base64,' + Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(40, 1)]).toString('base64');

export async function start(opts = {}) {
  const time = { now: new Date('2026-12-10T03:00:00Z') };
  const sys = await build({ dbFile: ':memory:', uploadDir: `/tmp/wt-up-${process.pid}-${Math.random().toString(36).slice(2)}`, bcryptCost: 4, clock: () => new Date(time.now), log: () => {}, rateLimit: { windowMs: 60_000, general: 10_000, auth: 10_000 }, ...opts });
  await new Promise((r) => sys.server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${sys.server.address().port}`;
  const call = async (method, path, { token, body, headers = {} } = {}) => {
    const res = await fetch(base + path, {
      method, headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { /* bukan JSON */ }
    return { status: res.status, body: json, text, headers: res.headers };
  };
  const login = async (id, password = 'washtrack123') => (await call('POST', '/api/auth/login', { body: { login: id, password } })).body;
  const tokens = {};
  for (const [k, e] of Object.entries({ s: 'aulia@contoh.test', c: 'kasir@contoh.test', k: 'kurir@contoh.test', o: 'pemilik@contoh.test' })) tokens[k] = (await login(e)).accessToken;
  const as = (role) => ({
    get: (p) => call('GET', p, { token: tokens[role] }),
    post: (p, body, headers) => call('POST', p, { token: tokens[role], body: body ?? {}, headers }),
    put: (p, body) => call('PUT', p, { token: tokens[role], body }),
    patch: (p, body) => call('PATCH', p, { token: tokens[role], body }),
  });
  return { sys, base, call, login, tokens, time, student: as('s'), cashier: as('c'), courier: as('k'), owner: as('o'), close: () => sys.close() };
}

export const newOrder = (t, over = {}) => t.student.post('/api/orders', { service: 'reguler', perfume: 'sakura', note: '', courierPickup: true, courierDelivery: true, ...over });
