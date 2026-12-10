// Service worker ringan untuk aset statis WashTrack; API, upload, dan WebSocket selalu langsung ke jaringan.
const CACHE = 'washtrack-shell-v1';
const ASSETS = [
  '/',
  '/index.html',
  '/css/app.css',
  '/js/main.js',
  '/js/api.js',
  '/js/util.js',
  '/js/shared.js',
  '/js/student.js',
  '/js/cashier.js',
  '/js/courier.js',
  '/js/owner.js',
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(ASSETS)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== location.origin || url.pathname.startsWith('/api/') || url.pathname.startsWith('/uploads/') || url.pathname === '/ws') {
    return;
  }
  e.respondWith(
    fetch(req)
      .then((res) => {
        if (res.ok) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(req, copy));
        }
        return res;
      })
      .catch(() => caches.match(req)),
  );
});
