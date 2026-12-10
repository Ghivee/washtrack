import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:washtrack/domain.dart';
import 'package:washtrack/main.dart';
import 'package:washtrack/seed.dart';
import 'package:washtrack/store.dart';

void main() {
  late Store store;

  Future<void> start(WidgetTester tester, [String? who]) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'washtrack.onboarded': true});
    store = Store(clock: () => DateTime(2026, 12, 3, 14));
    await store.load();
    if (who != null) await store.login('$who@contoh.test', demoPassword);
    await tester.pumpWidget(WashTrackApp(store: store));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    // Snackbar melayang bisa menutupi tombol berikutnya.
    for (final m in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
      m.removeCurrentSnackBar();
    }
    await tester.pumpAndSettle();
    final lists = find.byWidgetPredicate((w) => w is ListView || w is SingleChildScrollView);
    for (var i = 0; i < 20 && f.evaluate().isEmpty && lists.evaluate().isNotEmpty; i++) {
      await tester.drag(lists.last, const Offset(0, -250), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(f, findsWidgets);
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Finder text(String t) => find.text(t);
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
    matching: find.byType(TextFormField),
  );

  testWidgets('daftar akun baru lewat formulir', (tester) async {
    await start(tester);
    await tap(tester, text('Daftar sebagai mahasiswa'));
    await tap(tester, text('Buat akun'));
    expect(find.text('Wajib diisi'), findsWidgets);
    await tester.enterText(field('Nama lengkap'), 'Budi Baru');
    await tester.enterText(field('Nomor WhatsApp'), '081277778888');
    await tester.enterText(field('Email'), 'budi@contoh.test');
    await tester.enterText(field('Kata sandi baru'), 'Sandi123!');
    await tester.enterText(field('Alamat kos dan nomor kamar'), 'Kost A kamar 1');
    await tester.enterText(field('Patokan untuk kurir'), 'Pagar biru');
    await tap(tester, find.byType(CheckboxListTile));
    await tap(tester, text('Buat akun'));
    expect(store.user?.name, 'Budi Baru');
    expect(text('Halo, Budi'), findsOneWidget);
  });

  testWidgets('lupa sandi, login salah, lalu keluar', (tester) async {
    await start(tester);
    await tap(tester, text('Lupa sandi?'));
    await tester.enterText(field('Nomor WhatsApp'), '081234567890');
    await tester.enterText(field('Email'), 'aulia@contoh.test');
    await tester.enterText(field('Kata sandi baru'), 'sandibaru99');
    await tap(tester, text('Simpan kata sandi'));
    await tester.enterText(field('Nomor WhatsApp atau email'), 'aulia@contoh.test');
    await tester.enterText(field('Kata sandi'), 'salah');
    await tap(tester, text('Masuk'));
    expect(text('Nomor/email atau kata sandi salah.'), findsOneWidget);
    await tester.enterText(field('Kata sandi'), 'sandibaru99');
    await tap(tester, text('Masuk'));
    expect(store.user?.id, 's1');
    await tap(tester, text('Profil'));
    await tap(tester, text('Bantuan'));
    await tap(tester, text('Kapan tagihan terbit?'));
    expect(find.textContaining('Setelah cucian ditimbang'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, text('Keluar'));
    await tap(tester, find.widgetWithText(FilledButton, 'Keluar'));
    expect(store.user, isNull);
  });

  testWidgets('mahasiswa: pesan satuan dengan voucher lalu batalkan', (tester) async {
    await start(tester, 'aulia');
    final before = store.myOrders.length;
    await tap(tester, text('Pesan laundry'));
    await tap(tester, text('Satuan'));
    await tap(tester, find.byTooltip('Tambah Bedcover (Rp25.000)'));
    await tap(tester, find.byType(SwitchListTile));
    await tap(tester, text('Periksa pesanan'));
    await tap(tester, text('Kirim pesanan'));
    expect(store.myOrders.length, before + 1);
    await tap(tester, text('Batalkan pesanan'));
    await tap(tester, find.widgetWithText(FilledButton, 'Batalkan pesanan'));
    expect(store.myOrders.first.cancelled, isTrue);
    expect(store.user!.points, 2450);
  });

  testWidgets('kasir: tolak bukti, verifikasi KTM, input walk-in', (tester) async {
    await start(tester, 'kasir');
    await tap(tester, text('Bayar'));
    await tap(tester, text('Periksa bukti'));
    await tap(tester, text('Tolak bukti'));
    await tester.enterText(find.byType(TextField).last, 'Nominal kurang');
    await tap(tester, find.widgetWithText(FilledButton, 'Tolak'));
    expect(store.data.orders.any((o) => o.payStatus == PayStatus.ditolak), isTrue);

    store.userById('s1')!.verified = false;
    await tap(tester, text('Input'));
    await tap(tester, text('Validasi KTM'));
    await tap(tester, text('Verifikasi KTM'));
    await tap(tester, find.widgetWithText(FilledButton, 'Verifikasi'));
    expect(store.userById('s1')!.verified, isTrue);

    await tap(tester, text('Pesanan baru'));
    final count = store.data.orders.length;
    await tester.enterText(field('Nama lengkap'), 'Tamu');
    await tester.enterText(field('Nomor WhatsApp'), '081200001111');
    await tester.pumpAndSettle();
    await tap(tester, text('Simpan dan buat label'));
    expect(store.data.orders.length, count + 1);
    expect(text('Label kantong'), findsOneWidget);
  });

  testWidgets('pemilik: catat pengeluaran dan ubah tarif', (tester) async {
    await start(tester, 'pemilik');
    await tap(tester, text('Laporan'));
    await tap(tester, text('Catat'));
    await tester.enterText(find.byType(TextField).last, 'Plastik');
    await tap(tester, find.widgetWithText(FilledButton, 'Lanjut'));
    await tester.enterText(find.byType(TextField).last, '50000');
    await tap(tester, find.widgetWithText(FilledButton, 'Simpan'));
    expect(store.data.expenses.last.amount, 50000);
    await tap(tester, text('Profil'));
    await tap(tester, text('Tarif dan rekening'));
    await tester.enterText(field('Kiloan reguler per kg'), '7500');
    await tap(tester, text('Simpan tarif'));
    expect(store.data.prices.regulerPerKg, 7500);
  });
}
