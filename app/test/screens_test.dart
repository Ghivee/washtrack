import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:washtrack/auth.dart';
import 'package:washtrack/cashier.dart';
import 'package:washtrack/courier.dart';
import 'package:washtrack/domain.dart';
import 'package:washtrack/info.dart';
import 'package:washtrack/orders.dart';
import 'package:washtrack/owner.dart';
import 'package:washtrack/seed.dart';
import 'package:washtrack/store.dart';
import 'package:washtrack/student.dart';
import 'package:washtrack/theme.dart';

final now = DateTime(2026, 12, 3, 14);

Future<void> loadFonts() async {
  Future<void> font(String family, String path) async {
    final bytes = File(path).readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }

  final sdk = Platform.environment['FLUTTER_ROOT']!;
  await font(fontFamily, 'assets/fonts/PlusJakartaSans.ttf');
  await font('MaterialIcons', '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
}

class Case {
  const Case(this.name, this.email, this.build, {this.tab});
  final String name;
  final String? email;
  final Widget Function(Store) build;
  final String? tab;
}

Order pick(Store s, bool Function(Order) f) => s.data.orders.lastWhere(f);

final cases = <Case>[
  Case('onboarding', null, (_) => const OnboardingScreen()),
  Case('login', null, (_) => const LoginScreen()),
  Case('register', null, (_) => const RegisterScreen()),
  Case('forgot', null, (_) => const ForgotPasswordScreen()),
  Case('splash', null, (_) => const SplashScreen()),
  for (final tab in ['Beranda', 'Pesanan', 'Notifikasi', 'Profil'])
    Case('student_$tab', 'aulia', (_) => const StudentShell(), tab: tab),
  Case('student_create', 'aulia', (_) => const CreateOrderScreen()),
  Case(
    'student_track',
    'aulia',
    (s) => StudentOrderScreen(pick(s, (o) => o.studentId == 's1' && o.isActive).id),
  ),
  Case('student_pay', 'aulia', (s) => PaymentScreen(pick(s, (o) => o.studentId == 's1' && o.isActive).id)),
  Case('receipt', 'aulia', (s) => ReceiptScreen(pick(s, (o) => o.studentId == 's1' && !o.isActive).id)),
  Case('points', 'aulia', (_) => const PointsScreen()),
  Case('edit_profile', 'aulia', (_) => const EditProfileScreen()),
  Case('faq', 'aulia', (_) => const FaqScreen()),
  Case('terms', 'aulia', (_) => const TermsScreen()),
  Case('about', 'aulia', (_) => const AboutScreen()),
  for (final tab in ['Antrean', 'Input', 'Bayar', 'Profil'])
    Case('cashier_$tab', 'kasir', (_) => const CashierShell(), tab: tab),
  Case('cashier_weigh', 'kasir', (s) => CashierOrderScreen(pick(s, (o) => o.needsWeighing).id)),
  Case('cashier_process', 'kasir', (s) => CashierOrderScreen(pick(s, (o) => o.stage == Stage.pencucian).id)),
  Case(
    'cashier_ready',
    'kasir',
    (s) => CashierOrderScreen(pick(s, (o) => o.stage == Stage.siap && !o.courierDelivery).id),
  ),
  Case(
    'cashier_verify',
    'kasir',
    (s) => VerifyPaymentScreen(pick(s, (o) => o.payStatus == PayStatus.menunggu).id),
  ),
  Case('cashier_label', 'kasir', (s) => LabelScreen(pick(s, (o) => o.stage == Stage.pencucian).id)),
  Case('machines', 'kasir', (_) => const MachinesScreen()),
  for (final tab in ['Jemput', 'Antar', 'Riwayat'])
    Case('courier_$tab', 'kurir', (_) => const CourierShell(), tab: tab),
  Case('courier_pickup', 'kurir', (s) => CourierTaskScreen(pick(s, (o) => o.needsPickup).id)),
  Case(
    'courier_delivery',
    'kurir',
    (s) => CourierTaskScreen(pick(s, (o) => o.needsDelivery && o.payStatus != PayStatus.lunas).id),
  ),
  for (final tab in ['Dasbor', 'Laporan']) Case('owner_$tab', 'pemilik', (_) => const OwnerShell(), tab: tab),
  Case('owner_prices', 'pemilik', (_) => const PricesScreen()),
];

void main() {
  setUpAll(loadFonts);

  Future<void> show(WidgetTester tester, Case c, Size size, double scale) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = Store(clock: () => now);
    await store.load();
    if (c.email != null) await store.login('${c.email}@contoh.test', demoPassword);
    await tester.pumpWidget(
      AppScope(
        store: store,
        child: MaterialApp(
          theme: buildTheme(),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: c.build(store),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    if (c.tab != null) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(c.tab!)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  /// Gulir sampai bawah agar isi di luar layar ikut diperiksa.
  Future<void> scrollThrough(WidgetTester tester) async {
    final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    if (lists.evaluate().isEmpty) return;
    for (var i = 0; i < 8; i++) {
      await tester.drag(lists.first, const Offset(0, -500), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final c in cases) {
    testWidgets('${c.name}: tampil', (tester) async {
      await show(tester, c, const Size(390, 844), 1);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/${c.name}.png'));
    }, tags: 'shot');

    testWidgets('${c.name}: layar kecil dan teks besar tanpa overflow', (tester) async {
      await show(tester, c, const Size(320, 568), 1.4);
      await scrollThrough(tester);
      expect(tester.takeException(), isNull);
    });

    if (c.name != 'splash') {
      testWidgets('${c.name}: target sentuh', (tester) async {
        final handle = tester.ensureSemantics();
        await show(tester, c, const Size(390, 844), 1);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });

      testWidgets('${c.name}: kontras', (tester) async {
        final handle = tester.ensureSemantics();
        await show(tester, c, const Size(390, 844), 1);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      }, tags: 'contrast');
    }
  }
}
