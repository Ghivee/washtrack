/// Sinkronisasi offline-first: setiap aksi pengguna diterapkan lebih dulu di perangkat (optimistic),
/// dicatat sebagai perintah di antrean (outbox), lalu dikirim berurutan ke REST API dengan Idempotency-Key.
/// Setelah antrean kosong, snapshot dari server menggantikan data lokal (server adalah sumber kebenaran).
/// Dart murni, sehingga dapat diuji di luar Flutter (tool/sync_engine_check.dart).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_client.dart';

/// Satu perintah yang menunggu dikirim ke server.
class Command {
  Command({
    required this.key,
    required this.method,
    required this.path,
    this.body,
    this.photoPath,
    this.photoField = 'photo',
    this.localOrderId,
    this.attempts = 0,
  });

  /// Idempotency-Key; tetap sama saat dikirim ulang sehingga server tidak memproses dua kali.
  final String key;
  final String method;
  String path;
  final Map<String, dynamic>? body;
  final String? photoPath;
  final String photoField;

  /// Untuk pembuatan pesanan: ID sementara di perangkat, diganti ID dari server setelah terkirim.
  final String? localOrderId;
  int attempts;

  Map<String, dynamic> toJson() => {
    'key': key,
    'method': method,
    'path': path,
    'body': body,
    'photoPath': photoPath,
    'photoField': photoField,
    'localOrderId': localOrderId,
    'attempts': attempts,
  };

  factory Command.fromJson(Map<String, dynamic> j) => Command(
    key: j['key'] as String,
    method: j['method'] as String,
    path: j['path'] as String,
    body: (j['body'] as Map?)?.cast<String, dynamic>(),
    photoPath: j['photoPath'] as String?,
    photoField: (j['photoField'] as String?) ?? 'photo',
    localOrderId: j['localOrderId'] as String?,
    attempts: (j['attempts'] as int?) ?? 0,
  );
}

abstract class SyncStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SyncEngine {
  SyncEngine({
    required this.api,
    required this.storage,
    required this.onSnapshot,
    required this.onChange,
    this.cacheDir,
    this.storageKey = 'washtrack.outbox.v1',
  });

  final ApiClient api;
  final SyncStorage storage;
  final String storageKey;

  /// Folder untuk menyimpan foto yang diunduh dari server; bawaan: folder sementara aplikasi.
  final Directory? cacheDir;

  /// Menerima snapshot server (foto sudah dijadikan berkas lokal).
  final FutureOr<void> Function(Map<String, dynamic> snapshot) onSnapshot;

  /// Dipanggil saat status sinkronisasi (online, antrean, pesan galat) berubah.
  final void Function() onChange;

  final List<Command> queue = [];
  bool online = true;
  bool realtime = false;
  bool syncing = false;
  String? lastError;

  Future<void>? _run;
  bool _again = false;
  bool _stopped = false;
  Timer? _timer;
  void Function()? _stopListening;
  int _seq = 0;
  final Map<String, String> _idMap = {};

  int get pending => queue.length;

  /// ID dari server untuk pesanan yang tadinya hanya punya ID sementara di perangkat.
  String? serverIdFor(String localId) => _idMap[localId];

  Future<void> restore() async {
    queue.clear();
    final raw = await storage.read(storageKey);
    if (raw == null) return;
    try {
      for (final e in jsonDecode(raw) as List) {
        queue.add(Command.fromJson(e as Map<String, dynamic>));
      }
    } catch (_) {
      queue.clear();
    }
  }

  Future<void> _save() => storage.write(storageKey, jsonEncode(queue.map((c) => c.toJson()).toList()));

  String newKey() => 'wt-${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

