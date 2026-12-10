# WashTrack 3.0

Pelacakan laundry kampus untuk mahasiswa, kasir, kurir, dan pemilik. Satu backend, dua klien (web responsif dan Android), data yang sama di keduanya secara real-time.

```
Flutter Android ─┐                        ┌─ SQLite (users, orders, ...)
                 ├─ REST /api + WS /ws ─ Node.js (routes → services → repo)
Web responsif  ──┘   JWT + refresh token  └─ uploads/ (foto bukti, JPEG/PNG)
```

| Bagian | Folder | Isi |
|---|---|---|
| Backend | `server/` | Express 5, SQLite (`node:sqlite`), JWT + refresh token berotasi, RBAC 4 peran, validasi zod, Idempotency-Key, WebSocket, OpenAPI (`server/openapi.yaml`) |
| Web | `web/` | SPA tanpa build (ES modules), responsif: navigasi bawah di ponsel, sidebar di desktop |
| Mobile | `app/` | Flutter. Offline-first: aksi diterapkan lokal, masuk antrean, dikirim ke API; real-time lewat WebSocket |
| Uji | `server/test`, `e2e/`, `app/tool`, `app/test` | 44 uji server, 15 uji browser lintas peran, uji kontrak dan antrean offline klien Dart, uji widget Flutter |

## Menjalankan lokal

```
cd server && npm ci && npm start        # http://localhost:8080 (web + API); data contoh terisi otomatis
```
Akun demo (kata sandi `washtrack123`): `aulia@contoh.test` (mahasiswa), `kasir@contoh.test`, `kurir@contoh.test`, `pemilik@contoh.test`.

Aplikasi Flutter: tanpa `API_URL` ia berjalan lokal seperti versi 2.x. Untuk terhubung ke server:
```
cd app && flutter run --dart-define=API_URL=http://10.0.2.2:8080        # emulator Android
flutter build apk --release --dart-define=API_URL=https://washtrack.example.com
```

## Deploy ke server publik

Web dan API berjalan sebagai satu layanan (Dockerfile di akar). Kontainer berjalan sebagai pengguna `node`; `docker-entrypoint.sh` mengambil alih volume `/data` milik root lalu menurunkan hak akses. Pilih salah satu:

**Render.com** (paling singkat): New → Blueprint → pilih repo ini; `render.yaml` sudah menyiapkan disk 1 GB, health check `/api/health`, dan `JWT_SECRET` acak. Setelah hidup, buka `https://<nama>.onrender.com`. Catatan: `render.yaml` memakai `plan: starter` karena paket gratis tidak menyediakan disk persisten; pada paket gratis, SQLite akan kembali ke data awal setiap layanan dimulai ulang.

**Fly.io**: `fly launch --no-deploy --copy-config`, `fly volumes create data --size 1 --region sin`, `fly secrets set JWT_SECRET=$(openssl rand -hex 32)`, `fly deploy`.

**VPS**: `docker build -t washtrack . && docker run -d -p 8080:8080 -v washtrack-data:/data -e JWT_SECRET=$(openssl rand -hex 32) -e NODE_ENV=production washtrack`, lalu pasang HTTPS (Caddy/Nginx). Variabel lain: `server/.env.example`.

Setelah URL publik ada:
1. Buka `<URL>/api/health` (harus `status: ok`) dan `<URL>/api/openapi.yaml`.
2. Bangun APK dengan `--dart-define=API_URL=<URL>` (atau isi variabel repositori `API_URL` lalu jalankan workflow `ci`, APK muncul di Artifacts).
3. Untuk produksi sungguhan, set `SEED=false` setelah membuat akun pemilik nyata, dan `CORS_ORIGINS` ke domain web.

## Status verifikasi (10 Desember 2026)

| Pemeriksaan | Hasil |
|---|---|
| Uji server (`cd server && npm test`) | 44 dari 44 lulus |
| Uji browser (`e2e/web_e2e.py`, Chrome) | 15 dari 15 lulus di lokal |
| `flutter analyze` | 0 error, 0 warning, 28 info |
| `flutter test` | 119 lulus, 36 gagal (semua golden; selisih anti-aliasing 0,01–0,15%) |
| `flutter test --exclude-tags shot` | 119 dari 119 lulus (termasuk target sentuh dan kontras WCAG AA) |
| `flutter test --exclude-tags shot,contrast` | 84 dari 84 lulus (CI Linux) |
| Klien Dart dan antrean offline | 9/9 dan 9/9 lulus terhadap server nyata |
| APK 3.0.0 | 72,5 MB, versionName `3.0.0`, INTERNET + CAMERA, `API_URL` tertanam |
| APK di emulator API 36 | Login pertama dan muat data dari server publik berhasil |

Demo publik sementara (Cloudflare Quick Tunnel) yang dipakai saat verifikasi: <https://suggests-nickname-reasoning-flu.trycloudflare.com>. Alamat ini hanya hidup selama proses tunnel berjalan dan bukan deployment permanen. Deployment permanen belum dilakukan karena tidak ada akun hosting pada lingkungan penyusunan; langkahnya ada di atas. Bukti mentah ada di `WASHTRACK-BUKTI/v3/`.

## Keamanan singkat
Sandi di-hash bcrypt; access token 15 menit, refresh token berotasi dan disimpan sebagai hash (pemakaian ulang token curian mencabut semua sesi); peran dibaca dari database, bukan dari token; semua input divalidasi zod; foto divalidasi dari isinya (magic bytes) dan hanya bisa dibuka dengan token; rate limit umum dan login; helmet/CSP; query SQL berparameter.
