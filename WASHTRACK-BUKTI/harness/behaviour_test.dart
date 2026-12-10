// Verifikasi perilaku pada aplikasi yang dijalankan di emulator Android.
// Jalankan: flutter drive --driver=test_driver/integration_test.dart \
//           --target=integration_test/behaviour_test.dart -d emulator-5554
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:washtrack/domain.dart';
import 'package:washtrack/main.dart';
import 'package:washtrack/reports.dart';
import 'package:washtrack/scan.dart';
import 'package:washtrack/seed.dart';
import 'package:washtrack/store.dart';

late IntegrationTestWidgetsFlutterBinding binding;
int lulus = 0;
int gagal = 0;

void record(String id, bool ok, String observed, String method) {
  ok ? lulus++ : gagal++;
  print('HASIL|$id|${ok ? 'LULUS' : 'GAGAL'}|$observed|$method');
}

Future<void> expectError(
  String id,
  String expected,
  String method,
  Future<void> Function() action,
) async {
  try {
    await action();
    record(id, false, 'tidak ada error; diharapkan "$expected"', method);
  } on ActionError catch (e) {
    record(id, e.message == expected, 'pesan: "${e.message}"', method);
  }
}

Future<Store> fresh({String? login}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  final s = Store();
  await s.load();
  await s.finishOnboarding();
  if (login != null) await s.login('$login@contoh.test', demoPassword);
  return s;
}

