/// State aplikasi dan seluruh aksi pesanan. Disimpan sebagai JSON di perangkat.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'domain.dart';
import 'format.dart';
import 'seed.dart';
import 'sync/api_client.dart';
import 'sync/sync_engine.dart';

/// Kesalahan yang pesannya aman ditampilkan ke pengguna.
class ActionError implements Exception {
  const ActionError(this.message);
  final String message;
  @override
  String toString() => message;
}

String hashPassword(String password) => sha256.convert(utf8.encode('washtrack:$password')).toString();

String normalizePhone(String v) {
  var digits = v.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('62')) digits = '0${digits.substring(2)}';
  return digits;
}

class AppData {
  AppData({
    required this.users,
    required this.orders,
    required this.machines,
    required this.notices,
    required this.expenses,
    required this.prices,
    this.detergentLiters = 12,
  });

  List<User> users;
  List<Order> orders;
  List<Machine> machines;
  List<Notice> notices;
  List<Expense> expenses;
  PriceList prices;
  double detergentLiters;

  Map<String, dynamic> toJson() => {
    'users': users.map((e) => e.toJson()).toList(),
    'orders': orders.map((e) => e.toJson()).toList(),
    'machines': machines.map((e) => e.toJson()).toList(),
    'notices': notices.map((e) => e.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
    'prices': prices.toJson(),
    'detergentLiters': detergentLiters,
  };

  factory AppData.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        (j[key] as List).map((e) => f(e as Map<String, dynamic>)).toList();
    return AppData(
      users: list('users', User.fromJson),
      orders: list('orders', Order.fromJson),
      machines: list('machines', Machine.fromJson),
      notices: list('notices', Notice.fromJson),
      expenses: list('expenses', Expense.fromJson),
      prices: PriceList.fromJson(j['prices']),
      detergentLiters: (j['detergentLiters'] as num).toDouble(),
    );
  }
}

enum LoadState { loading, ready, failed }

class Store extends ChangeNotifier {
  /// [api] diisi berarti mode server (offline-first dengan sinkronisasi); kosong berarti data lokal saja.
  Store({DateTime Function()? clock, this.api}) : now = clock ?? DateTime.now;

  static const _dataKey = 'washtrack.data.v1';
  static const _remoteDataKey = 'washtrack.remote.v1';
  static const _accessKey = 'washtrack.access';
  static const _refreshKey = 'washtrack.refresh';
  static const _sessionKey = 'washtrack.session';
  static const _onboardKey = 'washtrack.onboarded';
  static const detergentPerKg = 0.03;

  final DateTime Function() now;
  final ApiClient? api;
  SyncEngine? _sync;
  LoadState loadState = LoadState.loading;
  late AppData data;
  String? _userId;
  bool onboarded = false;
  SharedPreferences? _prefs;

  User? get user => _userId == null ? null : data.users.where((u) => u.id == _userId).firstOrNull;

  // Status sinkronisasi (mode server)

  bool get remote => api != null;
  int get pendingSync => _sync?.pending ?? 0;
  bool get serverOnline => _sync?.online ?? true;
  bool get realtimeLive => _sync?.realtime ?? false;
  String? get syncError => _sync?.lastError;

  void clearSyncError() {
    _sync?.lastError = null;
    notifyListeners();
  }

  /// Mengambil data terbaru dari server sekarang (tarik untuk menyegarkan).
  Future<void> syncNow() async => _sync?.sync();

