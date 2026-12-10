/** Klien API: menyimpan token, memperbarui access token otomatis (refresh rotation), dan membuka WebSocket real-time. */
const KEY = 'washtrack.web.session';
const API = window.WASHTRACK_API ?? '';

let session = null;
try { session = JSON.parse(localStorage.getItem(KEY) ?? 'null'); } catch { session = null; }
const save = () => { try { session ? localStorage.setItem(KEY, JSON.stringify(session)) : localStorage.removeItem(KEY); } catch { /* penyimpanan dimatikan */ } };

export class ApiError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}
export const hasSession = () => !!session;
export const currentUser = () => session?.user ?? null;

let refreshing = null;
async function refresh() {
  refreshing ??= (async () => {
    try {
      const r = await fetch(`${API}/api/auth/refresh`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ refreshToken: session.refreshToken }) });
      if (!r.ok) throw new Error('refresh gagal');
      session = await r.json();
      save();
    } catch (e) {
      session = null; save();
      throw e;
    } finally { refreshing = null; }
  })();
  return refreshing;
}

export async function request(method, path, body, { retry = true } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (session) headers.authorization = `Bearer ${session.accessToken}`;
  if (method !== 'GET') headers['Idempotency-Key'] = crypto.randomUUID();
  let res;
  try {
    res = await fetch(`${API}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  } catch {
    throw new ApiError(0, 'Tidak bisa terhubung ke server.');
  }
  if (res.status === 401 && session && retry && !path.startsWith('/api/auth/')) {
    try { await refresh(); } catch { throw new ApiError(401, 'Sesi berakhir, silakan masuk lagi.'); }
    return request(method, path, body, { retry: false });
  }
  if (res.status === 204) return null;
  const type = res.headers.get('content-type') ?? '';
  const data = type.includes('json') ? await res.json() : await res.text();
  if (!res.ok) throw new ApiError(res.status, data?.error?.message ?? 'Terjadi kesalahan.');
  return data;
}
export const get = (p) => request('GET', p);
export const post = (p, b = {}) => request('POST', p, b);
export const put = (p, b) => request('PUT', p, b);
export const patch = (p, b) => request('PATCH', p, b);

export async function login(loginId, password) { session = await request('POST', '/api/auth/login', { login: loginId, password }); save(); return session.user; }
export async function register(f) { session = await request('POST', '/api/auth/register', f); save(); return session.user; }
export async function logout() {
  const rt = session?.refreshToken;
  session = null; save();
  if (rt) await fetch(`${API}/api/auth/logout`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ refreshToken: rt }) }).catch(() => {});
}
export const resetPassword = (f) => request('POST', '/api/auth/reset-password', f);

/** Mengunduh berkas terproteksi (foto bukti, CSV) sebagai blob URL karena <img> tidak dapat mengirim header Authorization. */
export async function blobUrl(path) {
  const go = () => fetch(`${API}${path}`, { headers: { authorization: `Bearer ${session.accessToken}` } });
  let r = await go();
  if (r.status === 401) { await refresh(); r = await go(); }
  if (!r.ok) throw new ApiError(r.status, 'Berkas tidak dapat dimuat.');
  return URL.createObjectURL(await r.blob());
}

/** WebSocket dengan sambungan ulang otomatis (backoff). onChange dipanggil saat server mengabarkan data berubah. */
export function connectRealtime({ onChange, onState }) {
  let ws; let stopped = false; let tries = 0; let timer;
  const open = async () => {
    if (stopped || !session) return;
    const base = API || location.origin;
    ws = new WebSocket(`${base.replace(/^http/, 'ws')}/ws?token=${encodeURIComponent(session.accessToken)}`);
    ws.onopen = () => { tries = 0; onState?.(true); };
    ws.onmessage = (e) => { try { if (JSON.parse(e.data).type === 'changed') onChange(); } catch { /* abaikan */ } };
    ws.onclose = async (ev) => {
      onState?.(false);
      if (stopped) return;
      if (ev.code === 4401) { try { await refresh(); } catch { return; } }
      timer = setTimeout(open, Math.min(15000, 500 * 2 ** tries++));
    };
  };
  open();
  return () => { stopped = true; clearTimeout(timer); ws?.close(); };
}
