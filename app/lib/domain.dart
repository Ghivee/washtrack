/// Model data dan aturan bisnis WashTrack. Tidak bergantung pada Flutter.
library;

enum Role { student, cashier, courier, owner }

enum ServiceType {
  reguler('Kiloan Reguler', 'Cuci, kering, lipat rapi', Duration(days: 2)),
  express('Kiloan Express', 'Selesai dalam 6 jam', Duration(hours: 6)),
  satuan('Satuan', 'Bedcover, selimut, jaket, sepatu', Duration(days: 3));

  const ServiceType(this.label, this.description, this.duration);
  final String label;
  final String description;
  final Duration duration;
}

enum Stage {
  dibuat('Pesanan Dibuat', 'Dibuat'),
  diterima('Diterima & Ditimbang', 'Diterima'),
  pencucian('Pencucian', 'Cuci'),
  pengeringan('Pengeringan', 'Kering'),
  setrika('Setrika & Lipat', 'Setrika'),
  siap('Siap Diantar / Diambil', 'Siap'),
  selesai('Selesai', 'Selesai');

  const Stage(this.label, this.short);
  final String label;
  final String short;
}

enum PayStatus {
  belum('Belum Lunas'),
  menunggu('Menunggu Verifikasi'),
  lunas('Lunas'),
  ditolak('Bukti Ditolak');

  const PayStatus(this.label);
  final String label;
}

enum PayMethod {
  qris('QRIS'),
  transfer('Transfer Bank'),
  tunai('Tunai di Kasir'),
  cod('Tunai saat Diantar');

  const PayMethod(this.label);
  final String label;
}

enum Perfume {
  sakura('Sakura Breeze'),
  lavender('Lavender Calm'),
  ocean('Ocean Fresh');

  const Perfume(this.label);
  final String label;
}

enum UnitItem {
  bedcover('Bedcover'),
  selimut('Selimut'),
  jaket('Jaket'),
  sepatu('Sepatu');

  const UnitItem(this.label);
  final String label;
}

enum MachineType {
  washer('Mesin Cuci'),
  dryer('Pengering'),
  iron('Meja Setrika');

  const MachineType(this.label);
  final String label;
}

T _byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

class User {
  User({
    required this.id,
    required this.role,
    required this.name,
    required this.phone,
    required this.email,
    required this.passwordHash,
    this.address = '',
    this.landmark = '',
    this.campus = '',
    this.points = 0,
    this.verified = false,
    this.online = true,
  });

  final String id;
  final Role role;
  String name;
  String phone;
  String email;
  String passwordHash;
  String address;
  String landmark;
  String campus;
  int points;

  /// Mahasiswa terverifikasi (KTM sudah dicek kasir) berhak atas diskon.
  bool verified;
  bool online;

  String get firstName => name.trim().split(' ').first;

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.name,
    'name': name,
    'phone': phone,
    'email': email,
    'passwordHash': passwordHash,
    'address': address,
    'landmark': landmark,
    'campus': campus,
    'points': points,
    'verified': verified,
    'online': online,
  };

  factory User.fromJson(Map<String, dynamic> j) => User(
    id: j['id'],
    role: _byName(Role.values, j['role'], Role.student),
    name: j['name'],
    phone: j['phone'],
    email: j['email'],
    passwordHash: j['passwordHash'] ?? '',
    address: j['address'] ?? '',
    landmark: j['landmark'] ?? '',
    campus: j['campus'] ?? '',
    points: j['points'] ?? 0,
    verified: j['verified'] ?? false,
    online: j['online'] ?? true,
  );
}

class PriceList {
  PriceList({
    this.regulerPerKg = 7000,
    this.expressPerKg = 12000,
    this.studentDiscountPct = 15,
    this.premiumPerfume = 2000,
    Map<UnitItem, int>? units,
    this.bankName = 'BCA',
    this.bankAccount = '1234-5678-90',
    this.bankHolder = 'WashTrack Laundry',
  }) : units =
           units ??
           {UnitItem.bedcover: 25000, UnitItem.selimut: 20000, UnitItem.jaket: 15000, UnitItem.sepatu: 25000};

  int regulerPerKg;
  int expressPerKg;
  int studentDiscountPct;
  int premiumPerfume;
  Map<UnitItem, int> units;
  String bankName;
  String bankAccount;
  String bankHolder;

  int perKg(ServiceType s) => s == ServiceType.express ? expressPerKg : regulerPerKg;

  int perfumeFee(Perfume p) => p == Perfume.sakura ? 0 : premiumPerfume;

  Map<String, dynamic> toJson() => {
    'regulerPerKg': regulerPerKg,
    'expressPerKg': expressPerKg,
    'studentDiscountPct': studentDiscountPct,
    'premiumPerfume': premiumPerfume,
    'units': {for (final e in units.entries) e.key.name: e.value},
    'bankName': bankName,
    'bankAccount': bankAccount,
    'bankHolder': bankHolder,
  };

