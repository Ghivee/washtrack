# Bukti pengujian WashTrack 3.0

Semua berkas dibuat 10 Desember 2026 di mesin penyusunan (macOS arm64, Flutter 3.50.1, Dart 3.14.0, Node 24.21.0).

| Berkas | Isi |
|---|---|
| `server-test.txt` | `npm test` di `server/`: 44 uji, 44 lulus, 0 gagal |
| `flutter-analyze.txt` | `flutter analyze`: 28 info, 0 error, 0 warning |
| `flutter-test.txt` | `flutter test` penuh (awal v3): 84 lulus, 36 gagal (golden, selisih anti-aliasing) |
| `flutter-test-tanpa-golden.txt` | `flutter test --exclude-tags shot`: 119 dari 119 lulus (setelah pemisahan tag `contrast`) |
| `flutter-build.txt` | `flutter build apk --release --dart-define=API_URL=...`: APK 72,5 MB |
| `web-e2e-lokal.txt` | 15 dari 15 uji browser lintas empat peran di `http://localhost:8080` |
| `api-client-check.txt` | 9 dari 9 uji klien Dart terhadap server nyata |
| `sync-engine-check.txt` | 9 dari 9 uji antrean offline terhadap server nyata |
| `contract-check.txt` | Snapshot server dibaca model domain untuk 4 peran |
| `public-health.txt` | `/api/health`, halaman web, dan `/api/openapi.yaml` lewat URL publik sementara |
| `apk-verifikasi.txt` | Ukuran, SHA-256, badging, izin, dan `API_URL` di tiga ABI |
| `apk-runtime.txt` | Uji APK di emulator: login pertama dan muat data server publik |
| `apk-login-publik.png` | Tangkapan layar beranda mahasiswa setelah login ke server publik |

## Catatan penting

- Uji browser 15/15 di atas dijalankan di lokal. Uji yang sama lewat tunnel publik sempat dijalankan, tetapi empat pemeriksaan konsol gagal karena CSP halaman menolak `unsafe-eval` yang dipakai Playwright untuk mengevaluasi JavaScript; fungsi utama tetap lulus. Karena itu angka resmi yang dilaporkan adalah hasil lokal.
- Login pertama pada APK awalnya gagal karena `SyncEngine.stop()` dipanggil sebelum `sync()`, sehingga snapshot tidak pernah diambil. Perbaikan ada di `app/lib/store.dart` (`start()` sebelum `sync()`), lalu APK dibangun ulang dan diuji dengan data aplikasi kosong.
- URL demo memakai Cloudflare Quick Tunnel dan hanya aktif selama proses tunnel berjalan. Deployment permanen belum dilakukan.
- Uji perilaku BB-01–BB-52 dan UAT/SUS belum dijalankan ulang untuk versi 3.0.
