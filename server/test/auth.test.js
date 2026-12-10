import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import jwt from 'jsonwebtoken';
import { start } from './helpers.js';

let t;
before(async () => { t = await start(); });
after(async () => { await t.close(); });

test('login berhasil dengan email, mengembalikan access dan refresh token', async () => {
  const r = await t.call('POST', '/api/auth/login', { body: { login: 'aulia@contoh.test', password: 'washtrack123' } });
  assert.equal(r.status, 200);
  assert.equal(r.body.user.name, 'Aulia Rahma');
  assert.ok(r.body.accessToken && r.body.refreshToken);
  assert.equal(r.body.user.passwordHash, undefined, 'hash tidak boleh bocor');
});

test('login dengan nomor HP format +62 dikenali', async () => {
  const r = await t.call('POST', '/api/auth/login', { body: { login: '+62 812 3456 7890', password: 'washtrack123' } });
  assert.equal(r.status, 200);
  assert.equal(r.body.user.id, 's1');
});

test('kata sandi salah ditolak dengan pesan yang sama untuk akun tidak ada', async () => {
  const a = await t.call('POST', '/api/auth/login', { body: { login: 'aulia@contoh.test', password: 'salah' } });
  const b = await t.call('POST', '/api/auth/login', { body: { login: 'tidakada@contoh.test', password: 'salah' } });
  assert.equal(a.status, 401);
  assert.equal(b.status, 401);
  assert.equal(a.body.error.message, 'Nomor/email atau kata sandi salah.');
  assert.deepEqual(a.body, b.body);
});

test('endpoint terlindungi menolak tanpa token dan token palsu', async () => {
  assert.equal((await t.call('GET', '/api/sync')).status, 401);
  assert.equal((await t.call('GET', '/api/sync', { token: 'abc.def.ghi' })).status, 401);
  const forged = jwt.sign({ sub: 'o1', role: 'owner' }, 'rahasia-lain', { algorithm: 'HS256', issuer: 'washtrack' });
  assert.equal((await t.call('GET', '/api/sync', { token: forged })).status, 401);
});

test('token yang menyatakan peran owner tidak dipercaya; peran dibaca dari database', async () => {
  const forged = jwt.sign({ sub: 's1', role: 'owner' }, t.sys.config.jwtSecret, { algorithm: 'HS256', issuer: 'washtrack' });
  const r = await t.call('GET', '/api/reports/summary', { token: forged });
  assert.equal(r.status, 403);
});

test('access token kedaluwarsa ditolak', async () => {
  const expired = jwt.sign({ sub: 's1', role: 'student' }, t.sys.config.jwtSecret, { algorithm: 'HS256', issuer: 'washtrack', expiresIn: -10 });
  assert.equal((await t.call('GET', '/api/me', { token: expired })).status, 401);
});

test('refresh token dirotasi dan pemakaian ulang mencabut seluruh sesi', async () => {
  const first = (await t.call('POST', '/api/auth/login', { body: { login: 'kasir@contoh.test', password: 'washtrack123' } })).body;
  const second = await t.call('POST', '/api/auth/refresh', { body: { refreshToken: first.refreshToken } });
  assert.equal(second.status, 200);
  assert.notEqual(second.body.refreshToken, first.refreshToken);
  const replay = await t.call('POST', '/api/auth/refresh', { body: { refreshToken: first.refreshToken } });
  assert.equal(replay.status, 401);
  const afterTheft = await t.call('POST', '/api/auth/refresh', { body: { refreshToken: second.body.refreshToken } });
  assert.equal(afterTheft.status, 401, 'token baru ikut dicabut setelah deteksi pemakaian ulang');
});

test('logout mencabut refresh token', async () => {
  const s = (await t.call('POST', '/api/auth/login', { body: { login: 'kurir@contoh.test', password: 'washtrack123' } })).body;
  assert.equal((await t.call('POST', '/api/auth/logout', { body: { refreshToken: s.refreshToken } })).status, 204);
  assert.equal((await t.call('POST', '/api/auth/refresh', { body: { refreshToken: s.refreshToken } })).status, 401);
});

test('pendaftaran: validasi, akun baru, duplikat ditolak', async () => {
  const bad = await t.call('POST', '/api/auth/register', { body: { name: '', phone: '1', email: 'x', password: '1', address: '', landmark: '' } });
  assert.equal(bad.status, 400);
  const body = { name: 'Uji Pendaftar', phone: '0899-1234-5678', email: 'uji.pendaftar@contoh.test', password: 'rahasia123', address: 'Kos Uji', landmark: '' };
  const ok = await t.call('POST', '/api/auth/register', { body });
  assert.equal(ok.status, 201);
  assert.equal(ok.body.user.role, 'student');
  const dup = await t.call('POST', '/api/auth/register', { body });
  assert.equal(dup.status, 422);
  assert.equal(dup.body.error.message, 'Nomor atau email ini sudah terdaftar.');
});

test('atur ulang sandi: nomor dan email harus berpasangan', async () => {
  const bad = await t.call('POST', '/api/auth/reset-password', { body: { phone: '0813-1111-2222', email: 'aulia@contoh.test', newPassword: 'baru12345' } });
  assert.equal(bad.status, 422);
  assert.equal(bad.body.error.message, 'Nomor dan email tidak cocok dengan akun mana pun.');
  const ok = await t.call('POST', '/api/auth/reset-password', { body: { phone: '0813-5555-6666', email: 'pemilik@contoh.test', newPassword: 'baru12345' } });
  assert.equal(ok.status, 204);
  assert.equal((await t.call('POST', '/api/auth/login', { body: { login: 'pemilik@contoh.test', password: 'baru12345' } })).status, 200);
  assert.equal((await t.call('POST', '/api/auth/login', { body: { login: 'pemilik@contoh.test', password: 'washtrack123' } })).status, 401);
});

test('RBAC: mahasiswa tidak bisa memakai endpoint kasir, kurir, atau pemilik', async () => {
  for (const [m, p] of [['POST', '/api/orders/walk-in'], ['POST', '/api/orders/WT-X/weigh'], ['POST', '/api/orders/WT-X/pickup'], ['PUT', '/api/outlet/prices'], ['POST', '/api/outlet/expenses']]) {
    const r = await t.call(m, p, { token: t.tokens.s, body: {} });
    assert.equal(r.status, 403, `${m} ${p}`);
  }
  assert.equal((await t.call('GET', '/api/reports/summary', { token: t.tokens.c })).status, 403);
});

test('validasi input: tipe salah dan field kurang menghasilkan 400', async () => {
  const r = await t.call('POST', '/api/orders', { token: t.tokens.s, body: { service: 'terbang' } });
  assert.equal(r.status, 400);
  const j = await fetch(t.base + '/api/orders', { method: 'POST', headers: { authorization: `Bearer ${t.tokens.s}`, 'content-type': 'application/json' }, body: '{rusak' });
  assert.equal(j.status, 400);
});

test('header keamanan terpasang dan x-powered-by dimatikan', async () => {
  const r = await t.call('GET', '/api/health');
  assert.equal(r.headers.get('x-powered-by'), null);
  assert.ok(r.headers.get('content-security-policy'));
  assert.equal(r.headers.get('x-content-type-options'), 'nosniff');
});

test('endpoint tidak dikenal mengembalikan 404 JSON', async () => {
  const r = await t.call('GET', '/api/tidak-ada');
  assert.equal(r.status, 404);
  assert.equal(r.body.error.code, 'not_found');
});
