// Menangkap tangkapan layar aplikasi yang benar-benar berjalan di emulator.
// Jalankan: flutter test integration_test/app_shots_test.dart -d emulator-5554
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:washtrack/auth.dart';
import 'package:washtrack/cashier.dart';
import 'package:washtrack/courier.dart';
import 'package:washtrack/domain.dart';
import 'package:washtrack/info.dart';
import 'package:washtrack/main.dart';
import 'package:washtrack/orders.dart';
import 'package:washtrack/owner.dart';
import 'package:washtrack/seed.dart';
import 'package:washtrack/store.dart';
import 'package:washtrack/student.dart';
import 'package:washtrack/sync/api_client.dart';

late IntegrationTestWidgetsFlutterBinding binding;
bool _converted = false;

Future<void> capture(WidgetTester tester, String name) async {
  if (!_converted) {
    await binding.convertFlutterSurfaceToImage();
    await tester.pump(const Duration(milliseconds: 300));
    _converted = true;
  }
  await binding.takeScreenshot(name);
}

Future<Store> freshStore({bool login = false, String email = 'aulia'}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  final store = Store();
  await store.load();
  await store.finishOnboarding();
  if (login) await store.login('$email@contoh.test', demoPassword);
  return store;
}

Order pick(Store s, bool Function(Order) f) => s.data.orders.lastWhere(f);

