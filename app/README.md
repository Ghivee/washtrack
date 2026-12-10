# WashTrack (Flutter, Android)

Pelacakan laundry kampus untuk mahasiswa, kasir, kurir, dan pemilik. Data disimpan di perangkat.

## Akun contoh
Sandi semua akun ada di `lib/seed.dart` (`demoPassword`). Di layar masuk, ketuk nama peran untuk mengisi formulir.

## Perintah
    export PATH="$HOME/dev-tools/flutter/bin:$PATH"
    export JAVA_HOME="$HOME/dev-tools/jdk/jdk-17.0.21.1+2/Contents/Home"
    export ANDROID_HOME="$HOME/dev-tools/android-sdk"
    flutter test
    flutter build apk --release --split-per-abi
    flutter test tool/make_icons_test.dart   # buat ulang ikon

## Susunan
- `lib/domain.dart`, `lib/store.dart`: model, tarif, aturan pesanan
- `lib/{auth,student,cashier,courier,owner}.dart`: layar per peran
- `lib/orders.dart`, `lib/info.dart`, `lib/ui.dart`: bagian bersama
- `test/`: alur bisnis, interaksi, overflow, kontras, target sentuh; gambar layar di `test/shots/`

## Sebelum dipakai sungguhan
- APK ditandatangani dengan kunci debug. Buat keystore sendiri untuk distribusi/Play Store, dan ganti `applicationId` bila perlu.
- Rekening bank dan tarif satuan adalah contoh; ubah lewat akun pemilik.
- Teks ketentuan dan privasi masih draf.
- Tidak ada server: data tidak sinkron antar-HP.
- Flutter 3.50 menandai `package:flutter/material.dart` usang (pindah ke `material_ui`); belum dimigrasikan.
- `android/build.gradle.kts` mematikan tugas `lintVital` karena crash di JDK 17.
