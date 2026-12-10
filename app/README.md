# WashTrack (Flutter, Android)

Pelacakan laundry kampus untuk mahasiswa, kasir, kurir, dan pemilik. Aplikasi berjalan dalam dua mode:

- **Lokal (tanpa `API_URL`)** — data disimpan di perangkat. Mode ini dipakai untuk demo cepat.
- **Server (`--dart-define=API_URL=...`)** — data dibaca/ditulis ke backend WashTrack, dengan antrean offline dan sinkronisasi real-time lewat WebSocket.

## Akun contoh

Sandi semua akun ada di `lib/seed.dart` (`demoPassword`, bawaan `washtrack123`). Di layar masuk, ketuk nama peran untuk mengisi formulir. Akun yang sama dipakai server saat `SEED=true`.

## Perintah

```
export PATH="$HOME/dev-tools/flutter/bin:$PATH"
export JAVA_HOME="$HOME/dev-tools/jdk/jdk-17.0.21.1+2/Contents/Home"
export ANDROID_HOME="$HOME/dev-tools/android-sdk"

flutter pub get
flutter analyze
flutter test

# Mode lokal (data di perangkat)
flutter build apk --release --split-per-abi

# Mode server (ganti URL dengan hasil deploy)
flutter build apk --release --dart-define=API_URL=https://washtrack.example.com

# Emulator Android memakai 10.0.2.2 untuk server di komputer yang sama
flutter run --dart-define=API_URL=http://10.0.2.2:8080

flutter test tool/make_icons_test.dart   # buat ulang ikon
```

## Susunan

- `lib/domain.dart`, `lib/store.dart`: model, tarif, aturan pesanan, dan jembatan ke server
- `lib/sync/`: klien REST/WebSocket dan antrean perintah offline (Dart murni)
- `lib/{auth,student,cashier,courier,owner}.dart`: layar per peran
- `lib/orders.dart`, `lib/info.dart`, `lib/ui.dart`: bagian bersama
- `test/`: alur bisnis, interaksi, overflow, kontras, target sentuh; gambar layar di `test/shots/`
- `tool/`: pemeriksaan kontrak API dan antrean offline terhadap server sungguhan

## Sebelum dipakai sungguhan

- APK ditandatangani dengan kunci debug. Buat keystore sendiri untuk distribusi/Play Store, dan ganti `applicationId` bila perlu.
- Rekening bank dan tarif satuan adalah contoh; ubah lewat akun pemilik.
- Teks ketentuan dan privasi masih draf.
- Mode server membutuhkan `API_URL` saat build; tanpa itu aplikasi tetap berjalan lokal.
- Flutter 3.50 menandai `package:flutter/material.dart` usang (pindah ke `material_ui`); belum dimigrasikan.
- `android/build.gradle.kts` mematikan tugas `lintVital` karena crash di JDK 17.