  Future<void> load() async {
    loadState = LoadState.loading;
    notifyListeners();
    try {
      final prefs = _prefs = await SharedPreferences.getInstance();
      if (remote) {
        await _loadRemote(prefs);
      } else {
        final raw = prefs.getString(_dataKey);
        data = raw == null ? seedData(now()) : AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        if (raw == null) await _persist();
        _userId = prefs.getString(_sessionKey);
      }
      onboarded = prefs.getBool(_onboardKey) ?? false;
      loadState = LoadState.ready;
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s));
      loadState = LoadState.failed;
    }
    notifyListeners();
  }

  /// Menggambar ulang untuk memperbarui sisa waktu mesin.
  void refresh() => notifyListeners();

  Future<void> resetData() async {
    _sync?.stop();
    await _sync?.clear();
    for (final k in [_dataKey, _remoteDataKey, _sessionKey, _accessKey, _refreshKey]) {
      await _prefs?.remove(k);
    }
    await load();
  }

  Future<void> _persist() async {
    await _prefs?.setString(remote ? _remoteDataKey : _dataKey, jsonEncode(data.toJson()));
  }

  // Mode server

  AppData _emptyData() =>
      AppData(users: [], orders: [], machines: [], notices: [], expenses: [], prices: PriceList());

  Future<void> _loadRemote(SharedPreferences prefs) async {
    final client = api!;
    final raw = prefs.getString(_remoteDataKey);
    try {
      data = raw == null ? _emptyData() : AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      data = _emptyData();
    }
    client
      ..accessToken = prefs.getString(_accessKey)
      ..refreshToken = prefs.getString(_refreshKey)
      ..onTokensChanged = _saveTokens
      ..onSessionExpired = _sessionExpired;
    _userId = client.hasSession ? prefs.getString(_sessionKey) : null;
    final engine = _sync = SyncEngine(
      api: client,
      storage: _PrefsStorage(prefs),
      onSnapshot: _applySnapshot,
      onChange: notifyListeners,
    );
    await engine.restore();
    if (_userId != null) engine.start();
  }

  bool _rememberSession = true;

  void _saveTokens() {
    final prefs = _prefs;
    final client = api;
    if (prefs == null || client == null || !_rememberSession) return;
    final a = client.accessToken;
    final r = client.refreshToken;
    if (a != null) prefs.setString(_accessKey, a);
    if (r != null) prefs.setString(_refreshKey, r);
  }

  void _sessionExpired() {
    _sync?.stop();
    _userId = null;
    _prefs?.remove(_sessionKey);
    _prefs?.remove(_accessKey);
    _prefs?.remove(_refreshKey);
    notifyListeners();
  }

  /// Data dari server menggantikan data lokal (server adalah sumber kebenaran).
  Future<void> _applySnapshot(Map<String, dynamic> snap) async {
    final fixed = {
      ...snap,
      'users': [
        for (final u in snap['users'] as List) {'passwordHash': '', ...(u as Map<String, dynamic>)},
      ],
    };
    data = AppData.fromJson(fixed);
    await _persist();
    notifyListeners();
  }

  /// Menerapkan balasan login/registrasi dari server lalu memuat data pengguna.
  Future<void> _enterSession(Map<String, dynamic> auth, bool remember) async {
    _rememberSession = remember;
    final id = (auth['user'] as Map<String, dynamic>)['id'] as String;
    _sync?.stop();
    if (_userId != id) await _sync?.clear();
    _saveTokens();
    if (!remember) {
      await _prefs?.remove(_accessKey);
      await _prefs?.remove(_refreshKey);
    }
    _userId = id;
    // start() juga mengosongkan _stopped; tanpa itu sync() langsung kembali dan snapshot tidak pernah diambil.
    _sync!.start();
    await _sync!.sync();
    if (user == null) {
      _sync!.stop();
      _userId = null;
      throw const ActionError('Tidak dapat memuat data dari server. Periksa koneksi lalu coba lagi.');
    }
    if (remember) {
      await _prefs?.setString(_sessionKey, id);
    } else {
      await _prefs?.remove(_sessionKey);
    }
    notifyListeners();
  }

  /// Menambah perintah ke antrean sinkronisasi (mode server); tidak berbuat apa-apa pada mode lokal.
  void _push(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? photoPath,
    String? localOrderId,
  }) {
    final engine = _sync;
    if (engine == null) return;
    unawaited(
      engine.enqueue(
        Command(
          key: engine.newKey(),
          method: method,
          path: path,
          body: body,
          photoPath: photoPath,
          localOrderId: localOrderId,
        ),
      ),
    );
  }

  static Map<String, int> _itemsJson(Map<UnitItem, int> items) => {
    for (final e in items.entries)
      if (e.value > 0) e.key.name: e.value,
  };

  void _commit() {
    _persist();
    notifyListeners();
  }

  // Sesi

  Future<void> finishOnboarding() async {
    onboarded = true;
    await _prefs?.setBool(_onboardKey, true);
    notifyListeners();
  }

  User? findByLogin(String login) {
    final l = login.trim().toLowerCase();
    final phone = normalizePhone(l);
    return data.users
        .where((u) => u.email.toLowerCase() == l || (phone.length >= 9 && normalizePhone(u.phone) == phone))
        .firstOrNull;
  }

  Future<void> login(String id, String password, {bool remember = true}) async {
    if (remote) {
      try {
        await _enterSession(await api!.login(id.trim(), password), remember);
      } on ApiException catch (e) {
        throw ActionError(e.message);
      }
      return;
    }
    final u = findByLogin(id);
    if (u == null || u.passwordHash != hashPassword(password)) {
      throw const ActionError('Nomor/email atau kata sandi salah.');
    }
    _userId = u.id;
    if (remember) {
      await _prefs?.setString(_sessionKey, u.id);
    } else {
      await _prefs?.remove(_sessionKey);
    }
    notifyListeners();
  }

  Future<void> logout() async {
    if (remote) {
      // Kirim dulu perubahan yang masih tertahan, lalu cabut sesi di server.
      await _sync?.sync();
      _sync?.stop();
      await api!.logout();
      await _sync?.clear();
      data = _emptyData();
      for (final k in [_remoteDataKey, _accessKey, _refreshKey]) {
        await _prefs?.remove(k);
      }
    }
    _userId = null;
    await _prefs?.remove(_sessionKey);
    notifyListeners();
  }

  Future<void> register({
    required String name,
    required String phone,
    required String email,
    required String password,
    required String address,
    required String landmark,
  }) async {
    if (remote) {
      try {
        await _enterSession(
          await api!.register({
            'name': name.trim(),
            'phone': phone.trim(),
            'email': email.trim(),
            'password': password,
            'address': address.trim(),
            'landmark': landmark.trim(),
          }),
          true,
        );
      } on ApiException catch (e) {
        throw ActionError(e.message);
      }
      return;
    }
    if (findByLogin(email) != null || findByLogin(phone) != null) {
      throw const ActionError('Nomor atau email ini sudah terdaftar.');
    }
    final u = User(
      id: 'u${now().microsecondsSinceEpoch}',
      role: Role.student,
      name: name.trim(),
      phone: phone.trim(),
      email: email.trim(),
      passwordHash: hashPassword(password),
      address: address.trim(),
      landmark: landmark.trim(),
    );
    data.users.add(u);
    _commit();
    await login(u.email, password);
  }

  /// Mode server: pencocokan nomor dan email dilakukan oleh server.
  Future<void> resetPasswordRemote(String phone, String email, String newPassword) async {
    try {
      await api!.resetPassword(phone.trim(), email.trim(), newPassword);
    } on ApiException catch (e) {
      throw ActionError(e.message);
    }
  }

  void resetPassword(String phone, String email, String newPassword) {
    final u = findByLogin(email);
    if (u == null || normalizePhone(u.phone) != normalizePhone(phone)) {
      throw const ActionError('Nomor dan email tidak cocok dengan akun mana pun.');
    }
    u.passwordHash = hashPassword(newPassword);
    _commit();
  }

  void updateProfile({
    required String name,
    required String phone,
    required String email,
    String? address,
    String? landmark,
  }) {
    final u = user!;
    final clash = data.users.any(
      (o) =>
          o.id != u.id &&
          (o.email.toLowerCase() == email.trim().toLowerCase() ||
              normalizePhone(o.phone) == normalizePhone(phone)),
    );
    if (clash) throw const ActionError('Nomor atau email dipakai akun lain.');
    u
      ..name = name.trim()
      ..phone = phone.trim()
      ..email = email.trim()
      ..address = address?.trim() ?? u.address
      ..landmark = landmark?.trim() ?? u.landmark;
    _push(
      'PATCH',
      '/api/me',
      body: {
        'name': u.name,
        'phone': u.phone,
        'email': u.email,
        'address': u.address,
        'landmark': u.landmark,
      },
    );
    _commit();
  }

  void setOnline(bool value) {
    user!.online = value;
    _push('PUT', '/api/me/online', body: {'online': value});
    _commit();
  }

  void verifyStudent(String userId) {
    userById(userId)!.verified = true;
    _notify(
      userId,
      'KTM terverifikasi',
      'Diskon mahasiswa ${data.prices.studentDiscountPct}% aktif untuk akunmu.',
      NoticeKind.status,
    );
    _push('POST', '/api/users/$userId/verify');
    _commit();
  }

  // Query

  User? userById(String? id) => data.users.where((u) => u.id == id).firstOrNull;

  Order? orderById(String id) {
    final key = id.trim().toUpperCase();
    final hit = data.orders.where((o) => o.id.toUpperCase() == key).firstOrNull;
    if (hit != null) return hit;
    // Layar yang masih memegang ID sementara tetap menemukan pesanannya setelah server memberi ID resmi.
    final alias = _sync?.serverIdFor(id.trim());
    return alias == null ? null : data.orders.where((o) => o.id == alias).firstOrNull;
  }

  /// Terbaru lebih dulu.
  List<Order> ordersWhere(bool Function(Order) test) =>
      data.orders.where(test).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<Order> get myOrders => ordersWhere((o) => o.studentId == user?.id);

  List<Notice> get myNotices =>
      data.notices.where((n) => n.userId == user?.id).toList()..sort((a, b) => b.at.compareTo(a.at));

  int get unreadCount => myNotices.where((n) => !n.read).length;

  Machine? machineById(String? id) => data.machines.where((m) => m.id == id).firstOrNull;

  Order? orderOnMachine(String machineId) =>
      data.orders.where((o) => o.isActive && o.machineId == machineId).firstOrNull;

  List<Machine> freeMachines(MachineType type) =>
      data.machines.where((m) => m.type == type && !m.maintenance && orderOnMachine(m.id) == null).toList();

  Bill estimate(Order o, double weightKg) {
    final student = userById(o.studentId);
    return Bill.calculate(
      prices: data.prices,
      service: o.service,
      weightKg: weightKg,
      items: o.items,
      perfume: o.perfume,
      studentDiscount: student?.verified ?? false,
      useVoucher: o.useVoucher,
    );
  }

  // Aksi pesanan

  String _nextId() {
    final t = now();
    final prefix = 'WT-${t.year}${two(t.month)}${two(t.day)}-';
    var max = 0;
    for (final o in data.orders) {
      if (o.id.startsWith(prefix)) {
        final n = int.tryParse(o.id.substring(prefix.length)) ?? 0;
        if (n > max) max = n;
      }
    }
    return '$prefix${(max + 1).toString().padLeft(3, '0')}';
  }

  Order createOrder({
    required ServiceType service,
    required Perfume perfume,
    required String note,
    required bool courierPickup,
    required bool courierDelivery,
    Map<UnitItem, int> items = const {},
    bool useVoucher = false,
  }) {
    final u = user!;
    if (service == ServiceType.satuan && !items.values.any((v) => v > 0)) {
      throw const ActionError('Pilih minimal satu barang satuan.');
    }
    if ((courierPickup || courierDelivery) && u.address.trim().isEmpty) {
      throw const ActionError('Lengkapi alamat kos di profil dulu.');
    }
    if (useVoucher) {
      if (u.points < Bill.voucherPoints) {
        throw const ActionError('Poin belum cukup untuk voucher.');
      }
      u.points -= Bill.voucherPoints;
    }
    final o = Order(
      id: _nextId(),
      studentId: u.id,
      customerName: u.name,
      customerPhone: u.phone,
      address: u.address,
      landmark: u.landmark,
      service: service,
      createdAt: now(),
      items: Map.of(items)..removeWhere((_, v) => v <= 0),
      perfume: perfume,
      note: note.trim(),
      courierPickup: courierPickup,
      courierDelivery: courierDelivery,
      useVoucher: useVoucher,
    );
    data.orders.add(o);
    _notifyRole(
      courierPickup ? Role.courier : Role.cashier,
      courierPickup ? 'Jemputan baru' : 'Pesanan antar sendiri',
      '${o.customerName}, ${o.id}',
      NoticeKind.courier,
      o.id,
    );
    _push(
      'POST',
      '/api/orders',
      localOrderId: o.id,
      body: {
        'service': service.name,
        'perfume': perfume.name,
        'note': o.note,
        'courierPickup': courierPickup,
        'courierDelivery': courierDelivery,
        'items': _itemsJson(items),
        'useVoucher': useVoucher,
      },
    );
    _commit();
    return o;
  }

  /// Pelanggan datang langsung ke kasir: pesanan langsung ditimbang.
  Order createWalkIn({
    required String name,
    required String phone,
    required String address,
    required ServiceType service,
    required Perfume perfume,
    required String note,
    required double weightKg,
    required bool courierDelivery,
    Map<UnitItem, int> items = const {},
  }) {
    if (name.trim().isEmpty || normalizePhone(phone).length < 9) {
      throw const ActionError('Isi nama dan nomor HP yang valid.');
    }
    if (courierDelivery && address.trim().isEmpty) {
      throw const ActionError('Alamat wajib untuk pengantaran kurir.');
    }
    final account = findByLogin(phone);
    final o = Order(
      id: _nextId(),
      studentId: account?.role == Role.student ? account!.id : null,
      customerName: name.trim(),
      customerPhone: phone.trim(),
      address: address.trim(),
      service: service,
      createdAt: now(),
      items: Map.of(items)..removeWhere((_, v) => v <= 0),
      perfume: perfume,
      note: note.trim(),
      courierPickup: false,
      courierDelivery: courierDelivery,
    );
    _applyWeight(o, weightKg);
    data.orders.add(o);
    _push(
      'POST',
      '/api/orders/walk-in',
      localOrderId: o.id,
      body: {
        'name': o.customerName,
        'phone': o.customerPhone,
        'address': o.address,
        'service': service.name,
        'perfume': perfume.name,
        'note': o.note,
        'weightKg': service == ServiceType.satuan ? 0 : weightKg,
        'courierDelivery': courierDelivery,
        'items': _itemsJson(items),
      },
    );
    _commit();
    return o;
  }

  void confirmPickup(Order o) {
    _require(o.needsPickup, 'Pesanan ini tidak menunggu jemputan.');
    o.pickedUp = true;
    _notifyStudent(
      o,
      'Cucian sudah dijemput',
      'Kurir membawa ${o.id} ke outlet untuk ditimbang.',
      NoticeKind.courier,
    );
    _notifyRole(Role.cashier, 'Perlu ditimbang', '${o.customerName}, ${o.id}', NoticeKind.status, o.id);
    _push('POST', '/api/orders/${o.id}/pickup');
    _commit();
  }

  void weigh(Order o, double weightKg) {
    _require(o.needsWeighing, 'Pesanan ini tidak menunggu timbangan.');
    _applyWeight(o, weightKg);
    _push('POST', '/api/orders/${o.id}/weigh', body: {'weightKg': o.service == ServiceType.satuan ? 0 : weightKg});
    _commit();
  }

  void _applyWeight(Order o, double weightKg) {
    if (o.service == ServiceType.satuan) {
      _require(o.items.values.any((v) => v > 0), 'Belum ada barang satuan.');
    } else {
      _require(weightKg >= 0.5 && weightKg <= 50, 'Berat harus 0,5 sampai 50 kg.');
      o.weightKg = weightKg;
    }
    o.bill = estimate(o, weightKg);
    _enter(o, Stage.diterima);
    _notifyStudent(
      o,
      'Tagihan terbit: ${rupiah(o.total)}',
      '${o.quantityLabel} untuk ${o.id}. Bayar lewat halaman pesanan.',
      NoticeKind.bill,
    );
  }

  /// Memindahkan pesanan ke tahap berikutnya di outlet.
  void advance(Order o, {String? machineId, int minutes = 45}) {
    _require(
      o.isActive && o.stage.index >= Stage.diterima.index && o.stage != Stage.siap,
      'Tahap pesanan ini tidak bisa dimajukan dari sini.',
    );
    final next = Stage.values[o.stage.index + 1];
    final needed = machineFor(next);
    if (needed != null) {
      final m = machineById(machineId);
      _require(
        m != null && m.type == needed && !m.maintenance && orderOnMachine(m.id) == null,
        'Pilih ${needed.label.toLowerCase()} yang sedang kosong.',
      );
      o.machineId = m!.id;
      o.machineEndsAt = now().add(Duration(minutes: minutes));
    } else {
      o.machineId = null;
      o.machineEndsAt = null;
    }
    if (next == Stage.pencucian && o.weightKg != null) {
      final left = data.detergentLiters - o.weightKg! * detergentPerKg;
      data.detergentLiters = left < 0 ? 0 : left;
    }
    _enter(o, next);
    _notifyStudent(
      o,
      'Status: ${next.label}',
      next == Stage.siap
          ? '${o.id} selesai dikemas.'
          : '${o.id} sekarang di tahap ${next.label.toLowerCase()}.',
      NoticeKind.status,
    );
    if (next == Stage.siap && o.courierDelivery) {
      _notifyRole(Role.courier, 'Siap diantar', '${o.customerName}, ${o.id}', NoticeKind.courier, o.id);
    }
    _push(
      'POST',
      '/api/orders/${o.id}/advance',
      body: {if (machineId != null && needed != null) 'machineId': machineId, 'minutes': minutes},
    );
    _commit();
  }

  static MachineType? machineFor(Stage s) => switch (s) {
    Stage.pencucian => MachineType.washer,
    Stage.pengeringan => MachineType.dryer,
    Stage.setrika => MachineType.iron,
    _ => null,
  };

  /// Serah terima di outlet untuk pesanan yang diambil sendiri.
  void handOver(Order o) {
    _require(
      o.isActive && o.stage == Stage.siap && !o.courierDelivery,
      'Pesanan ini tidak menunggu diambil.',
    );
    _require(o.payStatus == PayStatus.lunas, 'Tagihan belum lunas.');
    _complete(o);
    _push('POST', '/api/orders/${o.id}/handover');
    _commit();
  }

  void confirmDelivery(Order o, {required String? photoPath, bool cashReceived = false}) {
    _require(o.needsDelivery, 'Pesanan ini tidak menunggu pengantaran.');
    _require(photoPath != null, 'Ambil foto bukti serah terima dulu.');
    _require(o.payStatus != PayStatus.menunggu, 'Bukti transfer masih diperiksa kasir.');
    if (o.payStatus != PayStatus.lunas) {
      _require(cashReceived, 'Terima pembayaran tunai sebelum menyerahkan.');
      _markPaid(o, PayMethod.cod);
    }
    o.deliveryPhotoPath = photoPath;
    o.deliveryIssue = null;
    _complete(o);
    _push(
      'POST',
      '/api/orders/${o.id}/delivery',
      body: {'cashReceived': cashReceived},
      photoPath: photoPath,
    );
    _commit();
  }

  void reportDeliveryIssue(Order o, String issue) {
    _require(issue.trim().isNotEmpty, 'Tuliskan kendalanya.');
    o.deliveryIssue = issue.trim();
    _notifyStudent(o, 'Pengantaran terkendala', issue.trim(), NoticeKind.courier);
    _notifyRole(Role.cashier, 'Kendala antar ${o.id}', issue.trim(), NoticeKind.courier, o.id);
    _push('POST', '/api/orders/${o.id}/delivery-issue', body: {'issue': issue.trim()});
    _commit();
  }

  void cancel(Order o) {
    _require(o.canCancel, 'Pesanan sudah diproses, tidak bisa dibatalkan.');
    o.cancelled = true;
    if (o.useVoucher) userById(o.studentId)?.points += Bill.voucherPoints;
    _push('POST', '/api/orders/${o.id}/cancel');
    _commit();
  }

  // Pembayaran

  void submitProof(Order o, PayMethod method, String? proofPath) {
    _require(o.bill != null && !o.cancelled, 'Tagihan belum terbit.');
    _require(o.payStatus != PayStatus.lunas, 'Tagihan sudah lunas.');
    _require(proofPath != null, 'Pilih foto bukti pembayaran dulu.');
    o
      ..payMethod = method
      ..proofPath = proofPath
      ..rejectReason = null
      ..payStatus = PayStatus.menunggu;
    _notifyRole(
      Role.cashier,
      'Bukti bayar baru',
      '${o.customerName}, ${rupiah(o.total)}',
      NoticeKind.bill,
      o.id,
    );
    _push('POST', '/api/orders/${o.id}/proof', body: {'method': method.name}, photoPath: proofPath);
    _commit();
  }

  void chooseCod(Order o) {
    _require(o.courierDelivery, 'Bayar saat diantar hanya untuk antar kurir.');
    _require(
      o.payStatus == PayStatus.belum || o.payStatus == PayStatus.ditolak,
      'Status pembayaran tidak bisa diubah.',
    );
    o
      ..payMethod = PayMethod.cod
      ..payStatus = PayStatus.belum
      ..rejectReason = null;
    _push('POST', '/api/orders/${o.id}/cod');
    _commit();
  }

  void approvePayment(Order o) {
    _require(o.payStatus == PayStatus.menunggu, 'Tidak ada bukti yang menunggu.');
    _markPaid(o, o.payMethod ?? PayMethod.transfer);
    _push('POST', '/api/orders/${o.id}/payment/approve');
    _commit();
  }

  void rejectPayment(Order o, String reason) {
    _require(o.payStatus == PayStatus.menunggu, 'Tidak ada bukti yang menunggu.');
    _require(reason.trim().isNotEmpty, 'Tuliskan alasan penolakan.');
    o
      ..payStatus = PayStatus.ditolak
      ..rejectReason = reason.trim();
    _notifyStudent(o, 'Bukti bayar ditolak', reason.trim(), NoticeKind.bill);
    _push('POST', '/api/orders/${o.id}/payment/reject', body: {'reason': reason.trim()});
    _commit();
  }

  void receiveCash(Order o) {
    _require(o.bill != null && !o.cancelled, 'Tagihan belum terbit.');
    _require(o.payStatus != PayStatus.lunas, 'Tagihan sudah lunas.');
    _markPaid(o, PayMethod.tunai);
    _push('POST', '/api/orders/${o.id}/payment/cash');
    _commit();
  }

  void _markPaid(Order o, PayMethod method) {
    o
      ..payMethod = method
      ..payStatus = PayStatus.lunas
      ..rejectReason = null
      ..paidAt = now();
    _notifyStudent(
      o,
      'Pembayaran diterima',
      '${rupiah(o.total)} untuk ${o.id} sudah lunas.',
      NoticeKind.bill,
    );
  }

  // Outlet

  void toggleMaintenance(Machine m) {
    _require(orderOnMachine(m.id) == null, 'Mesin sedang dipakai.');
    m.maintenance = !m.maintenance;
    _push('POST', '/api/machines/${m.id}/maintenance');
    _commit();
  }

  void addDetergent(double liters) {
    _require(liters >= 1 && liters <= 500, 'Isi 1 sampai 500 liter.');
    data.detergentLiters += liters;
    _push('POST', '/api/outlet/detergent', body: {'liters': liters});
    _commit();
  }

  void addExpense(String label, int amount) {
    _require(label.trim().isNotEmpty && amount > 0, 'Isi keterangan dan nominal.');
    data.expenses.add(Expense(label.trim(), amount, now()));
    _push('POST', '/api/outlet/expenses', body: {'label': label.trim(), 'amount': amount});
    _commit();
  }

  void savePrices(PriceList p) {
    _require(
      p.regulerPerKg > 0 && p.expressPerKg > 0 && p.studentDiscountPct >= 0 && p.studentDiscountPct <= 100,
      'Tarif harus lebih dari 0 dan diskon 0 sampai 100%.',
    );
    data.prices = p;
    _push('PUT', '/api/outlet/prices', body: p.toJson());
    _commit();
  }

  void markAllRead() {
    for (final n in myNotices) {
      n.read = true;
    }
    _push('POST', '/api/notices/read-all');
    _commit();
  }

  void markRead(Notice n) {
    n.read = true;
    if (n.id != null) _push('POST', '/api/notices/${n.id}/read');
    _commit();
  }

  // Internal

  void _require(bool ok, String message) {
    if (!ok) throw ActionError(message);
  }

  void _enter(Order o, Stage s) {
    o.stage = s;
    o.history.add(StageEvent(s, now()));
  }

  void _complete(Order o) {
    o.machineId = null;
    o.machineEndsAt = null;
    _enter(o, Stage.selesai);
    userById(o.studentId)?.points += o.total ~/ 100;
    _notifyStudent(o, 'Pesanan selesai', '${o.id} sudah diterima. Nota digital tersedia.', NoticeKind.done);
  }

  void _notify(String userId, String title, String body, NoticeKind kind, [String? orderId]) {
    data.notices.add(
      Notice(userId: userId, title: title, body: body, at: now(), kind: kind, orderId: orderId),
    );
  }

  void _notifyStudent(Order o, String title, String body, NoticeKind kind) {
    final id = o.studentId;
    if (id != null) _notify(id, title, body, kind, o.id);
  }

  void _notifyRole(Role role, String title, String body, NoticeKind kind, String orderId) {
    for (final u in data.users.where((u) => u.role == role)) {
      _notify(u.id, title, body, kind, orderId);
    }
  }
}

class _PrefsStorage implements SyncStorage {
  _PrefsStorage(this._prefs);
  final SharedPreferences _prefs;

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await _prefs.setString(key, value);
  }
}

class AppScope extends InheritedNotifier<Store> {
  const AppScope({super.key, required Store store, required super.child}) : super(notifier: store);

  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
