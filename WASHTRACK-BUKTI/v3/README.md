# Bukti pengujian WashTrack 3.0

Semua berkas dibuat 10 Desember 2026 di mesin penyusunan (macOS arm64, Flutter 3.50.1, Dart 3.14.0, Node 24.21.0).

| Berkas | Isi |
|---|---|
| `server-test.txt` | `npm test` di `server/`: 44 uji, 44 lulus, 0 gagal |
| `flutter-analyze.txt` | `flutter analyze --no-fatal-infos`: 28 info, 0 error, 0 warning |
| `flutter-test.txt` | `flutter test` penuh: 156 dari 156 lulus (termasuk 36 uji golden dan 120 uji non-golden), 0 gagal |
| `flutter-test-tanpa-golden.txt` | `flutter test --exclude-tags shot`: 120 dari 120 lulus (`--exclude-tags shot,contrast` di CI Linux: 85 dari 85 lulus) |
| `flutter-build.txt` | `flutter build apk --release --dart-define=API_URL=...`: APK 72,5 MB |
| `web-e2e-lokal.txt` | 15 dari 15 uji browser lintas empat peran di `http://localhost:8080` |
| `api-client-check.txt` | 9 dari 9 uji klien Dart terhadap server nyata |
| `sync-engine-check.txt` | 9 dari 9 uji antrean offline terhadap server nyata |
| `contract-check.txt` | Snapshot server dibaca model domain untuk 4 peran |
| `public-health.txt` | `/api/health`, halaman web, `/sw.js`, dan `/api/openapi.yaml` di server Railway |
| `apk-verifikasi.txt` | Ukuran, SHA-256, badging, izin, dan `API_URL` di tiga ABI |
| `apk-runtime.txt` | Uji APK di emulator: login pertama dan muat data server publik |
| `apk-login-publik.png` | Tangkapan layar beranda mahasiswa setelah login ke server publik |
| `shots-run.txt` | Pembuatan ulang 36 tangkapan layar v3.0.0 di emulator Android API 36 (17 blok uji lulus) |
| `screenshots-manifest.txt` | Manifes MD5, byte, dan resolusi 36 tangkapan layar v3.0.0 (`1080x2400`) |
| `behaviour-run.txt` | Uji perilaku `BB-01`–`BB-52` di emulator API 36: 49 butir (55 asersi) LULUS, 0 GAGAL; 3 butir hardware/eksternal (`BB-44`, `BB-51`, `BB-52`) `TIDAK DIUJI` |

## Catatan penting

- Uji browser 15/15 di atas dijalankan di lokal. Uji yang sama lewat tunnel publik sempat dijalankan, tetapi empat pemeriksaan konsol gagal karena CSP halaman menolak `unsafe-eval` yang dipakai Playwright untuk mengevaluasi JavaScript; fungsi utama tetap lulus. Karena itu angka resmi yang dilaporkan adalah hasil lokal.
- Login pertama pada APK awalnya gagal karena `SyncEngine.stop()` dipanggil sebelum `sync()`, sehingga snapshot tidak pernah diambil. Perbaikan ada di `app/lib/store.dart` (`start()` sebelum `sync()`), lalu APK dibangun ulang dan diuji dengan data aplikasi kosong.
- URL produksi aktif di-deploy di Railway: <https://washtrack-production.up.railway.app> (volume persisten `/data` untuk SQLite dan foto). (`apk-runtime.txt` dan `apk-login-publik.png` diambil saat uji awal melalui tunnel sebelum pindah ke Railway; seluruh uji kontrak dan kesehatan endpoint sudah diverifikasi ulang terhadap server Railway).
- Perbaikan pasca-audit (10 Desember 2026): validasi penambahan deterjen pada `app/lib/store.dart` dan `server/src/services/outlet.js` diseragamkan menjadi `1–500 liter` (menolak `0,5 L`), uji batas permanen ditambahkan di `app/test/flow_test.dart` dan `server/test/orders.test.js`, 36 golden test (`app/test/shots/*.png`) diperbarui, 36 tangkapan layar antarmuka (`screenshots/ss-*.png`) dirender ulang untuk v3.0.0, dan uji perilaku `BB-01`–`BB-52` dijalankan ulang di emulator API 36 (`55/55` asersi lulus; 3 butir perangkat keras/aplikasi eksternal tetap `TIDAK DIUJI`). UAT/SUS lapangan dengan pengguna akhir belum dijalankan.
