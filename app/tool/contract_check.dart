// Uji kontrak: data /api/sync dari server harus terbaca oleh model domain aplikasi.
// Dart murni (domain.dart tidak bergantung Flutter):  dart run tool/contract_check.dart http://localhost:8080
import 'dart:convert';
import 'dart:io';

import '../lib/domain.dart';

Future<Map<String, dynamic>> call(HttpClient c, String base, String method, String path, {Map? body, String? token}) async {
  final req = await c.openUrl(method, Uri.parse('$base$path'));
  req.headers.contentType = ContentType.json;
  if (token != null) req.headers.set('authorization', 'Bearer $token');
  if (body != null) req.write(jsonEncode(body));
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  if (res.statusCode >= 300) throw StateError('$method $path -> ${res.statusCode} $text');
  return text.isEmpty ? {} : jsonDecode(text) as Map<String, dynamic>;
}

Future<void> main(List<String> args) async {
  final base = args.isNotEmpty ? args.first : 'http://localhost:8080';
  final c = HttpClient();
  var failures = 0;
  for (final email in ['aulia@contoh.test', 'kasir@contoh.test', 'kurir@contoh.test', 'pemilik@contoh.test']) {
    final login = await call(c, base, 'POST', '/api/auth/login', body: {'login': email, 'password': 'washtrack123'});
    final token = login['accessToken'] as String;
    final j = await call(c, base, 'GET', '/api/sync', token: token);
    try {
      final users = (j['users'] as List).map((e) => User.fromJson({'passwordHash': '', ...(e as Map<String, dynamic>)})).toList();
      final orders = (j['orders'] as List).map((e) => Order.fromJson(e as Map<String, dynamic>)).toList();
      final machines = (j['machines'] as List).map((e) => Machine.fromJson(e as Map<String, dynamic>)).toList();
      final notices = (j['notices'] as List).map((e) => Notice.fromJson(e as Map<String, dynamic>)).toList();
      final expenses = (j['expenses'] as List).map((e) => Expense.fromJson(e as Map<String, dynamic>)).toList();
      final prices = PriceList.fromJson(j['prices'] as Map<String, dynamic>);
      final paid = orders.where((o) => o.bill != null).length;
      print('OK  $email: ${users.length} pengguna, ${orders.length} pesanan ($paid bertagihan), ${machines.length} mesin, ${notices.length} notifikasi, ${expenses.length} biaya, reguler ${prices.regulerPerKg}/kg');
    } catch (e, s) {
      failures++;
      print('GAGAL $email: $e\n$s');
    }
  }
  c.close();
  exit(failures == 0 ? 0 : 1);
}
