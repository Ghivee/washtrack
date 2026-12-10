// Menguji SyncEngine: antrean offline tersimpan, tidak hilang saat aplikasi dimulai ulang,
// terkirim berurutan dengan pemetaan ID sementara ke ID server, dan penolakan server dilaporkan.
//   dart tool/sync_engine_check.dart http://localhost:8080
import 'dart:async';
import 'dart:io';

import '../lib/sync/api_client.dart';
import '../lib/sync/sync_engine.dart';

class MemoryStorage implements SyncStorage {
  final data = <String, String>{};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

var _fails = 0;
void check(String name, bool ok, [String detail = '']) {
  if (!ok) _fails++;
  print('${ok ? 'PASS' : 'FAIL'} $name${detail.isEmpty ? '' : ' ($detail)'}');
}

Future<void> main(List<String> args) async {
  final base = args.isNotEmpty ? args.first : 'http://localhost:8080';
  final storage = MemoryStorage();

  final real = ApiClient(base);
  await real.login('aulia@contoh.test', 'washtrack123');

  // 1. Perangkat offline: server tak terjangkau, perintah masuk antrean dan tersimpan.
  final dead = ApiClient('http://127.0.0.1:9')..accessToken = real.accessToken..refreshToken = real.refreshToken;
  Map<String, dynamic>? snap;
  final offline = SyncEngine(api: dead, storage: storage, onSnapshot: (s) => snap = s, onChange: () {});
  await offline.restore();
  await offline.enqueue(Command(
    key: offline.newKey(), method: 'POST', path: '/api/orders', localOrderId: 'WT-LOCAL-001',
    body: {'service': 'express', 'perfume': 'lavender', 'note': 'dibuat saat offline', 'courierPickup': true, 'courierDelivery': true, 'items': {}, 'useVoucher': false},
  ));
  await offline.enqueue(Command(key: offline.newKey(), method: 'POST', path: '/api/orders/WT-LOCAL-001/cancel', body: null));
  await offline.sync();
  check('offline: 2 perintah tertahan di antrean', offline.pending == 2 && !offline.online, 'pending=${offline.pending}');
  check('offline: antrean tersimpan ke penyimpanan', storage.data.containsKey('washtrack.outbox.v1') && storage.data['washtrack.outbox.v1']!.contains('WT-LOCAL-001'));

  // 2. Aplikasi dibuka ulang dan jaringan pulih: mesin baru memulihkan antrean dari penyimpanan.
  final changes = <String>[];
  final online = SyncEngine(api: real, storage: storage, onSnapshot: (s) => snap = s, onChange: () => changes.add('x'));
  await online.restore();
  check('antrean dipulihkan setelah mulai ulang', online.pending == 2);
  await online.sync();
  check('online: antrean terkirim semua', online.pending == 0 && online.online, 'pending=${online.pending}, error=${online.lastError}');
  final orders = (snap!['orders'] as List).cast<Map<String, dynamic>>();
  final mine = orders.where((o) => o['note'] == 'dibuat saat offline').toList();
  check('pesanan offline ada di server dengan ID dari server', mine.isNotEmpty && !(mine.first['id'] as String).contains('LOCAL'), '${mine.isEmpty ? '-' : mine.first['id']}');
  check('ID sementara dipetakan: pembatalan terkirim ke pesanan yang benar', mine.isNotEmpty && mine.first['cancelled'] == true);

  // 3. Server menolak perintah (aturan bisnis): dibuang dan alasan ditampilkan, antrean tidak macet.
  await online.enqueue(Command(key: online.newKey(), method: 'POST', path: '/api/orders/WT-TIDAK-ADA/cancel'));
  await online.sync();
  check('perintah ditolak server tidak memacetkan antrean', online.pending == 0 && online.lastError != null, online.lastError ?? '');

  // 4. Pengiriman ulang dengan Idempotency-Key yang sama tidak menggandakan data.
  final key = online.newKey();
  final body = {'service': 'reguler', 'perfume': 'sakura', 'note': 'idem-$key', 'courierPickup': false, 'courierDelivery': false, 'items': {}, 'useVoucher': false};
  await online.enqueue(Command(key: key, method: 'POST', path: '/api/orders', body: body, localOrderId: 'WT-X'));
  await online.sync();
  await online.enqueue(Command(key: key, method: 'POST', path: '/api/orders', body: body, localOrderId: 'WT-X'));
  await online.sync();
  final dupes = (snap!['orders'] as List).where((o) => (o as Map)['note'] == 'idem-$key').length;
  check('kunci idempotensi sama: hanya satu pesanan', dupes == 1, 'jumlah=$dupes');

  // 5. Foto bukti diunggah dan diunduh kembali sebagai berkas lokal.
  final orderId = mine.first['id'] as String;
  final fresh = (snap!['orders'] as List).cast<Map<String, dynamic>>().firstWhere((o) => o['note'] == 'idem-$key');
  final cashier = ApiClient(base);
  await cashier.login('kasir@contoh.test', 'washtrack123');
  await cashier.request('POST', '/api/orders/${fresh['id']}/weigh', body: {'weightKg': 2});
  // PNG 1x1 valid
  final png = File('${Directory.systemTemp.path}/uji_bukti.png')
    ..writeAsBytesSync(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0x0d, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1f, 0x15, 0xc4, 0x89, 0, 0, 0, 0x0d, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0xf8, 0xff, 0xff, 0x3f, 0, 5, 0xfe, 2, 0xfe, 0xa7, 0x35, 0x81, 0x84, 0, 0, 0, 0, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82]);
  await online.enqueue(Command(key: online.newKey(), method: 'POST', path: '/api/orders/${fresh['id']}/proof', body: {'method': 'transfer'}, photoPath: png.path));
  await online.sync();
  final withProof = (snap!['orders'] as List).cast<Map<String, dynamic>>().firstWhere((o) => o['id'] == fresh['id']);
  final local = withProof['proofPath'] as String?;
  check('foto bukti terunggah dan diunduh sebagai berkas lokal', local != null && !local.startsWith('/uploads/') && File(local).existsSync() && File(local).lengthSync() > 16, '$local');
  print('(catatan: $orderId dipakai sebagai pesanan uji)');

  online.stop();
  print(_fails == 0 ? '\nSemua lulus' : '\n$_fails gagal');
  exit(_fails == 0 ? 0 : 1);
}
