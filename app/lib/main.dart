import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth.dart';
import 'cashier.dart';
import 'courier.dart';
import 'domain.dart';
import 'owner.dart';
import 'store.dart';
import 'sync/api_client.dart';
import 'student.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Plus Jakarta Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(WashTrackApp(store: Store(api: kApiUrl.isEmpty ? null : ApiClient(kApiUrl))..load()));
}

class WashTrackApp extends StatefulWidget {
  const WashTrackApp({super.key, required this.store});
  final Store store;

  @override
  State<WashTrackApp> createState() => _WashTrackAppState();
}

class _WashTrackAppState extends State<WashTrackApp> {
  final _navigator = GlobalKey<NavigatorState>();
  Timer? _ticker;
  String? _lastUser;

  @override
  void initState() {
    super.initState();
    if (widget.store.loadState == LoadState.ready) _lastUser = widget.store.user?.id;
    widget.store.addListener(_onSessionChange);
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (widget.store.loadState == LoadState.ready) widget.store.refresh();
    });
  }

  /// Saat akun berganti, tutup semua halaman yang terbuka di atas beranda.
  void _onSessionChange() {
    if (widget.store.loadState != LoadState.ready) return;
    final id = widget.store.user?.id;
    if (id != _lastUser) {
      _lastUser = id;
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.store.removeListener(_onSessionChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    store: widget.store,
    child: MaterialApp(
      title: 'WashTrack',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: _navigator,
      builder: (context, child) =>
          MediaQuery.withClampedTextScaling(maxScaleFactor: 1.4, child: SyncFrame(child: child!)),
      home: const _Root(),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    switch (store.loadState) {
      case LoadState.loading:
        return const SplashScreen();
      case LoadState.failed:
        return const LoadErrorScreen();
      case LoadState.ready:
        if (!store.onboarded) return const OnboardingScreen();
        final user = store.user;
        if (user == null) return const LoginScreen();
        return switch (user.role) {
          Role.student => StudentShell(key: ValueKey(user.id)),
          Role.cashier => CashierShell(key: ValueKey(user.id)),
          Role.courier => CourierShell(key: ValueKey(user.id)),
          Role.owner => OwnerShell(key: ValueKey(user.id)),
        };
    }
  }
}

/// Pita status di atas layar: menampilkan kondisi offline, jumlah perubahan yang menunggu dikirim,
/// dan alasan bila server menolak sebuah perubahan. Hanya muncul pada mode server.
class SyncFrame extends StatelessWidget {
  const SyncFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    if (!store.remote || store.loadState != LoadState.ready || store.user == null) return child;
    final error = store.syncError;
    final String? message = error ??
        (!store.serverOnline
            ? 'Offline. ${store.pendingSync} perubahan akan dikirim saat tersambung.'
            : null);
    if (message == null) return child;
    return Column(
      children: [
        Material(
          color: error != null ? const Color(0xFFFDE7E7) : const Color(0xFFFFF1CC),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(error != null ? Icons.error_outline : Icons.cloud_off, size: 18, color: const Color(0xFF2B1B26)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(message, style: const TextStyle(color: Color(0xFF2B1B26), fontSize: 13)),
                  ),
                  if (error != null) TextButton(onPressed: store.clearSyncError, child: const Text('Tutup')),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
      ],
    );
  }
}
