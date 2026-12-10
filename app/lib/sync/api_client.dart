/// Klien REST dan WebSocket untuk server WashTrack. Dart murni (dart:io), tanpa dependensi tambahan,
/// sehingga bisa diuji di luar Flutter (lihat tool/api_client_check.dart).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Alamat server produksi, diatur saat build:  flutter build apk --dart-define=API_URL=https://washtrack.example.com
const kApiUrl = String.fromEnvironment('API_URL');

class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message);

  /// 0 berarti jaringan gagal (tidak ada respons dari server).
  final int status;
  final String code;
  final String message;

  bool get isNetwork => status == 0;
  bool get isAuth => status == 401;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(String baseUrl, {HttpClient? http})
    : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
      _http = (http ?? HttpClient())..connectionTimeout = const Duration(seconds: 10);

  final String baseUrl;
  final HttpClient _http;

  String? accessToken;
  String? refreshToken;

  /// Dipanggil bila refresh token ditolak server, artinya pengguna harus masuk lagi.
  void Function()? onSessionExpired;

  /// Dipanggil setiap kali token berganti (login, refresh) agar pemanggil menyimpannya; refresh token berotasi.
  void Function()? onTokensChanged;

  Future<void>? _refreshing;

  bool get hasSession => refreshToken != null;

  // Autentikasi

  Future<Map<String, dynamic>> login(String login, String password) async =>
      _adopt(await _send('POST', '/api/auth/login', body: {'login': login, 'password': password}, auth: false));

  Future<Map<String, dynamic>> register(Map<String, dynamic> body) async =>
      _adopt(await _send('POST', '/api/auth/register', body: body, auth: false));

  Future<void> resetPassword(String phone, String email, String newPassword) async {
    await _send('POST', '/api/auth/reset-password', body: {'phone': phone, 'email': email, 'newPassword': newPassword}, auth: false);
  }

  Future<void> logout() async {
    final token = refreshToken;
    accessToken = null;
    refreshToken = null;
    if (token == null) return;
    try {
      await _send('POST', '/api/auth/logout', body: {'refreshToken': token}, auth: false);
    } on ApiException {
      // Keluar tetap berlaku di perangkat walau server tidak terjangkau.
    }
  }

  Map<String, dynamic> _adopt(dynamic json) {
    final m = json as Map<String, dynamic>;
    accessToken = m['accessToken'] as String;
    refreshToken = m['refreshToken'] as String;
    onTokensChanged?.call();
    return m;
  }

  // Data

  Future<Map<String, dynamic>> snapshot() async => (await request('GET', '/api/sync')) as Map<String, dynamic>;

  /// Permintaan terautentikasi. Bila access token kedaluwarsa, dilakukan refresh lalu diulang sekali.
  Future<dynamic> request(String method, String path, {Object? body, String? idempotencyKey}) async {
    try {
      return await _send(method, path, body: body, idempotencyKey: idempotencyKey);
    } on ApiException catch (e) {
      if (!e.isAuth || refreshToken == null) rethrow;
      await _refresh();
      return _send(method, path, body: body, idempotencyKey: idempotencyKey);
    }
  }

  Future<void> _refresh() {
    return _refreshing ??= () async {
      try {
        final r = await _send('POST', '/api/auth/refresh', body: {'refreshToken': refreshToken}, auth: false);
        _adopt(r);
      } on ApiException catch (e) {
        if (e.isAuth) {
          accessToken = null;
          refreshToken = null;
          onSessionExpired?.call();
        }
        rethrow;
      } finally {
        _refreshing = null;
      }
    }();
  }

  /// Mengunduh berkas terlindungi (mis. foto bukti bayar) sebagai byte.
  Future<List<int>> download(String path) async {
    Future<List<int>> go() async {
      final req = await _open('GET', path);
      final res = await req.close();
      if (res.statusCode >= 300) {
        await res.drain<void>();
        throw ApiException(res.statusCode, 'download', 'Berkas tidak dapat diunduh.');
      }
      final out = BytesBuilder(copy: false);
      await for (final chunk in res) {
        out.add(chunk);
      }
      return out.takeBytes();
    }

    try {
      return await go();
    } on ApiException catch (e) {
      if (!e.isAuth || refreshToken == null) rethrow;
      await _refresh();
      return go();
    } on SocketException {
      throw const ApiException(0, 'network', 'Tidak dapat terhubung ke server.');
    }
  }

  Future<HttpClientRequest> _open(String method, String path, {bool auth = true}) async {
    final req = await _http.openUrl(method, Uri.parse('$baseUrl$path')).timeout(const Duration(seconds: 15));
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (auth && accessToken != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    return req;
  }

  Future<dynamic> _send(String method, String path, {Object? body, String? idempotencyKey, bool auth = true}) async {
    try {
      final req = await _open(method, path, auth: auth);
      if (idempotencyKey != null) req.headers.set('Idempotency-Key', idempotencyKey);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 30));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 300) {
        var code = 'http_${res.statusCode}';
        var message = 'Permintaan ditolak server (${res.statusCode}).';
        try {
          final err = (jsonDecode(text) as Map<String, dynamic>)['error'] as Map<String, dynamic>;
          code = '${err['code']}';
          message = '${err['message']}';
        } catch (_) {}
        throw ApiException(res.statusCode, code, message);
      }
      return text.isEmpty ? null : jsonDecode(text);
    } on SocketException {
      throw const ApiException(0, 'network', 'Tidak dapat terhubung ke server.');
    } on TimeoutException {
      throw const ApiException(0, 'network', 'Server tidak merespons.');
    } on HandshakeException {
      throw const ApiException(0, 'network', 'Koneksi aman ke server gagal.');
    } on HttpException {
      throw const ApiException(0, 'network', 'Tidak dapat terhubung ke server.');
    }
  }

  // Real-time

  /// Mendengarkan pesan {"type":"changed"} dari server. Tersambung ulang otomatis dengan jeda bertahap.
  /// Mengembalikan fungsi untuk menghentikan.
  void Function() listen({required void Function() onChanged, required void Function(bool connected) onState}) {
    var stopped = false;
    WebSocket? socket;
    var attempt = 0;
    late void Function() retry;

    Future<void> connect() async {
      if (stopped) return;
      try {
        final ws = baseUrl.replaceFirst(RegExp('^http'), 'ws');
        final s = socket = await WebSocket.connect('$ws/ws?token=${Uri.encodeQueryComponent(accessToken ?? '')}')
            .timeout(const Duration(seconds: 10));
        attempt = 0;
        s.listen(
          (event) {
            try {
              final m = jsonDecode(event as String) as Map<String, dynamic>;
              if (m['type'] == 'ready') onState(true);
              if (m['type'] == 'changed') onChanged();
            } catch (_) {}
          },
          onDone: () async {
            onState(false);
            if (s.closeCode == 4401 && refreshToken != null) {
              try {
                await _refresh();
              } on ApiException {
                return;
              }
            }
            retry();
          },
          onError: (_) {},
          cancelOnError: true,
        );
      } catch (_) {
        onState(false);
        retry();
      }
    }

    retry = () {
      if (stopped) return;
      final delay = Duration(seconds: (1 << attempt.clamp(0, 5)).clamp(1, 30));
      attempt++;
      Timer(delay, connect);
    };

    connect();
    return () {
      stopped = true;
      socket?.close();
    };
  }
}
