import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:washtrack/domain.dart';
import 'package:washtrack/orders.dart';
import 'package:washtrack/owner.dart';
import 'package:washtrack/reports.dart';
import 'package:washtrack/seed.dart';
import 'package:washtrack/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 3, 14);
  late Store store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = Store(clock: () => now);
    await store.load();
  });

  Future<void> as(String email) => store.login(email, demoPassword);

  test('siklus penuh: pesan, jemput, timbang, proses, bayar, antar', () async {
    await as('aulia@contoh.test');
    final points = store.user!.points;
    final o = store.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.lavender,
      note: '',
      courierPickup: true,
      courierDelivery: true,
      useVoucher: true,
    );
    expect(store.user!.points, points - 1000);
    expect(() => store.weigh(o, 4), throwsA(isA<ActionError>()), reason: 'belum dijemput');

    await as('kurir@contoh.test');
    store.confirmPickup(o);
    await as('kasir@contoh.test');
    store.weigh(o, 4);
    // 4 x 7000 = 28000, diskon 15% = 4200, parfum 2000, voucher 5000
    expect(o.total, 20800);

    for (final _ in [1, 2, 3, 4]) {
      final next = Stage.values[o.stage.index + 1];
      final type = Store.machineFor(next);
      store.advance(o, machineId: type == null ? null : store.freeMachines(type).first.id);
    }
    expect(o.stage, Stage.siap);
    expect(o.machineId, isNull);

    await as('aulia@contoh.test');
    store.submitProof(o, PayMethod.transfer, '/tmp/bukti.jpg');
    await as('kasir@contoh.test');
    store.rejectPayment(o, 'Nominal kurang');
    expect(o.payStatus, PayStatus.ditolak);
    await as('aulia@contoh.test');
    store.submitProof(o, PayMethod.transfer, '/tmp/bukti2.jpg');
    await as('kasir@contoh.test');
    store.approvePayment(o);

    await as('kurir@contoh.test');
    expect(() => store.confirmDelivery(o, photoPath: null), throwsA(isA<ActionError>()));
    store.confirmDelivery(o, photoPath: '/tmp/pintu.jpg');
    expect(o.stage, Stage.selesai);
    expect(store.userById('s1')!.points, points - 1000 + 208);

    // Data bertahan setelah aplikasi dibuka ulang.
    final reopened = Store(clock: () => now);
    await reopened.load();
    expect(reopened.orderById(o.id)!.total, 20800);
    expect(reopened.orderById(o.id)!.stage, Stage.selesai);
  });

  test('COD wajib diterima sebelum diserahkan', () async {
    await as('kurir@contoh.test');
    final o = store.data.orders.firstWhere((o) => o.needsDelivery && o.payStatus != PayStatus.lunas);
    expect(() => store.confirmDelivery(o, photoPath: 'x'), throwsA(isA<ActionError>()));
    store.confirmDelivery(o, photoPath: 'x', cashReceived: true);
    expect(o.payMethod, PayMethod.cod);
  });

  test('mesin yang terpakai tidak bisa dipilih lagi', () async {
    final o = store.data.orders.firstWhere((o) => o.stage == Stage.dibuat && o.needsWeighing);
    store.weigh(o, 3);
    expect(() => store.advance(o, machineId: 'w4'), throwsA(isA<ActionError>()));
    expect(() => store.advance(o, machineId: 'd1'), throwsA(isA<ActionError>()));
  });

  test('login, daftar, dan atur ulang sandi', () async {
    expect(() => store.login('aulia@contoh.test', 'salah'), throwsA(isA<ActionError>()));
    await store.login('+62 812 3456 7890', demoPassword);
    expect(store.user!.id, 's1');
    await store.register(
      name: 'Budi',
      phone: '081299990000',
      email: 'budi@contoh.test',
      password: 'sandibaru1',
      address: 'Kost A',
      landmark: 'Depan',
    );
    expect(store.user!.verified, isFalse);
    expect(
      () => store.resetPassword('081200000001', 'budi@contoh.test', 'abcdefgh'),
      throwsA(isA<ActionError>()),
    );
  });

  test('PDF nota, label, dan laporan bisa dibuat', () async {
    final o = store.data.orders.firstWhere((o) => o.bill != null);
    expect((await receiptPdf(o)).length, greaterThan(500));
    expect((await labelPdf(o)).length, greaterThan(500));
    expect((await reportPdf(Summary.of(store.data, Period.month, now))).length, greaterThan(500));
  });

  test('data rusak menampilkan status gagal dan bisa diatur ulang', () async {
    SharedPreferences.setMockInitialValues({'washtrack.data.v1': '{rusak'});
    final broken = Store(clock: () => now);
    final previous = FlutterError.onError;
    FlutterError.onError = (_) {};
    await broken.load();
    FlutterError.onError = previous;
    expect(broken.loadState, LoadState.failed);
    await broken.resetData();
    expect(broken.loadState, LoadState.ready);
  });

  test('kurir tidak bisa menyerahkan saat bukti masih diperiksa', () async {
    final o = store.data.orders.firstWhere((o) => o.needsDelivery);
    await as('aulia@contoh.test');
    store.submitProof(o, PayMethod.transfer, 'x');
    expect(() => store.confirmDelivery(o, photoPath: 'y', cashReceived: true), throwsA(isA<ActionError>()));
  });

  test('ID pesanan unik dan laporan konsisten', () {
    final ids = store.data.orders.map((o) => o.id).toSet();
    expect(ids.length, store.data.orders.length);
    final s = Summary.of(store.data, Period.month, now);
    expect(s.revenue, s.paid.fold<int>(0, (a, o) => a + o.total));
    expect(s.profit, s.revenue - s.spent);
    expect(reportCsv(s).split('\n').length, s.paid.length + 1);
  });

  test('batas berat dan penambahan deterjen divalidasi', () async {
    await as('aulia@contoh.test');
    final o1 = store.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: false,
    );
    final o2 = store.createOrder(
      service: ServiceType.reguler,
      perfume: Perfume.sakura,
      note: '',
      courierPickup: false,
      courierDelivery: false,
    );

    await as('kasir@contoh.test');
    expect(() => store.weigh(o1, 0.4), throwsA(isA<ActionError>()));
    expect(() => store.weigh(o1, 51), throwsA(isA<ActionError>()));
    store.weigh(o1, 0.5);
    expect(o1.stage, Stage.diterima);

    store.weigh(o2, 50);
    expect(o2.stage, Stage.diterima);

    final before = store.data.detergentLiters;
    for (final invalid in [0.0, 0.5, 501.0]) {
      expect(() => store.addDetergent(invalid), throwsA(isA<ActionError>()));
    }
    store.addDetergent(1);
    store.addDetergent(500);
    expect(store.data.detergentLiters, before + 501);
  });
}
