/// Data contoh untuk pemakaian pertama. Semua angka di dasbor dihitung dari
/// pesanan ini dan pesanan yang dibuat pengguna.
library;

import 'dart:math';

import 'domain.dart';
import 'format.dart';
import 'store.dart';

const demoPassword = 'washtrack123';

class DemoAccount {
  const DemoAccount(this.role, this.label, this.email);
  final Role role;
  final String label;
  final String email;
}

const demoAccounts = [
  DemoAccount(Role.student, 'Mahasiswa', 'aulia@contoh.test'),
  DemoAccount(Role.cashier, 'Kasir', 'kasir@contoh.test'),
  DemoAccount(Role.courier, 'Kurir', 'kurir@contoh.test'),
  DemoAccount(Role.owner, 'Pemilik', 'pemilik@contoh.test'),
];

AppData seedData(DateTime now) {
  final hash = hashPassword(demoPassword);
  User user(
    String id,
    Role role,
    String name,
    String phone,
    String email, {
    String address = '',
    String landmark = '',
    String campus = '',
    int points = 0,
    bool verified = false,
  }) => User(
    id: id,
    role: role,
    name: name,
    phone: phone,
    email: email,
    passwordHash: hash,
    address: address,
    landmark: landmark,
    campus: campus,
    points: points,
    verified: verified,
  );

  final users = [
    user(
      's1',
      Role.student,
      'Aulia Rahma',
      '0812-3456-7890',
      'aulia@contoh.test',
      address: 'Kost Putri Melati, Jl. Kaliurang KM 5, Kamar 204',
      landmark: 'Pagar hitam depan warung Bu Siti',
      campus: 'UGM',
      points: 2450,
      verified: true,
    ),
    user(
      'c1',
      Role.cashier,
      'Siti Rahma',
      '0813-1111-2222',
      'kasir@contoh.test',
      campus: 'Depot Kampus Barat',
    ),
    user(
      'k1',
      Role.courier,
      'Rizky Saputra',
      '0813-3333-4444',
      'kurir@contoh.test',
      campus: 'Area Kampus Bulaksumur',
    ),
    user(
      'o1',
      Role.owner,
      'Hendra Wijaya',
      '0813-5555-6666',
      'pemilik@contoh.test',
      campus: 'Depot Kampus Barat',
    ),
  ];

  final machines = [
    for (var i = 1; i <= 6; i++) Machine(id: 'w$i', name: 'Mesin Cuci #0$i', type: MachineType.washer),
    for (var i = 1; i <= 4; i++)
      Machine(id: 'd$i', name: 'Pengering #0$i', type: MachineType.dryer, maintenance: i == 3),
    for (var i = 1; i <= 3; i++) Machine(id: 'i$i', name: 'Meja Setrika #0$i', type: MachineType.iron),
  ];

  final prices = PriceList();
  final orders = <Order>[];
  final counters = <String, int>{};

  String nextId(DateTime t) {
    final key = '${t.year}${two(t.month)}${two(t.day)}';
    final n = counters[key] = (counters[key] ?? 0) + 1;
    return 'WT-$key-${n.toString().padLeft(3, '0')}';
  }

  Order add({
    required String name,
    required String address,
    required DateTime created,
    required Stage stage,
    String? studentId,
    String phone = '0812-0000-0000',
    String landmark = '',
    ServiceType service = ServiceType.reguler,
    double kg = 4,
    Map<UnitItem, int>? items,
    PayStatus pay = PayStatus.belum,
    PayMethod? method,
    bool pickup = true,
    bool delivery = true,
    bool pickedUp = true,
    String? machine,
    int minutesLeft = 30,
    String note = '',
    Perfume perfume = Perfume.sakura,
  }) {
    final weighed = stage != Stage.dibuat;
    final history = [
      for (var i = 0; i <= stage.index; i++)
        StageEvent(
          Stage.values[i],
          created.add(
            Duration(
              seconds: stage.index == 0
                  ? 0
                  : (now.difference(created).inSeconds.clamp(0, 86400) * i / (stage.index + 1)).round(),
            ),
          ),
        ),
    ];
    final o = Order(
      id: nextId(created),
      studentId: studentId,
      customerName: name,
      customerPhone: phone,
      address: address,
      landmark: landmark,
      service: service,
      createdAt: created,
      items: items,
      weightKg: weighed && service != ServiceType.satuan ? kg : null,
      perfume: perfume,
      note: note,
      courierPickup: pickup,
      courierDelivery: delivery,
      stage: stage,
      pickedUp: pickup && (pickedUp || weighed),
      payStatus: pay,
      payMethod: method,
      paidAt: pay == PayStatus.lunas ? history.last.at : null,
      machineId: machine,
      machineEndsAt: machine == null ? null : now.add(Duration(minutes: minutesLeft)),
      history: history,
    );
    if (weighed) {
      o.bill = Bill.calculate(
        prices: prices,
        service: service,
        weightKg: kg,
        items: o.items,
        perfume: perfume,
        studentDiscount: studentId == 's1',
        useVoucher: false,
      );
    }
    orders.add(o);
    return o;
  }

  // Riwayat 45 hari, deterministik agar grafik stabil antar pemasangan.
  final rnd = Random(7);
  const people = [
    ('Nadia Putri', 'Kost Putri Melati #204'),
    ('Dimas Arya', 'Kost Putra Gardenia #12'),
    ('Anisa Maharani', 'Kost Bougenville #A-03'),
    ('Budi Santoso', 'Asrama Mahasiswa Blok C-108'),
    ('Kevin Sanjaya', 'Wisma Kartika No. 12, Pogung'),
    ('Maya Safitri', 'Kost Putri Sakura #305'),
  ];
  for (var day = 45; day >= 1; day--) {
    final count = 3 + rnd.nextInt(4);
    for (var i = 0; i < count; i++) {
      final p = people[rnd.nextInt(people.length)];
      add(
        name: p.$1,
        address: p.$2,
        created: DateTime(now.year, now.month, now.day - day, 8 + i, rnd.nextInt(60)),
        stage: Stage.selesai,
        service: rnd.nextInt(4) == 0 ? ServiceType.express : ServiceType.reguler,
        kg: 2 + rnd.nextInt(11) / 2,
        pay: PayStatus.lunas,
        method: PayMethod.values[rnd.nextInt(3)],
      );
    }
  }
  add(
    name: 'Aulia Rahma',
    studentId: 's1',
    phone: '0812-3456-7890',
    address: users[0].address,
    created: now.subtract(const Duration(days: 8)),
    stage: Stage.selesai,
    kg: 3.5,
    pay: PayStatus.lunas,
    method: PayMethod.qris,
  );

  Duration h(int hours) => Duration(hours: hours);
  add(
    name: 'Aulia Rahma',
    studentId: 's1',
    phone: '0812-3456-7890',
    address: users[0].address,
    landmark: users[0].landmark,
    created: now.subtract(h(5)),
    stage: Stage.pencucian,
    kg: 4.5,
    machine: 'w4',
    minutesLeft: 24,
    note: 'Deterjen hypoallergenic ya.',
  );
  add(
    name: 'Nadia Putri',
    address: 'Kost Putri Melati #204',
    created: now.subtract(h(6)),
    stage: Stage.pencucian,
    kg: 4.5,
    pay: PayStatus.lunas,
    method: PayMethod.qris,
    machine: 'w1',
    minutesLeft: 12,
  );
  add(
    name: 'Anisa Maharani',
    address: 'Kost Bougenville #A-03',
    phone: '0812-4421-8890',
    created: now.subtract(h(20)),
    stage: Stage.setrika,
    kg: 5.2,
    pay: PayStatus.menunggu,
    method: PayMethod.transfer,
    machine: 'i2',
    perfume: Perfume.lavender,
  );
  add(
    name: 'Budi Santoso',
    address: 'Asrama Mahasiswa Blok C-108',
    created: now.subtract(h(26)),
    stage: Stage.siap,
    kg: 6,
    pay: PayStatus.lunas,
    method: PayMethod.tunai,
    pickup: false,
    delivery: false,
  );
  add(
    name: 'Kevin Sanjaya',
    address: 'Wisma Kartika No. 12, Pogung Dalangan',
    landmark: 'Depan Warung Madura, kamar B-05 lantai bawah.',
    created: now.subtract(h(28)),
    stage: Stage.siap,
    kg: 3.8,
    method: PayMethod.cod,
  );
  add(
    name: 'Dimas Arya',
    address: 'Kost Putra Gardenia #12',
    landmark: 'Gerbang hitam seberang warung sate, samping masjid.',
    created: now.subtract(h(2)),
    stage: Stage.dibuat,
    note: 'Kemeja kotak-kotak disetrika licin, besok sidang.',
  );
  add(
    name: 'Nabila Putri',
    address: 'Kost Griya Melati, Kamar 204',
    landmark: 'Pagar hitam samping warkop, masuk gang 20 m lalu belok kanan.',
    created: now.subtract(const Duration(minutes: 10)),
    stage: Stage.dibuat,
    service: ServiceType.express,
    pickedUp: false,
    note: 'Tolong jemput sebelum jam 15.00.',
  );
  add(
    name: 'Arya Pratama',
    address: 'Wisma Kusuma Putra, Kamar A-03',
    landmark: 'Belakang warung sate Pogung Baru, gerbang kayu cokelat.',
    created: now.subtract(h(1)),
    stage: Stage.dibuat,
    pickedUp: false,
  );

  final active = orders.firstWhere((o) => o.studentId == 's1' && o.stage == Stage.pencucian);

  return AppData(
    users: users,
    orders: orders,
    machines: machines,
    prices: prices,
    notices: [
      Notice(
        userId: 's1',
        title: 'Tagihan terbit: ${rupiah(active.total)}',
        body: '${active.quantityLabel} untuk ${active.id}.',
        at: now.subtract(h(3)),
        kind: NoticeKind.bill,
        orderId: active.id,
      ),
      Notice(
        userId: 's1',
        title: 'Status: Pencucian',
        body: '${active.id} sedang dicuci di Mesin Cuci #04.',
        at: now.subtract(const Duration(minutes: 20)),
        kind: NoticeKind.status,
        orderId: active.id,
      ),
    ],
    expenses: [
      Expense('Deterjen dan pewangi', 850000, now.subtract(const Duration(days: 12))),
      Expense('Listrik dan air', 1200000, now.subtract(const Duration(days: 6))),
      Expense('Gas pengering', 420000, now.subtract(const Duration(days: 1))),
    ],
  );
}
