import { WebSocketServer } from 'ws';
import { bus } from './events.js';

/**
 * Sinkronisasi real-time lewat WebSocket. Klien terhubung dengan access token JWT (query ?token= atau pesan pertama),
 * lalu menerima {type:'changed'} setiap data berubah dan mengambil ulang /api/sync.
 */
export function attachRealtime({ server, auth, log = () => {} }) {
  const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 4096 });
  const clients = new Set(); // { ws, user }

  const send = (ws, msg) => ws.readyState === ws.OPEN && ws.send(JSON.stringify(msg));

  wss.on('connection', (ws, req) => {
    const client = { ws, user: null };
    const url = new URL(req.url, 'http://x');
    const authenticate = (token) => {
      try {
        client.user = auth.verifyAccess(token);
        clients.add(client);
        send(ws, { type: 'ready', userId: client.user.id });
      } catch {
        send(ws, { type: 'error', message: 'Token tidak valid' });
        ws.close(4401, 'unauthorized');
      }
    };
    const token = url.searchParams.get('token');
    if (token) authenticate(token);
    else setTimeout(() => !client.user && ws.close(4401, 'auth timeout'), 5000);

    ws.isAlive = true;
    ws.on('pong', () => { ws.isAlive = true; });
    ws.on('message', (raw) => {
      try {
        const m = JSON.parse(String(raw));
        if (m.type === 'auth' && !client.user) authenticate(m.token);
        else if (m.type === 'ping') send(ws, { type: 'pong' });
      } catch { /* pesan rusak diabaikan */ }
    });
    ws.on('close', () => clients.delete(client));
  });

  const onChange = ({ studentId }) => {
    const msg = { type: 'changed', at: new Date().toISOString() };
    for (const c of clients) {
      // Staf melihat semua pesanan; mahasiswa hanya menerima kabar tentang datanya sendiri.
      if (c.user.role !== 'student' || !studentId || c.user.id === studentId) send(c.ws, msg);
    }
  };
  bus.on('change', onChange);

  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) { ws.terminate(); continue; }
      ws.isAlive = false;
      ws.ping();
    }
  }, 30_000);
  heartbeat.unref();

  return {
    wss,
    clientCount: () => clients.size,
    close() {
      clearInterval(heartbeat);
      bus.off('change', onChange);
      for (const c of wss.clients) c.terminate();
      wss.close();
    },
  };
}