void main() {
  binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verifikasi aturan bisnis', (tester) async {
    // BB-01
    var s = await fresh();
    try {
      await s.login('aulia@contoh.test', demoPassword);
      record('BB-01', s.user?.name == 'Aulia Rahma', 'masuk sebagai ${s.user?.name}', 'Store di perangkat');
    } on ActionError catch (e) {
      record('BB-01', false, 'pesan: "${e.message}"', 'Store di perangkat');
    }

    // BB-02
    await expectError(
      'BB-02',
      'Nomor/email atau kata sandi salah.',
      'Store di perangkat',
      () => s.login('aulia@contoh.test', 'salah-sekali'),
    );

    // BB-03
    s = await fresh();
    try {
      await s.login('+62 812 3456 7890', demoPassword);
      record('BB-03', s.user?.id == 's1', 'masuk sebagai ${s.user?.name} (${s.user?.phone})', 'Store di perangkat');
    } on ActionError catch (e) {
      record('BB-03', false, 'pesan: "${e.message}"', 'Store di perangkat');
    }

    // BB-05
    s = await fresh();
    await s.register(
      name: 'Uji Pendaftar',
      phone: '081298765432',
      email: 'uji.pendaftar@contoh.test',
      password: 'rahasia123',
      address: 'Kos Uji, Jalan Kaliurang',
      landmark: 'Depan masjid',
    );
    record('BB-05', s.user?.email == 'uji.pendaftar@contoh.test', 'akun dibuat dan masuk sebagai ${s.user?.name}', 'Store di perangkat');

    // BB-06
    await expectError(
      'BB-06',
      'Nomor atau email ini sudah terdaftar.',
      'Store di perangkat',
      () => s.register(
        name: 'Duplikat',
        phone: '081234567890',
        email: 'aulia@contoh.test',
        password: 'rahasia123',
        address: 'Kos',
        landmark: '',
      ),
    );

    // BB-07
    await expectError(
      'BB-07',
      'Nomor dan email tidak cocok dengan akun mana pun.',
      'Store di perangkat',
      () async => s.resetPassword('081200000000', 'aulia@contoh.test', 'barusekali'),
    );

    // BB-08
    s = await fresh(login: 'aulia');
    final o8 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: true,
      courierDelivery: true,
    );
    final notifKurir = s.data.notices.where((n) => n.userId == 'k1' && n.orderId == o8.id).length;
    record(
      'BB-08',
      o8.needsPickup && !o8.needsWeighing && notifKurir > 0,
      'pesanan ${o8.id} dibuat, menunggu jemput, notifikasi kurir: $notifKurir',
      'Store di perangkat',
    );

    // BB-09
    await expectError(
      'BB-09',
      'Pilih minimal satu barang satuan.',
      'Store di perangkat',
      () async => s.createOrder(
        service: ServiceType.satuan,
        perfume: Perfume.sakura,
        note: '',
        courierPickup: false,
        courierDelivery: false,
        items: const {},
      ),
    );

    // BB-10
    final s10 = await fresh();
    await s10.register(
      name: 'Tanpa Alamat',
      phone: '081277778888',
      email: 'tanpa.alamat@contoh.test',
      password: 'rahasia123',
      address: '',
      landmark: '',
    );
    await expectError(
      'BB-10',
      'Lengkapi alamat kos di profil dulu.',
      'Store di perangkat',
      () async => s10.createOrder(
        service: ServiceType.reguler,
        perfume: Perfume.sakura,
        note: '',
        courierPickup: true,
        courierDelivery: false,
      ),
    );

    // BB-11 dan BB-12
    s = await fresh(login: 'aulia');
    final poinAwal = s.user!.points;
    final ov = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: false,
      useVoucher: true,
    );
    record('BB-11', s.user!.points == poinAwal - 1000, 'poin $poinAwal menjadi ${s.user!.points}', 'Store di perangkat');
    s.cancel(ov);
    record('BB-12', s.user!.points == poinAwal && ov.cancelled, 'poin kembali ke ${s.user!.points}, pesanan dibatalkan', 'Store di perangkat');

    // BB-13
    final o13 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: true,
      courierDelivery: false,
    );
    s.confirmPickup(o13);
    await expectError(
      'BB-13',
      'Pesanan sudah diproses, tidak bisa dibatalkan.',
      'Store di perangkat',
      () async => s.cancel(o13),
    );

    // BB-14
    s = await fresh(login: 'aulia');
    final o14 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.lavender,
      note: '',
      courierPickup: false,
      courierDelivery: true,
      useVoucher: true,
    );
    s.weigh(o14, 4);
    record('BB-14', o14.total == 20800, 'total Rp${o14.total} (subtotal ${o14.bill!.subtotal}, diskon ${o14.bill!.discount}, parfum ${o14.bill!.perfumeFee}, voucher ${o14.bill!.voucher})', 'Store di perangkat');

    // BB-15
    final o15 = s.createOrder(
      service: ServiceType.express,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: false,
    );
    s.weigh(o15, 3);
    record('BB-15', o15.total == 30600, 'total Rp${o15.total} (diskon ${o15.bill!.discount})', 'Store di perangkat');

    // BB-16
    final s16 = await fresh();
    await s16.register(
      name: 'Belum KTM',
      phone: '081266667777',
      email: 'belum.ktm@contoh.test',
      password: 'rahasia123',
      address: 'Kos Belum KTM',
      landmark: '',
    );
    final o16 = s16.createOrder(
      service: ServiceType.satuan,
      perfume: Perfume.ocean,
      note: '',
      courierPickup: false,
      courierDelivery: false,
      items: const {UnitItem.bedcover: 1, UnitItem.jaket: 2},
    );
    s16.weigh(o16, 0);
    record('BB-16', o16.total == 57000, 'total Rp${o16.total} (subtotal ${o16.bill!.subtotal}, diskon ${o16.bill!.discount}, parfum ${o16.bill!.perfumeFee})', 'Store di perangkat');

    // BB-17, BB-18, BB-19
    s = await fresh(login: 'aulia');
    Order baru() => s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: false,
    );
    final o17 = baru();
    await expectError('BB-17', 'Berat harus 0,5 sampai 50 kg.', 'Store di perangkat', () async => s.weigh(o17, 0.4));
    await expectError('BB-18', 'Berat harus 0,5 sampai 50 kg.', 'Store di perangkat', () async => s.weigh(o17, 51));
    final o19a = baru();
    final o19b = baru();
    s.weigh(o19a, 0.5);
    s.weigh(o19b, 50);
    record('BB-19', o19a.stage == Stage.diterima && o19b.stage == Stage.diterima, '0,5 kg dan 50 kg diterima, tagihan Rp${o19a.total} dan Rp${o19b.total}', 'Store di perangkat');

    // BB-20
    final o20 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: true,
      courierDelivery: true,
    );
    await expectError('BB-20', 'Pesanan ini tidak menunggu timbangan.', 'Store di perangkat', () async => s.weigh(o20, 3));

    // BB-21
    final o21 = baru();
    s.weigh(o21, 3);
    await expectError('BB-21', 'Pilih mesin cuci yang sedang kosong.', 'Store di perangkat', () async => s.advance(o21, machineId: 'w4'));

    // BB-22
    final cuci = s.freeMachines(MachineType.washer).first.id;
    s.advance(o21, machineId: cuci);
    await expectError('BB-22', 'Pilih pengering yang sedang kosong.', 'Store di perangkat', () async => s.advance(o21, machineId: 'd3'));

    // BB-23
    s = await fresh(login: 'aulia');
    final hasilDurasi = <String>[];
    var durasiOk = true;
    for (final menit in [20, 30, 45, 60]) {
      final o = s.createOrder(
        service: ServiceType.reguler,
        perfume: Perfume.sakura,
        note: '',
        courierPickup: false,
        courierDelivery: false,
      );
      s.weigh(o, 2);
      final m = s.freeMachines(MachineType.washer).first.id;
      s.advance(o, machineId: m, minutes: menit);
      final selisih = o.machineEndsAt!.difference(s.now()).inSeconds;
      hasilDurasi.add('$menit menit -> sisa $selisih detik');
      if ((selisih - menit * 60).abs() > 3) durasiOk = false;
    }
    record('BB-23', durasiOk, hasilDurasi.join('; '), 'Store di perangkat');

    // BB-24
    s = await fresh(login: 'aulia');
    final sebelum = s.data.detergentLiters;
    final o24 = baru();
    s.weigh(o24, 4);
    final washer24 = s.freeMachines(MachineType.washer).first.id;
    s.advance(o24, machineId: washer24);
    final sesudah = s.data.detergentLiters;
    record(
      'BB-24',
      (sebelum - sesudah - 0.12).abs() < 0.0001,
      'deterjen ${sebelum.toStringAsFixed(2)} L menjadi ${sesudah.toStringAsFixed(2)} L',
      'Store di perangkat',
    );

    // BB-25
    await expectError('BB-25', 'Isi 1 sampai 500 liter.', 'Store di perangkat', () async => s.addDetergent(0));
    await expectError('BB-25', 'Isi 1 sampai 500 liter.', 'Store di perangkat', () async => s.addDetergent(501));
    final stokAwal = s.data.detergentLiters;
    s.addDetergent(1);
    record('BB-25', s.data.detergentLiters == stokAwal + 1, 'penambahan 0 dan 501 L ditolak; 1 L diterima (${stokAwal.toStringAsFixed(2)} -> ${s.data.detergentLiters.toStringAsFixed(2)} L)', 'Store di perangkat');
    // Pesan berbunyi "1 sampai 500 liter", tetapi syarat kode hanya liters > 0.
    final stokSebelumSetengah = s.data.detergentLiters;
    s.addDetergent(0.5);
    print('TEMUAN|pesan_deterjen|pesan "Isi 1 sampai 500 liter." tetapi addDetergent(0.5) diterima: stok ${stokSebelumSetengah.toStringAsFixed(2)} -> ${s.data.detergentLiters.toStringAsFixed(2)} L');

    // BB-26, BB-27, BB-28, BB-29, BB-30
    final o26 = baru();
    s.weigh(o26, 2);
    await expectError('BB-26', 'Pilih foto bukti pembayaran dulu.', 'Store di perangkat', () async => s.submitProof(o26, PayMethod.transfer, null));
    s.submitProof(o26, PayMethod.transfer, '/tmp/bukti-uji.jpg');
    final notifKasir = s.data.notices.where((n) => n.userId == 'c1' && n.orderId == o26.id).length;
    record('BB-27', o26.payStatus == PayStatus.menunggu && notifKasir > 0, 'status menunggu verifikasi, notifikasi kasir: $notifKasir', 'Store di perangkat');
    await expectError('BB-28', 'Tuliskan alasan penolakan.', 'Store di perangkat', () async => s.rejectPayment(o26, '   '));
    s.rejectPayment(o26, 'Nominal tidak sesuai');
    record('BB-29', o26.payStatus == PayStatus.ditolak && o26.rejectReason == 'Nominal tidak sesuai', 'status ditolak, alasan tersimpan', 'Store di perangkat');
    s.submitProof(o26, PayMethod.transfer, '/tmp/bukti-uji-2.jpg');
    s.approvePayment(o26);
    record('BB-30', o26.payStatus == PayStatus.lunas && o26.paidAt != null, 'status lunas, waktu bayar ${o26.paidAt}', 'Store di perangkat');

    // BB-31
    s = await fresh(login: 'kasir');
    final ambil = s.data.orders.firstWhere((o) => o.stage == Stage.siap && !o.courierDelivery);
    await expectError('BB-31', 'Bayar saat diantar hanya untuk antar kurir.', 'Store di perangkat', () async => s.chooseCod(ambil));

    // BB-32
    final simpanStatus = ambil.payStatus;
    ambil.payStatus = PayStatus.belum;
    await expectError('BB-32', 'Tagihan belum lunas.', 'Store di perangkat', () async => s.handOver(ambil));
    ambil.payStatus = simpanStatus;

    // BB-33, BB-34, BB-35
    final antar = s.data.orders.firstWhere((o) => o.needsDelivery && o.payStatus != PayStatus.lunas);
    await expectError('BB-33', 'Ambil foto bukti serah terima dulu.', 'Store di perangkat', () async => s.confirmDelivery(antar, photoPath: null));
    await expectError('BB-34', 'Terima pembayaran tunai sebelum menyerahkan.', 'Store di perangkat', () async => s.confirmDelivery(antar, photoPath: '/tmp/serah-uji.jpg'));
    antar.payStatus = PayStatus.menunggu;
    await expectError('BB-35', 'Bukti transfer masih diperiksa kasir.', 'Store di perangkat', () async => s.confirmDelivery(antar, photoPath: '/tmp/serah-uji.jpg', cashReceived: true));

    // BB-36
    s = await fresh(login: 'aulia');
    final o36 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: true,
    );
    s.weigh(o36, 4);
    s.advance(o36, machineId: s.freeMachines(MachineType.washer).first.id);
    s.advance(o36, machineId: s.freeMachines(MachineType.dryer).first.id);
    s.advance(o36, machineId: s.freeMachines(MachineType.iron).first.id);
    s.advance(o36);
    s.receiveCash(o36);
    final poin36 = s.user!.points;
    s.confirmDelivery(o36, photoPath: '/tmp/serah-uji.jpg');
    final tambah = s.user!.points - poin36;
    record('BB-36', tambah == o36.total ~/ 100 && o36.stage == Stage.selesai, 'total Rp${o36.total}, poin +$tambah', 'Store di perangkat');

    // BB-37, BB-38 (pesanan mahasiswa agar notifikasi sampai ke mahasiswa dan kasir)
    final o37 = s.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: true,
    );
    s.weigh(o37, 2);
    s.advance(o37, machineId: s.freeMachines(MachineType.washer).first.id);
    s.advance(o37, machineId: s.freeMachines(MachineType.dryer).first.id);
    s.advance(o37, machineId: s.freeMachines(MachineType.iron).first.id);
    s.advance(o37);
    await expectError('BB-37', 'Tuliskan kendalanya.', 'Store di perangkat', () async => s.reportDeliveryIssue(o37, '   '));
    final notifSebelum = s.data.notices.length;
    s.reportDeliveryIssue(o37, 'Pagar kos terkunci');
    final notifBaru = s.data.notices.length - notifSebelum;
    final keMahasiswa = s.data.notices.where((n) => n.userId == 's1' && n.orderId == o37.id).length;
    final keKasir = s.data.notices.where((n) => n.userId == 'c1' && n.orderId == o37.id && n.body == 'Pagar kos terkunci').length;
    record('BB-38', o37.deliveryIssue == 'Pagar kos terkunci' && notifBaru == 2 && keMahasiswa > 0 && keKasir == 1, 'kendala tersimpan, notifikasi baru: $notifBaru (mahasiswa: $keMahasiswa, kasir: $keKasir)', 'Store di perangkat');

    // BB-39
    final s39 = await fresh();
    await s39.register(
      name: 'Calon KTM',
      phone: '081255554444',
      email: 'calon.ktm@contoh.test',
      password: 'rahasia123',
      address: 'Kos Calon KTM',
      landmark: '',
    );
    final calon = s39.user!;
    final belumVerif = !calon.verified;
    await s39.logout();
    await s39.login('kasir@contoh.test', demoPassword);
    s39.verifyStudent(calon.id);
    final notifKtm = s39.data.notices.where((n) => n.userId == calon.id && n.title.contains('KTM')).length;
    record('BB-39', belumVerif && calon.verified && notifKtm > 0, '${calon.name} terverifikasi, notifikasi: $notifKtm', 'Store di perangkat');

    // BB-40, BB-41
    s = await fresh(login: 'kasir');
    final w40 = s.createWalkIn(
      name: 'Pelanggan Walk In',
      phone: '081234000111',
      address: 'Kos Walk In',
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      weightKg: 2.5,
      courierDelivery: false,
    );
    record('BB-40', w40.stage == Stage.diterima && w40.total == 17500, 'pesanan ${w40.id} langsung diterima, tagihan Rp${w40.total}', 'Store di perangkat');
    await expectError(
      'BB-41',
      'Isi nama dan nomor HP yang valid.',
      'Store di perangkat',
      () async => s.createWalkIn(
        name: 'Nomor Pendek',
        phone: '0812',
        address: '',
        service: ServiceType.reguler,
        perfume: Perfume.sakura,
        note: '',
        weightKg: 2,
        courierDelivery: false,
      ),
    );

    // BB-45, BB-46, BB-47
    s = await fresh(login: 'pemilik');
    final hari = Summary.of(s.data, Period.day, s.now());
    final minggu = Summary.of(s.data, Period.week, s.now());
    final bulan = Summary.of(s.data, Period.month, s.now());
    record(
      'BB-45',
      minggu.paid.length >= hari.paid.length && bulan.paid.length >= minggu.paid.length,
      'hari: ${hari.paid.length} transaksi/Rp${hari.revenue}, 7 hari: ${minggu.paid.length}/Rp${minggu.revenue}, 30 hari: ${bulan.paid.length}/Rp${bulan.revenue}',
      'Store di perangkat',
    );
    final labaAwal = bulan.profit;
    s.addExpense('Uji pengeluaran', 50000);
    final bulanBaru = Summary.of(s.data, Period.month, s.now());
    record('BB-46', labaAwal - bulanBaru.profit == 50000, 'laba Rp$labaAwal menjadi Rp${bulanBaru.profit}', 'Store di perangkat');
    final csv = reportCsv(bulanBaru);
    final baris = '\n'.allMatches(csv).length;
    record('BB-47', csv.startsWith('Tanggal,Kode,Pelanggan') && baris > 0, 'CSV ${baris + 1} baris, header benar', 'Store di perangkat');

    // BB-48, BB-49
    s = await fresh(login: 'pemilik');
    final lama = s.data.orders.firstWhere((o) => o.bill != null && !o.cancelled);
    final totalLama = lama.total;
    s.savePrices(PriceList(regulerPerKg: 7500));
    final o48 = s.data.orders.firstWhere((o) => o.studentId == 's1' && o.isActive);
    record('BB-48', s.data.prices.regulerPerKg == 7500 && lama.total == totalLama, 'tarif baru 7500; tagihan lama ${lama.id} tetap Rp${lama.total}; pesanan aktif ${o48.id} tetap Rp${o48.total}', 'Store di perangkat');
    await expectError('BB-49', 'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.', 'Store di perangkat', () async => s.savePrices(PriceList(regulerPerKg: 0)));
    await expectError('BB-49', 'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.', 'Store di perangkat', () async => s.savePrices(PriceList(studentDiscountPct: 101)));

    // Metrik data seed
    s = await fresh();
    final prefsAwal = await SharedPreferences.getInstance();
    final mentah = prefsAwal.getString('washtrack.data.v1') ?? '';
    print('METRIK|json_data_seed_bytes|${mentah.length}');
    print('METRIK|jumlah_pesanan_seed|${s.data.orders.length}');
    print('METRIK|jumlah_pengguna_seed|${s.data.users.length}');

    // BB-50
    s = await fresh(login: 'aulia');
    final prefs = await SharedPreferences.getInstance();
    final sesi = prefs.getString('washtrack.session');
    final s50 = Store();
    await s50.load();
    record('BB-50', s50.user?.id == 's1', 'kunci sesi "$sesi", Store baru memuat ${s50.user?.name}', 'Store baru dari preferensi yang sama');
  });

  testWidgets('verifikasi formulir dan pemindai', (tester) async {
    // BB-04
    var prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    var store = Store();
    await store.load();
    await store.finishOnboarding();
    await tester.pumpWidget(WashTrackApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daftar sebagai mahasiswa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();
    final wajib = find.text('Wajib diisi');
    record('BB-04', wajib.evaluate().length >= 3, 'pesan "Wajib diisi" muncul ${wajib.evaluate().length} kali', 'UI: formulir pendaftaran');

    // BB-01, BB-02, BB-03 lewat antarmuka login
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    store = Store();
    await store.load();
    await store.finishOnboarding();
    await tester.pumpWidget(WashTrackApp(store: store));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'aulia@contoh.test');
    await tester.enterText(find.byType(TextFormField).at(1), 'salah-sekali');
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();
    record('BB-02', find.text('Nomor/email atau kata sandi salah.').evaluate().isNotEmpty, 'teks "Nomor/email atau kata sandi salah." tampil di layar', 'UI: layar login');

    await tester.enterText(find.byType(TextFormField).at(1), demoPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();
    record('BB-01', find.text('Halo, Aulia').evaluate().isNotEmpty || find.textContaining('Aulia').evaluate().isNotEmpty, 'masuk ke beranda mahasiswa', 'UI: layar login');

    // BB-42, BB-43 lewat isian kode manual di layar pindai
    String? dipanggil;
    final idBenar = store.data.orders.last.id;
    await tester.pumpWidget(
      WashTrackApp(store: store),
    );
    await tester.pumpAndSettle();
    // buka layar pindai langsung dari akar aplikasi
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const ScanScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'WT-000000-999');
    await tester.tap(find.text('Buka pesanan'));
    await tester.pump(const Duration(milliseconds: 500));
    record('BB-43', find.textContaining('tidak ditemukan').evaluate().isNotEmpty, 'pesan "Pesanan "WT-000000-999" tidak ditemukan." tampil', 'UI: layar pindai, isian manual');

    nav.pop();
    await tester.pumpAndSettle();
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: ScanView(onCode: (id) => dipanggil = id)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, idBenar.replaceAll('#', ''));
    await tester.tap(find.text('Buka pesanan'));
    await tester.pump(const Duration(milliseconds: 500));
    record('BB-42', dipanggil == idBenar, 'kode $idBenar dikenali, pesanan ditemukan', 'UI: layar pindai, isian manual');

    print('RINGKASAN|$lulus lulus|$gagal gagal');
  });
}
