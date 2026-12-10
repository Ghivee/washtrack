import { test } from 'node:test';
import assert from 'node:assert/strict';
import { start } from './helpers.js';

test('pembatasan laju: percobaan login berlebih mendapat 429', async () => {
  const t = await start({ rateLimit: { windowMs: 60_000, general: 10_000, auth: 7 } });
  const codes = [];
  // start() sudah memakai 4 login untuk menyiapkan token, sisa kuota 3
  for (let i = 0; i < 5; i++) codes.push((await t.call('POST', '/api/auth/login', { body: { login: 'aulia@contoh.test', password: 'salah' } })).status);
  assert.deepEqual(codes, [401, 401, 401, 429, 429]);
  await t.close();
});