  /// Mulai mendengarkan server dan mengulang pengiriman secara berkala.
  void start() {
    _stopped = false;
    _stopListening?.call();
    _stopListening = api.listen(
      onChanged: () => unawaited(sync()),
      onState: (c) {
        final reconnected = c && !realtime;
        realtime = c;
        onChange();
        if (reconnected) unawaited(sync());
      },
    );
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (queue.isNotEmpty || !online) unawaited(sync());
    });
    unawaited(sync());
  }

  void stop() {
    _stopped = true;
    _stopListening?.call();
    _stopListening = null;
    _timer?.cancel();
    realtime = false;
  }

  Future<void> enqueue(Command c) async {
    queue.add(c);
    await _save();
    onChange();
    unawaited(sync());
  }

  Future<void> clear() async {
    queue.clear();
    lastError = null;
    await _save();
  }

  /// Kirim antrean lalu ambil snapshot. Aman dipanggil berulang; panggilan bersamaan digabung dan
  /// menunggu putaran yang sedang berjalan (ditambah satu putaran lagi bila ada perubahan di tengah jalan).
  Future<void> sync() {
    if (_stopped) return Future.value();
    final running = _run;
    if (running != null) {
      _again = true;
      return running;
    }
    return _run = _runLoop().whenComplete(() => _run = null);
  }

  Future<void> _runLoop() async {
    syncing = true;
    onChange();
    try {
      do {
        _again = false;
        final ok = await _flush();
        if (!ok) break;
        await _pull();
      } while (_again && !_stopped);
    } finally {
      syncing = false;
      onChange();
    }
  }

  /// Mengirim antrean berurutan. false bila berhenti karena jaringan atau sesi habis.
  Future<bool> _flush() async {
    while (queue.isNotEmpty) {
      final c = queue.first;
      _idMap.forEach((local, server) => c.path = c.path.replaceAll('/orders/$local', '/orders/$server'));
      try {
        final response = await api.request(c.method, c.path, body: await _bodyFor(c), idempotencyKey: c.key);
        _remapIds(c, response);
        queue.removeAt(0);
        await _save();
        online = true;
        onChange();
      } on ApiException catch (e) {
        if (e.isNetwork) {
          online = false;
          return false;
        }
        if (e.isAuth) return false;
        if (e.status >= 500 && ++c.attempts < 4) {
          await _save();
          return false;
        }
        // Server menolak (aturan bisnis atau data usang): buang perintah, tampilkan alasan, lalu ikuti data server.
        queue.removeAt(0);
        lastError = e.message;
        await _save();
        onChange();
      }
    }
    return true;
  }

  Future<Object?> _bodyFor(Command c) async {
    final body = c.body == null ? null : Map<String, dynamic>.of(c.body!);
    final photo = c.photoPath;
    if (photo != null && body != null) {
      try {
        final f = File(photo);
        if (await f.exists()) body[c.photoField] = base64Encode(await f.readAsBytes());
      } catch (_) {}
    }
    return body;
  }

  /// Pesanan baru diberi ID oleh server. Perintah berikutnya yang memakai ID sementara dialihkan ke ID server.
  void _remapIds(Command c, Object? response) {
    final local = c.localOrderId;
    if (local == null || response is! Map<String, dynamic>) return;
    final serverId = response['id'];
    if (serverId is! String || serverId == local) return;
    _idMap[local] = serverId;
    for (final other in queue.skip(1)) {
      other.path = other.path.replaceAll('/orders/$local', '/orders/$serverId');
    }
  }

  Future<void> _pull() async {
    try {
      final snap = await api.snapshot();
      await _localizePhotos(snap);
      await onSnapshot(snap);
      online = true;
    } on ApiException catch (e) {
      if (e.isNetwork) online = false;
    }
  }

  Future<void> _localizePhotos(Map<String, dynamic> snap) async {
    final dir = cacheDir ?? Directory('${Directory.systemTemp.path}/washtrack_foto');
    for (final o in (snap['orders'] as List).cast<Map<String, dynamic>>()) {
      for (final field in ['proofPath', 'deliveryPhotoPath']) {
        final p = o[field];
        if (p is! String || !p.startsWith('/uploads/')) continue;
        final file = File('${dir.path}/${p.substring('/uploads/'.length)}');
        try {
          if (!await file.exists()) {
            await dir.create(recursive: true);
            await file.writeAsBytes(await api.download(p), flush: true);
          }
          o[field] = file.path;
        } on ApiException {
          o[field] = null;
        } on FileSystemException {
          o[field] = null;
        }
      }
    }
  }
}
