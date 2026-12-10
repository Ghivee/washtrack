import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { WebSocket } from 'ws';
import { start, newOrder } from './helpers.js';

let t;
before(async () => { t = await start(); });
after(async () => { await t.close(); });

const connect = (token) => new Promise((resolve, reject) => {
  const ws = new WebSocket(`${t.base.replace('http', 'ws')}/ws?token=${token}`);
  const inbox = [];
  ws.on('message', (m) => inbox.push(JSON.parse(String(m))));
  ws.on('open', () => resolve({ ws, inbox }));
  ws.on('error', reject);
});
const until = async (fn, ms = 1500) => { const end = Date.now() + ms; while (Date.now() < end) { if (fn()) return true; await new Promise((r) => setTimeout(r, 10)); } return false; };

test('WebSocket: token valid menerima ready dan kabar perubahan real-time', async () => {
  const cashier = await connect(t.tokens.c);
  assert.ok(await until(() => cashier.inbox.some((m) => m.type === 'ready')));
  await newOrder(t);
  assert.ok(await until(() => cashier.inbox.some((m) => m.type === 'changed')), 'kasir menerima kabar pesanan baru');
  cashier.ws.close();
});

test('WebSocket: token palsu ditutup dengan kode 4401', async () => {
  const code = await new Promise((resolve) => {
    const ws = new WebSocket(`${t.base.replace('http', 'ws')}/ws?token=palsu`);
    ws.on('close', (c) => resolve(c));
    ws.on('error', () => {});
  });
  assert.equal(code, 4401);
});

test('WebSocket: mahasiswa lain tidak menerima kabar pesanan orang lain', async () => {
  const reg = (await t.call('POST', '/api/auth/register', { body: { name: 'Mahasiswa Lain', phone: '0821-5555-1212', email: 'lain@contoh.test', password: 'rahasia1', address: 'Kos Lain', landmark: '' } })).body;
  const other = await connect(reg.accessToken);
  const own = await connect(t.tokens.s);
  assert.ok(await until(() => other.inbox.length > 0 && own.inbox.length > 0));
  other.inbox.length = 0; own.inbox.length = 0;
  await newOrder(t);
  assert.ok(await until(() => own.inbox.some((m) => m.type === 'changed')));
  await new Promise((r) => setTimeout(r, 100));
  assert.equal(other.inbox.filter((m) => m.type === 'changed').length, 0);
  other.ws.close(); own.ws.close();
});

test('WebSocket: autentikasi lewat pesan pertama juga diterima', async () => {
  const ws = new WebSocket(`${t.base.replace('http', 'ws')}/ws`);
  const inbox = [];
  ws.on('message', (m) => inbox.push(JSON.parse(String(m))));
  await new Promise((r) => ws.on('open', r));
  ws.send(JSON.stringify({ type: 'auth', token: t.tokens.k }));
  assert.ok(await until(() => inbox.some((m) => m.type === 'ready')));
  ws.close();
});