  factory PriceList.fromJson(Map<String, dynamic> j) {
    final p = PriceList(
      regulerPerKg: j['regulerPerKg'],
      expressPerKg: j['expressPerKg'],
      studentDiscountPct: j['studentDiscountPct'],
      premiumPerfume: j['premiumPerfume'],
      bankName: j['bankName'],
      bankAccount: j['bankAccount'],
      bankHolder: j['bankHolder'],
    );
    (j['units'] as Map<String, dynamic>).forEach((k, v) {
      p.units[_byName(UnitItem.values, k, UnitItem.bedcover)] = v as int;
    });
    return p;
  }
}

/// Rincian biaya. Disimpan di pesanan saat ditimbang supaya perubahan tarif
/// tidak mengubah tagihan lama.
class Bill {
  const Bill({
    required this.subtotal,
    required this.discount,
    required this.perfumeFee,
    required this.voucher,
  });

  final int subtotal;
  final int discount;
  final int perfumeFee;
  final int voucher;

  int get total {
    final t = subtotal - discount + perfumeFee - voucher;
    return t < 0 ? 0 : t;
  }

  static const voucherPoints = 1000;
  static const voucherValue = 5000;

  static Bill calculate({
    required PriceList prices,
    required ServiceType service,
    required double weightKg,
    required Map<UnitItem, int> items,
    required Perfume perfume,
    required bool studentDiscount,
    required bool useVoucher,
  }) {
    final subtotal = service == ServiceType.satuan
        ? items.entries.fold<int>(0, (sum, e) => sum + (prices.units[e.key] ?? 0) * e.value)
        : (weightKg * prices.perKg(service)).round();
    final discount = studentDiscount ? (subtotal * prices.studentDiscountPct / 100).round() : 0;
    return Bill(
      subtotal: subtotal,
      discount: discount,
      perfumeFee: prices.perfumeFee(perfume),
      voucher: useVoucher ? voucherValue : 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'subtotal': subtotal,
    'discount': discount,
    'perfumeFee': perfumeFee,
    'voucher': voucher,
  };

  factory Bill.fromJson(Map<String, dynamic> j) => Bill(
    subtotal: j['subtotal'],
    discount: j['discount'],
    perfumeFee: j['perfumeFee'],
    voucher: j['voucher'],
  );
}

class StageEvent {
  const StageEvent(this.stage, this.at);
  final Stage stage;
  final DateTime at;

  Map<String, dynamic> toJson() => {'stage': stage.name, 'at': at.toIso8601String()};

  factory StageEvent.fromJson(Map<String, dynamic> j) =>
      StageEvent(_byName(Stage.values, j['stage'], Stage.dibuat), DateTime.parse(j['at']));
}

class Order {
  Order({
    required this.id,
    required this.customerName,
    required this.customerPhone,
    required this.address,
    required this.service,
    required this.createdAt,
    this.studentId,
    this.landmark = '',
    Map<UnitItem, int>? items,
    this.weightKg,
    this.perfume = Perfume.sakura,
    this.note = '',
    this.courierPickup = true,
    this.courierDelivery = true,
    this.useVoucher = false,
    this.stage = Stage.dibuat,
    this.pickedUp = false,
    this.cancelled = false,
    this.payStatus = PayStatus.belum,
    this.payMethod,
    this.proofPath,
    this.rejectReason,
    this.paidAt,
    this.bill,
    this.machineId,
    this.machineEndsAt,
    this.deliveryPhotoPath,
    this.deliveryIssue,
    List<StageEvent>? history,
  }) : items = items ?? {},
       history = history ?? [StageEvent(Stage.dibuat, createdAt)];

  final String id;
  final String? studentId;
  final String customerName;
  final String customerPhone;
  final String address;
  final String landmark;
  final ServiceType service;
  final DateTime createdAt;
  Map<UnitItem, int> items;
  double? weightKg;
  Perfume perfume;
  String note;
  bool courierPickup;
  bool courierDelivery;
  bool useVoucher;
  Stage stage;
  bool pickedUp;
  bool cancelled;
  PayStatus payStatus;
  PayMethod? payMethod;
  String? proofPath;
  String? rejectReason;
  DateTime? paidAt;
  Bill? bill;
  String? machineId;
  DateTime? machineEndsAt;
  String? deliveryPhotoPath;
  String? deliveryIssue;
  List<StageEvent> history;

  DateTime get dueAt => createdAt.add(service.duration);
  int get total => bill?.total ?? 0;
  bool get isActive => !cancelled && stage != Stage.selesai;
  bool get needsPickup => isActive && stage == Stage.dibuat && courierPickup && !pickedUp;
  bool get needsWeighing => isActive && stage == Stage.dibuat && !needsPickup;
  bool get needsDelivery => isActive && stage == Stage.siap && courierDelivery;
  bool get canCancel => isActive && stage == Stage.dibuat && !pickedUp;

  DateTime? reachedAt(Stage s) {
    for (final e in history.reversed) {
      if (e.stage == s) return e.at;
    }
    return null;
  }

