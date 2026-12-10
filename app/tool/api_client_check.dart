// Menguji ApiClient (kode yang sama dipakai aplikasi) terhadap server yang berjalan.
//   dart tool/api_client_check.dart http://localhost:8080
import 'dart:async';
import 'dart:io';

import '../lib/sync/api_client.dart';

var _fails = 0;
void check(String name, bool ok, [String detail = '']) {
  if (!ok) _fails++;
  print('${ok ? 'PASS' : 'FAIL'} $name${detail.isEmpty ? '' : ' ($detail)'}');
}

Future<void> main(List<String> args) async {
  final base = args.isNotEmpty ? args.first : 'http://localhost:8080';

  final student = ApiClient(base);
  final cashier = ApiClient(base);
  await student.login('aulia@contoh.test', 'washtrack123');
  await cashier.login('kasir@contoh.test', 'washtrack123');
  check('login mendapat access dan refresh token', student.accessToken != null && student.refreshToken != null);

  try {
    await ApiClient(base).login('aulia@contoh.test', 'salah-sandi');
    check('sandi salah ditolak', false);
  } on ApiException catch (e) {
    check('sandi salah ditolak dengan 401 dan pesan Indonesia', e.status == 401 && e.message.isNotEmpty, e.message);
  }

  // Real-time: kasir mendengarkan, mahasiswa membuat pesanan.
  final changed = Completer<void>();
  final stop = cashier.listen(onChanged: () { if (!changed.isCompleted) changed.complete(); }, onState: (_) {});
  await Future<void>.delayed(const Duration(milliseconds: 600));

  final key = 'uji-${DateTime.now().microsecondsSinceEpoch}';
  final body = {'service': 'reguler', 'perfume': 'sakura', 'note': 'uji klien Dart', 'courierPickup': true, 'courierDelivery': true, 'items': {}, 'useVoucher': false};
  final a = await student.request('POST', '/api/orders', body: body, idempotencyKey: key) as Map<String, dynamic>;
  final b = await student.request('POST', '/api/orders', body: body, idempotencyKey: key) as Map<String, dynamic>;
  check('Idempotency-Key: pengulangan tidak membuat pesanan ganda', a['id'] == b['id'], '${a['id']}');

  await changed.future.timeout(const Duration(seconds: 3), onTimeout: () => check('kasir menerima pesan real-time', false));
  check('kasir menerima pesan real-time "changed"', changed.isCompleted);

  // Token kedaluwarsa: rusak sengaja access token, klien harus refresh otomatis.
  student.accessToken = 'rusak';
  final snap = await student.snapshot();
  check('access token rusak -> refresh otomatis -> data tetap terbaca', (snap['orders'] as List).isNotEmpty);

  // Aturan bisnis server diteruskan sebagai ApiException.
  try {
    await cashier.request('POST', '/api/orders/${a['id']}/weigh', body: {'weightKg': 0.4});
    check('berat 0,4 kg ditolak', false);
  } on ApiException catch (e) {
    check('berat 0,4 kg ditolak server', e.status >= 400 && e.status < 500, e.message);
  }

  // RBAC: mahasiswa tidak boleh menimbang.
  try {
    await student.request('POST', '/api/orders/${a['id']}/weigh', body: {'weightKg': 2});
    check('RBAC: mahasiswa tidak boleh menimbang', false);
  } on ApiException catch (e) {
    check('RBAC: mahasiswa tidak boleh menimbang', e.status == 403, '${e.status}');
  }

  // Jaringan putus: alamat tak terjangkau memberi ApiException status 0.
  try {
    await ApiClient('http://127.0.0.1:9').login('x@y.z', 'abc');
    check('jaringan putus dikenali', false);
  } on ApiException catch (e) {
    check('jaringan putus dikenali (status 0)', e.isNetwork);
  }

  // Logout mencabut refresh token.
  final rt = student.refreshToken!;
  await student.logout();
  final probe = ApiClient(base)..refreshToken = rt;
  try {
    await probe.request('GET', '/api/me');
    check('refresh token dicabut setelah logout', false);
  } on ApiException catch (e) {
    check('refresh token dicabut setelah logout', e.status == 401);
  }

  stop();
  print(_fails == 0 ? '\nSemua lulus' : '\n$_fails gagal');
  exit(_fails == 0 ? 0 : 1);
}