Future<void> pumpApp(WidgetTester tester, Store store) async {
  await tester.pumpWidget(WashTrackApp(store: store));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> pushScreen(WidgetTester tester, Widget screen) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(navigator.push(MaterialPageRoute(builder: (_) => screen)));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
    warnIfMissed: false,
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void unawaited(Future<void> f) {}

void main() {
  binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => _converted = false);

  testWidgets('splash', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final store = Store();
    await tester.pumpWidget(WashTrackApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));
    await capture(tester, 'ss-01-splash');
  });

  testWidgets('onboarding', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final store = Store();
    await store.load();
    await pumpApp(tester, store);
    await capture(tester, 'ss-02-onboarding');
  });

  testWidgets('login dan turunannya', (tester) async {
    final store = await freshStore();
    await pumpApp(tester, store);
    await capture(tester, 'ss-03-login');
    await pushScreen(tester, const RegisterScreen());
    await capture(tester, 'ss-04-register');
  });

  testWidgets('lupa sandi', (tester) async {
    final store = Store(api: ApiClient('https://washtrack-production.up.railway.app'));
    await store.load();
    await store.finishOnboarding();
    await pumpApp(tester, store);
    await pushScreen(tester, const ForgotPasswordScreen());
    await capture(tester, 'ss-05-lupa-sandi');
  });

  testWidgets('mahasiswa', (tester) async {
    final store = await freshStore(login: true);
    await pumpApp(tester, store);
    await capture(tester, 'ss-06-mahasiswa-beranda');
    await openTab(tester, 'Pesanan');
    await capture(tester, 'ss-07-mahasiswa-pesanan');
    await pushScreen(tester, const CreateOrderScreen());
    await capture(tester, 'ss-08-mahasiswa-buat-pesanan');
  });

  testWidgets('mahasiswa detail', (tester) async {
    final store = await freshStore(login: true);
    await pumpApp(tester, store);
    final active = pick(store, (o) => o.studentId == 's1' && o.isActive);
    await pushScreen(tester, StudentOrderScreen(active.id));
    await capture(tester, 'ss-09-mahasiswa-lacak');
    await pushScreen(tester, PaymentScreen(active.id));
    await capture(tester, 'ss-10-mahasiswa-bayar');
  });

  testWidgets('mahasiswa lain', (tester) async {
    final store = await freshStore(login: true);
    await pumpApp(tester, store);
    final done = pick(store, (o) => o.studentId == 's1' && !o.isActive);
    await pushScreen(tester, ReceiptScreen(done.id));
    await capture(tester, 'ss-11-nota-digital');
    await pushScreen(tester, const PointsScreen());
    await capture(tester, 'ss-12-voucher-poin');
    await pushScreen(tester, const EditProfileScreen());
    await capture(tester, 'ss-13-edit-profil');
  });

  testWidgets('mahasiswa info', (tester) async {
    final store = await freshStore(login: true);
    await pumpApp(tester, store);
    await pushScreen(tester, const FaqScreen());
    await capture(tester, 'ss-14-faq');
    final remoteStore = Store(api: ApiClient('https://washtrack-production.up.railway.app'));
    await remoteStore.load();
    await remoteStore.finishOnboarding();
    await pumpApp(tester, remoteStore);
    await pushScreen(tester, const TermsScreen());
    await capture(tester, 'ss-15-ketentuan');
    await pushScreen(tester, const AboutScreen());
    await capture(tester, 'ss-16-tentang');
  });

  testWidgets('mahasiswa tab lain', (tester) async {
    final store = await freshStore(login: true);
    await pumpApp(tester, store);
    await openTab(tester, 'Notifikasi');
    await capture(tester, 'ss-17-notifikasi');
    await openTab(tester, 'Profil');
    await capture(tester, 'ss-18-mahasiswa-profil');
  });

  testWidgets('kasir', (tester) async {
    final store = await freshStore(login: true, email: 'kasir');
    await pumpApp(tester, store);
    await capture(tester, 'ss-19-kasir-antrean');
    final weigh = pick(store, (o) => o.needsWeighing);
    await pushScreen(tester, CashierOrderScreen(weigh.id));
    await capture(tester, 'ss-20-kasir-timbang');
    final process = pick(store, (o) => o.stage == Stage.pencucian);
    await pushScreen(tester, CashierOrderScreen(process.id));
    await capture(tester, 'ss-21-kasir-proses');
    final ready = pick(store, (o) => o.stage == Stage.siap && !o.courierDelivery);
    await pushScreen(tester, CashierOrderScreen(ready.id));
    await capture(tester, 'ss-22-kasir-siap');
    final verify = pick(store, (o) => o.payStatus == PayStatus.menunggu);
    await pushScreen(tester, VerifyPaymentScreen(verify.id));
    await capture(tester, 'ss-23-kasir-verifikasi');
  });

  testWidgets('kasir label', (tester) async {
    final store = await freshStore(login: true, email: 'kasir');
    await pumpApp(tester, store);
    final process = pick(store, (o) => o.stage == Stage.pencucian);
    await pushScreen(tester, LabelScreen(process.id));
    await capture(tester, 'ss-24-kasir-label');
  });

  testWidgets('kasir tab lain', (tester) async {
    final store = await freshStore(login: true, email: 'kasir');
    await pumpApp(tester, store);
    await openTab(tester, 'Input');
    await capture(tester, 'ss-25-kasir-input');
    await openTab(tester, 'Bayar');
    await capture(tester, 'ss-26-kasir-bayar');
    await openTab(tester, 'Profil');
    await capture(tester, 'ss-27-kasir-profil');
  });

  testWidgets('kasir mesin', (tester) async {
    final store = await freshStore(login: true, email: 'kasir');
    await pumpApp(tester, store);
    await pushScreen(tester, const MachinesScreen());
    await capture(tester, 'ss-28-kasir-mesin');
  });

  testWidgets('kurir', (tester) async {
    final store = await freshStore(login: true, email: 'kurir');
    await pumpApp(tester, store);
    await capture(tester, 'ss-29-kurir-jemput');
    final pickup = pick(store, (o) => o.needsPickup);
    await pushScreen(tester, CourierTaskScreen(pickup.id));
    await capture(tester, 'ss-30-kurir-detail-jemput');
  });

  testWidgets('kurir antar', (tester) async {
    final store = await freshStore(login: true, email: 'kurir');
    await pumpApp(tester, store);
    await openTab(tester, 'Antar');
    await capture(tester, 'ss-31-kurir-antar');
    final delivery = pick(store, (o) => o.needsDelivery && o.payStatus != PayStatus.lunas);
    await pushScreen(tester, CourierTaskScreen(delivery.id));
    await capture(tester, 'ss-32-kurir-detail-antar');
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await openTab(tester, 'Riwayat');
    await capture(tester, 'ss-33-kurir-riwayat');
  });

  testWidgets('pemilik', (tester) async {
    final store = await freshStore(login: true, email: 'pemilik');
    await pumpApp(tester, store);
    await capture(tester, 'ss-34-pemilik-dasbor');
    await openTab(tester, 'Laporan');
    await capture(tester, 'ss-35-pemilik-laporan');
    await pushScreen(tester, const PricesScreen());
    await capture(tester, 'ss-36-pemilik-tarif');
  });
}
