import 'package:flutter/material.dart';

import 'cashier.dart';
import 'domain.dart';
import 'format.dart';
import 'info.dart';
import 'orders.dart';
import 'scan.dart';
import 'shell.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';

class CourierShell extends StatefulWidget {
  const CourierShell({super.key});

  @override
  State<CourierShell> createState() => _CourierShellState();
}

class _CourierShellState extends State<CourierShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user!;
    final bell = NotifButton(onPressed: () => push(context, const NotificationsScreen()));
    return RoleShell(
      index: _index,
      onSelect: (i) => setState(() => _index = i),
      destinations: [
        Destination(
          'Jemput',
          Icons.moped_outlined,
          const _TaskList(delivery: false),
          subtitle: 'Kurir • ${u.campus}',
          actions: [bell],
        ),
        Destination('Antar', Icons.local_shipping_outlined, const _TaskList(delivery: true), actions: [bell]),
        const Destination('Riwayat', Icons.history, _HistoryPage()),
        const Destination('Profil', Icons.person_outline, ProfilePage()),
      ],
    );
  }
}

class _TaskList extends StatefulWidget {
  const _TaskList({required this.delivery});
  final bool delivery;

  @override
  State<_TaskList> createState() => _TaskListState();
}

class _TaskListState extends State<_TaskList> {
  String _query = '';
  bool _expressOnly = false;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final u = store.user!;
    final all = store.ordersWhere((o) => widget.delivery ? o.needsDelivery : o.needsPickup)
      // Express lebih dulu, lalu yang paling dekat tenggatnya.
      ..sort((a, b) {
        final e = (b.service == ServiceType.express ? 1 : 0) - (a.service == ServiceType.express ? 1 : 0);
        return e != 0 ? e : a.dueAt.compareTo(b.dueAt);
      });
    final q = _query.toLowerCase();
    final shown = all
        .where((o) => !_expressOnly || o.service == ServiceType.express)
        .where(
          (o) =>
              q.isEmpty || '${o.customerName} ${o.address} ${o.landmark} ${o.id}'.toLowerCase().contains(q),
        )
        .toList();
    final cod = all.where((o) => o.payStatus == PayStatus.belum || o.payStatus == PayStatus.ditolak).toList();
    return PageList(
      children: [
        Panel(
          padding: EdgeInsets.zero,
          color: u.online ? AppColors.successBg : AppColors.warningBg,
          child: SwitchListTile(
            title: Text(u.online ? 'Online, siap bertugas' : 'Offline'),
            subtitle: u.online ? null : const Text('Aktifkan untuk mengonfirmasi tugas.'),
            value: u.online,
            onChanged: store.setOnline,
          ),
        ),
        if (widget.delivery)
          TilePairs([
            StatTile('${all.length}', 'Siap diantar'),
            StatTile(
              rupiah(cod.fold(0, (s, o) => s + o.total)),
              'Harus ditagih',
              note: '${cod.length} pesanan',
            ),
          ]),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Cari nama atau patokan',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text('Semua (${all.length})'),
              selected: !_expressOnly,
              onSelected: (_) => setState(() => _expressOnly = false),
            ),
            ChoiceChip(
              label: const Text('Express'),
              selected: _expressOnly,
              onSelected: (_) => setState(() => _expressOnly = true),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          Panel(
            child: Text(
              widget.delivery ? 'Tidak ada cucian yang harus diantar.' : 'Tidak ada jemputan menunggu.',
            ),
          )
        else
          for (final o in shown) _TaskCard(o),
      ],
    );
  }
}

class _ContactButtons extends StatelessWidget {
  const _ContactButtons(this.order);
  final Order order;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton.icon(
        onPressed: () => openLink(
          context,
          whatsappUri(
            order.customerPhone,
            'Halo ${order.customerName}, saya kurir WashTrack untuk ${order.id}.',
          ),
        ),
        icon: const Icon(Icons.chat_outlined),
        label: const Text('WhatsApp'),
      ),
      OutlinedButton.icon(
        onPressed: () => openLink(context, telUri(order.customerPhone)),
        icon: const Icon(Icons.call_outlined),
        label: const Text('Telepon'),
      ),
      OutlinedButton.icon(
        onPressed: () => openLink(context, mapsUri(order.address)),
        icon: const Icon(Icons.near_me_outlined),
        label: const Text('Navigasi'),
      ),
    ],
  );
}

class _TaskCard extends StatelessWidget {
  const _TaskCard(this.order);
  final Order order;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = order;
    return Panel(
      onTap: () => openOrder(context, o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${o.id} • ${dateTime(o.createdAt)}', style: t.bodySmall!.copyWith(color: AppColors.plum)),
          const SizedBox(height: 4),
          Text(o.customerName, style: t.titleMedium),
          Text(o.address),
          if (o.landmark.isNotEmpty) Text('Patokan: ${o.landmark}', style: t.bodySmall),
          if (o.note.isNotEmpty) Text('Catatan: ${o.note}', style: t.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (o.service == ServiceType.express) const Tag('Express', tone: Tone.warning),
              if (o.stage == Stage.siap && o.payStatus == PayStatus.menunggu)
                const Tag('Bukti bayar diperiksa', tone: Tone.warning)
              else if (o.stage == Stage.siap)
                o.payStatus == PayStatus.lunas
                    ? const Tag('Lunas, tidak perlu tagih', tone: Tone.success)
                    : Tag('Tagih ${rupiah(o.total)}', tone: Tone.danger),
              if (o.deliveryIssue != null) const Tag('Ada kendala', tone: Tone.danger),
            ],
          ),
          const SizedBox(height: 12),
          _ContactButtons(o),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => openOrder(context, o),
              child: Text(o.stage == Stage.siap ? 'Antar pesanan ini' : 'Jemput pesanan ini'),
            ),
          ),
        ],
      ),
    );
  }
}

