# Laporan pemeriksaan antislop (mode: during), 3 Des 2026

Design Read: aplikasi mobile laundry kampus untuk mahasiswa dan staf outlet, bahasa visual plum dan pink dari prototipe Figma, dial ENERGY 2 / RHYTHM 2 / MOTION 1.

## Alasan keputusan visual
- Warna: dari Figma. Tombol memakai plum #8E3A6E agar teks putih lolos kontras AA.
- Font Plus Jakarta Sans: sesuai tampilan prototipe, dibundel agar jalan tanpa internet.
- Kartu bergaris tanpa bayangan: satu kartu = satu pesanan atau satu kelompok data.
- Radius: kartu 20, isian 14, tag 10, tombol pil (mengikuti prototipe).
- Ikon Material: bawaan Android, dipilih sesuai fungsi (mesin cuci, kurir, timbangan, nota).
- Motif: maskot mesin cuci dari layar splash, dipakai di splash, login, onboarding, ikon.
- Aksen: satu tombol utama per layar, menempel di bawah.

## Hard gate
| Aturan | Hasil | Bukti |
|---|---|---|
| R-02 em dash | PASS | pencarian di `app/lib` kosong |
| R-03 layar kecil | PASS | tiap kasus di `screens_test.dart` pada 320x568 teks 1,4x tanpa overflow |
| R-17, R-36, R-38 angka dan klaim | PASS dengan catatan | angka dasbor dihitung dari pesanan; riwayat adalah data contoh; teks ketentuan diberi label draf |
| R-18, R-28 testimoni, FAQ | PASS | tanpa testimoni; FAQ membahas aturan aplikasi |
| R-23 aset | PASS | maskot dan ikon digambar ulang dari desain; avatar inisial, bukan foto |
| R-24, R-26 navigasi dan kontrol | PASS | login Google, loker, dan sinkron timbangan dihapus karena tidak bisa berfungsi |
| R-25 kontras | PASS | `textContrastGuideline` pada layar yang diuji (splash dikecualikan) |
| R-27 status UI | PASS | splash memuat, layar gagal + atur ulang (diuji), keadaan kosong per daftar |
| R-32 keyboard fisik | TIDAK DIUJI | memakai kontrol Material standar; belum dicoba dengan keyboard |
| R-33 patch skrip | PASS dengan catatan | sebagian suntingan dilakukan dengan skrip sekali pakai di luar proyek; tidak ada fitur yang bergantung pada skrip, semua ada di sumber |
| R-34 tema | PASS | hanya tema terang |
| R-35 dijalankan | PASS | lihat di bawah |
| R-37 arah desain | PASS | Figma pengguna |
| R-39 aksesibilitas | PASS sebagian | target sentuh dan label diuji; pengurangan gerak hanya ditangani khusus di onboarding; TalkBack belum dicoba |
| R-40 performa | tidak diukur | |

## Klik-telusur di emulator Android 16 (API 36)
- Onboarding 3 langkah, lalu login tiap peran: berhasil.
- Mahasiswa buat pesanan: muncul di daftar kurir.
- Telepon: membuka dialer.
- Kurir konfirmasi jemput; kasir terbitkan tagihan dan majukan 4 tahap: status berubah.
- Cetak label 58 mm: dialog cetak Android dengan pratinjau benar.
- Bukti bayar via kamera, kirim, kasir tandai lunas: berhasil.
- Nota PDF, laporan PDF, CSV: lembar bagikan terbuka.
- Pemindai: pratinjau kamera tampil; pembacaan QR belum diuji. Kode manual berhasil.
- Kurir foto serah terima dan konfirmasi: pesanan selesai.
- Sesi bertahan setelah aplikasi ditutup paksa.
- Log: tidak ada exception aplikasi. Pada satu langkah muncul 3 pesan validasi grafis Impeller di emulator; tidak terlihat gangguan tampilan.

## Klik-telusur lewat tes widget
Daftar akun, lupa sandi, login salah, keluar, FAQ, pesan satuan + voucher, batalkan, tolak bukti, verifikasi KTM, input walk-in, catat pengeluaran, ubah tarif.

## Belum diuji
HP fisik, WhatsApp dan Google Maps, printer thermal fisik, pemindaian QR dengan kamera.