  String get quantityLabel {
    if (service == ServiceType.satuan) {
      return items.entries.where((e) => e.value > 0).map((e) => '${e.value} ${e.key.label}').join(', ');
    }
    final w = weightKg;
    return w == null ? 'Belum ditimbang' : '${w.toStringAsFixed(1).replaceAll('.', ',')} kg';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'studentId': studentId,
    'customerName': customerName,
    'customerPhone': customerPhone,
    'address': address,
    'landmark': landmark,
    'service': service.name,
    'createdAt': createdAt.toIso8601String(),
    'items': {for (final e in items.entries) e.key.name: e.value},
    'weightKg': weightKg,
    'perfume': perfume.name,
    'note': note,
    'courierPickup': courierPickup,
    'courierDelivery': courierDelivery,
    'useVoucher': useVoucher,
    'stage': stage.name,
    'pickedUp': pickedUp,
    'cancelled': cancelled,
    'payStatus': payStatus.name,
    'payMethod': payMethod?.name,
    'proofPath': proofPath,
    'rejectReason': rejectReason,
    'paidAt': paidAt?.toIso8601String(),
    'bill': bill?.toJson(),
    'machineId': machineId,
    'machineEndsAt': machineEndsAt?.toIso8601String(),
    'deliveryPhotoPath': deliveryPhotoPath,
    'deliveryIssue': deliveryIssue,
    'history': history.map((e) => e.toJson()).toList(),
  };

  factory Order.fromJson(Map<String, dynamic> j) => Order(
    id: j['id'],
    studentId: j['studentId'],
    customerName: j['customerName'],
    customerPhone: j['customerPhone'],
    address: j['address'],
    landmark: j['landmark'] ?? '',
    service: _byName(ServiceType.values, j['service'], ServiceType.reguler),
    createdAt: DateTime.parse(j['createdAt']),
    items: {
      for (final e in (j['items'] as Map<String, dynamic>).entries)
        _byName(UnitItem.values, e.key, UnitItem.bedcover): e.value as int,
    },
    weightKg: (j['weightKg'] as num?)?.toDouble(),
    perfume: _byName(Perfume.values, j['perfume'], Perfume.sakura),
    note: j['note'] ?? '',
    courierPickup: j['courierPickup'],
    courierDelivery: j['courierDelivery'],
    useVoucher: j['useVoucher'] ?? false,
    stage: _byName(Stage.values, j['stage'], Stage.dibuat),
    pickedUp: j['pickedUp'] ?? false,
    cancelled: j['cancelled'] ?? false,
    payStatus: _byName(PayStatus.values, j['payStatus'], PayStatus.belum),
    payMethod: j['payMethod'] == null ? null : _byName(PayMethod.values, j['payMethod'], PayMethod.tunai),
    proofPath: j['proofPath'],
    rejectReason: j['rejectReason'],
    paidAt: _date(j['paidAt']),
    bill: j['bill'] == null ? null : Bill.fromJson(j['bill']),
    machineId: j['machineId'],
    machineEndsAt: _date(j['machineEndsAt']),
    deliveryPhotoPath: j['deliveryPhotoPath'],
    deliveryIssue: j['deliveryIssue'],
    history: (j['history'] as List).map((e) => StageEvent.fromJson(e as Map<String, dynamic>)).toList(),
  );
}

class Machine {
  Machine({required this.id, required this.name, required this.type, this.maintenance = false});

  final String id;
  final String name;
  final MachineType type;
  bool maintenance;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'type': type.name, 'maintenance': maintenance};

  factory Machine.fromJson(Map<String, dynamic> j) => Machine(
    id: j['id'],
    name: j['name'],
    type: _byName(MachineType.values, j['type'], MachineType.washer),
    maintenance: j['maintenance'] ?? false,
  );
}

enum NoticeKind { status, bill, courier, done }

class Notice {
  Notice({
    required this.userId,
    required this.title,
    required this.body,
    required this.at,
    required this.kind,
    this.orderId,
    this.read = false,
    this.id,
  });

  /// ID dari server (null untuk notifikasi lokal).
  final int? id;
  final String userId;
  final String title;
  final String body;
  final DateTime at;
  final NoticeKind kind;
  final String? orderId;
  bool read;

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'title': title,
    'body': body,
    'at': at.toIso8601String(),
    'kind': kind.name,
    'orderId': orderId,
    'read': read,
  };

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
    id: j['id'] as int?,
    userId: j['userId'],
    title: j['title'],
    body: j['body'],
    at: DateTime.parse(j['at']),
    kind: _byName(NoticeKind.values, j['kind'], NoticeKind.status),
    orderId: j['orderId'],
    read: j['read'] ?? false,
  );
}

class Expense {
  const Expense(this.label, this.amount, this.at);
  final String label;
  final int amount;
  final DateTime at;

  Map<String, dynamic> toJson() => {'label': label, 'amount': amount, 'at': at.toIso8601String()};

  factory Expense.fromJson(Map<String, dynamic> j) =>
      Expense(j['label'], j['amount'], DateTime.parse(j['at']));
}