class CourierTaskScreen extends StatefulWidget {
  const CourierTaskScreen(this.orderId, {super.key});
  final String orderId;

  @override
  State<CourierTaskScreen> createState() => _CourierTaskScreenState();
}

class _CourierTaskScreenState extends State<CourierTaskScreen> {
  String? _photo;
  bool _cash = false;
  bool _bagChecked = false;

  Future<void> _checkBag(Order o) async {
    final id = await ScanScreen.open(context);
    if (id == null || !mounted) return;
    setState(() => _bagChecked = id == o.id);
    toast(context, id == o.id ? 'Kantong sesuai.' : 'Kantong salah: itu $id.');
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final o = store.orderById(widget.orderId)!;
    final online = store.user!.online;
    final checking = o.payStatus == PayStatus.menunggu;
    final unpaid = o.payStatus != PayStatus.lunas && !checking;
    final ready = !checking && online && _photo != null && _bagChecked && (!unpaid || _cash);

    Widget? action;
    if (o.needsPickup) {
      action = FilledButton.icon(
        onPressed: online
            ? () => attempt(context, () => store.confirmPickup(o), 'Penjemputan dicatat.')
            : null,
        icon: const Icon(Icons.check),
        label: Text(online ? 'Cucian sudah dijemput' : 'Aktifkan status online dulu'),
      );
    } else if (o.needsDelivery) {
      action = FilledButton.icon(
        onPressed: ready
            ? () => attempt(
                context,
                () => store.confirmDelivery(o, photoPath: _photo, cashReceived: _cash),
                'Pengantaran selesai.',
              )
            : null,
        icon: const Icon(Icons.check),
        label: const Text('Konfirmasi diterima'),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(o.needsDelivery ? 'Pengantaran' : 'Tugas kurir')),
      body: PageList(
        children: [
          OrderHeader(o),
          _ContactButtons(o),
          const SizedBox(height: 12),
          if (o.needsDelivery) ...[
            if (checking)
              const Panel(
                color: AppColors.warningBg,
                child: Text('Bukti transfer masih diperiksa kasir. Jangan tagih tunai; tunggu verifikasi.'),
              ),
            if (unpaid)
              Panel(
                color: AppColors.dangerBg,
                padding: EdgeInsets.zero,
                child: CheckboxListTile(
                  value: _cash,
                  onChanged: (v) => setState(() => _cash = v!),
                  title: Text(
                    'Tagih tunai ${rupiah(o.total)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: const Text('Centang setelah uang diterima.'),
                ),
              ),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('1. Cocokkan kantong'),
                  if (_bagChecked) const Tag('Kantong sesuai', tone: Tone.success),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _checkBag(o),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(_bagChecked ? 'Pindai ulang' : 'Pindai label kantong'),
                  ),
                  const SectionTitle('2. Foto serah terima'),
                  PhotoView(_photo, label: 'Foto serah terima'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final p = await pickPhoto(context);
                      if (p != null && mounted) setState(() => _photo = p);
                    },
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(_photo == null ? 'Ambil foto' : 'Ganti foto'),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () async {
                final issue = await askText(
                  context,
                  title: 'Laporkan kendala',
                  label: 'Contoh: kos terkunci',
                  action: 'Kirim',
                );
                if (issue != null && context.mounted) {
                  attempt(context, () => store.reportDeliveryIssue(o, issue), 'Kendala dilaporkan.');
                }
              },
              icon: const Icon(Icons.warning_amber),
              label: const Text('Ada kendala pengantaran'),
            ),
          ] else if (!o.needsPickup) ...[
            const Panel(child: Text('Tidak ada tindakan kurir untuk pesanan ini saat ini.')),
            if (o.deliveryPhotoPath != null) PhotoView(o.deliveryPhotoPath, label: 'Foto serah terima'),
          ],
        ],
      ),
      bottomNavigationBar: action == null ? null : BottomAction(children: [action]),
    );
  }
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage();

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final done = store.ordersWhere((o) => o.stage == Stage.selesai && o.courierDelivery).take(30).toList();
    final today = done.where((o) => sameDay(o.reachedAt(Stage.selesai)!, store.now())).toList();
    final cash = today.where((o) => o.payMethod == PayMethod.cod).fold(0, (s, o) => s + o.total);
    if (done.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'Belum ada riwayat',
        message: 'Pengantaran yang selesai muncul di sini.',
      );
    }
    return PageList(
      children: [
        TilePairs([
          StatTile('${today.length}', 'Terkirim hari ini'),
          StatTile(rupiah(cash), 'Tunai untuk disetor'),
        ]),
        const SectionTitle('30 pengantaran terakhir'),
        for (final o in done) OrderCard(o),
      ],
    );
  }
}
