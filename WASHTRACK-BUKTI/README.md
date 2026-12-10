# WASHTRACK-BUKTI

Berkas mentah untuk `../WASHTRACK-DATA-PENDUKUNG.md`. Semua dibuat 10 Desember 2026 di mesin ini, kecuali APK yang bertanggal 3 Desember (cache Gradle).

| Berkas | Isi | Perintah/sumber |
|---|---|---|
| `timestamp.txt` | Waktu mulai pencatatan | `date` |
| `flutter-version.txt` | `flutter --version` | Flutter 3.50.1 |
| `dart-version.txt` | `dart --version` | Dart 3.14.0 |
| `flutter-doctor.txt` | `flutter doctor -v` | ringkasan lingkungan |
| `pub-get.txt` | `flutter pub get` awal | `Got dependencies!` |
| `pub-get-setelah-revert.txt` | `flutter pub get` setelah `integration_test` dicabut | sama |
| `flutter-analyze.txt` | `flutter analyze` awal | 15 info |
| `flutter-analyze-final.txt` | `flutter analyze` akhir | 15 info, tanpa error/warning |
| `analyze-waktu.txt` | Waktu analyze | 00:54:26–00:54:30 |
| `flutter-test.txt` | `flutter test` awal (120 uji) | 84 lulus, 36 golden gagal |
| `flutter-test-final.txt` | `flutter test` akhir (120 uji) | sama, tanpa dependensi sementara |
| `test-waktu.txt` | Waktu tes | 00:54:37–00:55:02 |
| `build-apk.txt` | `flutter build apk --split-per-abi` | 13,6 detik, 3 APK |
| `build-waktu.txt` | Waktu build | 00:55:46–00:56:01 |
| `emulator.log` | Log boot emulator `washtrack36` | `emulator -avd washtrack36 ...` |
| `shots-run.txt` | Log `flutter drive` pengambil 36 tangkapan layar | 17 entri, semua lulus |
| `shots-waktu.txt` | Waktu pengambilan tangkapan layar | 01:34:01–01:34:51 |
| `behaviour-run.txt` | Log uji perilaku BB-01…BB-52 | 54 lulus, 0 gagal |
| `cold-start.txt` | Tiga pengukuran `am start -W` | 493/411/446 ms |
| `git.txt` | Pembuktian tidak ada repositori Git | `git log` gagal |
| `verifikasi-klaim.txt` | Grep klaim kode K-01…K-18 | `grep -n` pada `lib/*.dart` |
| `screenshots-manifest.txt` | MD5, byte, dan piksel 36 PNG | `md5`, `stat`, `sips` |
| `harness/app_shots_test.dart` | Uji `integration_test` pengambil tangkapan layar (diarsipkan) | dipakai `flutter drive` |
| `harness/behaviour_test.dart` | Uji `integration_test` perilaku BB (diarsipkan) | dipakai `flutter drive` |
| `harness/driver_integration_test.dart` | Driver penulis PNG ke `../screenshots` | dipakai `flutter drive` |

Catatan: `integration_test` adalah dependensi sementara di `app/pubspec.yaml` selama pengambilan bukti. Setelah selesai, entri itu dicabut, `flutter pub get` dijalankan ulang, dan harness dipindahkan ke folder `harness/` ini agar repositori aplikasi kembali seperti semula.

## Perintah penting

```sh
export PATH="$HOME/dev-tools/flutter/bin:$PATH"
export JAVA_HOME="$HOME/dev-tools/jdk/jdk-17.0.21.1+2/Contents/Home"
export ANDROID_HOME="$HOME/dev-tools/android-sdk"
export ANDROID_SDK_ROOT="$HOME/dev-tools/android-sdk"
ADB="$ANDROID_HOME/platform-tools/adb"

# emulator
emulator -avd washtrack36 -no-window -no-audio -no-boot-anim -no-snapshot-save -gpu swiftshader_indirect

# tangkapan layar (harness harus dikembalikan ke app/integration_test dan app/test_driver dulu)
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/app_shots_test.dart -d emulator-5554

# uji perilaku
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/behaviour_test.dart -d emulator-5554

# cold start
$ADB shell am force-stop id.washtrack.washtrack
$ADB shell am start -W -n id.washtrack.washtrack/.MainActivity
```
