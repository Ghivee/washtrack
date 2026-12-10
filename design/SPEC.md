# WashTrack: ringkasan desain

Sumber: https://www.figma.com/proto/r36Y6OKKS8WxDVvThe0aWu/Washtrack (29 frame, dibaca 3 Des 2026).
Screenshot: `screens/fNN.png`. Klik/hotspot antarframe belum diuji; alur di bawah disimpulkan dari isi layar.

## Produk
Laundry kampus (UGM/Yogyakarta) dengan antar-jemput ke kos. Empat peran: mahasiswa, kasir/staf (POS), kurir, pemilik.

## Frame
| Frame | Platform | Isi |
|---|---|---|
| 01 | Web | Pemilik: omzet, 7 tahap live, grafik, mesin IoT, tim, saran restock |
| 02 | Web | Pelacakan mahasiswa |
| 03 | Web | Kasir: input cucian, antrean, status mesin |
| 04 | Web | Kurir: daftar tugas, peta rute, loker |
| 05 | Mobile | Splash |
| 06 | Mobile | Onboarding (hanya langkah 1/3) |
| 07 | Mobile | Login (WA/email, Google) |
| 08 | Mobile | Registrasi mahasiswa + alamat kos |
| 09 | Mahasiswa | Beranda |
| 10 | Mahasiswa | Buat pesanan + sheet konfirmasi |
| 11 | Mahasiswa | Detail pelacakan + biaya |
| 12 | Mahasiswa | Pembayaran: BCA/QRIS + unggah bukti |
| 13 | Mahasiswa | Notifikasi |
| 14 | Mahasiswa | Pesanan Saya (Berjalan/Selesai) |
| 15 | Mahasiswa | Nota digital |
| 16 | Mahasiswa | Profil |
| 17 | Mahasiswa | Edit profil & alamat (peta) |
| 18 | Kasir | Beranda antrean |
| 19 | Kasir | Label QR & struk thermal 58mm |
| 20 | Kasir | Timbang & tetapkan harga |
| 21 | Kasir | Input order walk-in / validasi KTM |
| 22 | Kasir | Scan QR, pindah tahap, pilih mesin |
| 23 | Kasir | Antrean verifikasi pembayaran |
| 24 | Kasir | Periksa bukti: lunas / tolak / tunai (OCR) |
| 25 | Kurir | Tugas jemput |
| 26 | Kurir | Detail tugas: scan kantong, foto bukti |
| 27 | Kurir | Tugas antar, COD |
| 28 | Pemilik | Laporan keuangan |
| 29 | Pemilik | Dashboard |

## Navigasi bawah (mobile)
- Mahasiswa: Beranda, Pesanan Saya, Notifikasi, Profil
- Kasir: Beranda, Input Order, Scan QR (tengah), Pembayaran, Profil
- Kurir: Jemput, Antar, Riwayat, Profil
- Pemilik: Dashboard, Laporan, Profil

## Domain
- Tahap pesanan (7): dibuat/menunggu jemput, diterima & ditimbang, pencucian, pengeringan, setrika & lipat, siap antar/ambil, selesai
- Status bayar: Belum Lunas, Menunggu Verifikasi, Lunas, Ditolak
- Metode bayar: QRIS, transfer bank, tunai kasir, COD
- Layanan: Kiloan Reguler (2 hari), Express (6 jam), Bedcover/Satuan (3 hari)
- Parfum: Sakura (gratis), Lavender dan Ocean (+Rp2.000)
- Entitas: user+peran, alamat kos+patokan, pesanan, riwayat tahap, mesin, pembayaran+bukti, tugas kurir, loker, notifikasi, voucher/poin
- ID pesanan: WT-YYYYMMDD-NNN

## Gaya visual (perkiraan dari screenshot, bukan nilai Figma)
Pink/plum: primer ~#963F75, pink ~#E481BA, latar ~#FFF8F9, teks ~#370B28. Font mirip Plus Jakarta Sans. Kartu radius besar, tombol pil.

## Ketidakkonsistenan yang perlu diputuskan
- Tarif reguler: Rp7.000/kg (09, 11, 15) vs Rp8.000/kg (03, 20, 21)
- Diskon mahasiswa: 15% (09), 10% (20), Rp0 (21)
- Pesanan WT-20261128-001: 4,5 kg vs 4,2 kg; Rp31.500 vs Rp36.000; Belum Lunas vs Lunas
- QRIS di frame 12 bertuliskan Rp28.500, tagihan Rp31.500
- Nama pengguna berganti (mahasiswa, kasir, kurir, pemilik)
- Omzet bulan Nov: Rp42.850.000 (01) vs Rp38.650.000 (28, 29)
- Format ID dan tahun di frame 14 berbeda (#WT-8821, 2023)

## Belum ada di desain
Onboarding 2-3, lupa sandi, form buat pesanan tanpa overlay (termasuk mode Satuan), profil kasir/kurir/pemilik, riwayat kurir, state kosong/error/loading.
