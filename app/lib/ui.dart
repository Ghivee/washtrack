/// Komponen yang dipakai lintas peran.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'domain.dart';
import 'store.dart';
import 'theme.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.color = Colors.white,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    ),
  );
}

enum Tone { neutral, success, warning, danger, plum }

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.tone = Tone.neutral});
  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      Tone.neutral => (AppColors.mist, AppColors.muted),
      Tone.success => (AppColors.successBg, AppColors.success),
      Tone.warning => (AppColors.warningBg, AppColors.warning),
      Tone.danger => (AppColors.dangerBg, AppColors.danger),
      Tone.plum => (AppColors.blush, AppColors.plum),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

Tag payTag(Order o) => o.cancelled
    ? const Tag('Dibatalkan', tone: Tone.danger)
    : o.bill == null
    ? const Tag('Tagihan belum terbit')
    : Tag(
        o.payStatus.label,
        tone: switch (o.payStatus) {
          PayStatus.lunas => Tone.success,
          PayStatus.menunggu => Tone.warning,
          PayStatus.belum || PayStatus.ditolak => Tone.danger,
        },
      );

String stageText(Order o) => o.cancelled
    ? 'Dibatalkan'
    : o.needsPickup
    ? 'Menunggu jemput'
    : o.needsWeighing
    ? 'Menunggu timbang'
    : o.stage.label;

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
        ),
        ?trailing,
      ],
    ),
  );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.strong = false, this.color});
  final String label;
  final String value;
  final bool strong;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(label, style: strong ? t.titleSmall : t.bodyMedium!.copyWith(color: AppColors.muted)),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: (strong ? t.titleLarge! : t.titleSmall!).copyWith(
                color: color ?? (strong ? AppColors.plum : AppColors.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.blush,
            child: Icon(icon, color: AppColors.plum, size: 30),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {super.key, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.blush,
        child: Text(
          initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(color: AppColors.plum, fontWeight: FontWeight.w800, fontSize: radius * .65),
        ),
      ),
    );
  }
}

/// Halaman gulir standar dengan jarak tepi yang sama di semua layar.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: children,
  );
}

/// Tombol aksi utama yang menempel di bawah tanpa menutupi isi.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Menjalankan aksi store; kesalahan aturan bisnis ditampilkan sebagai pesan.
bool attempt(BuildContext context, VoidCallback action, [String? success]) {
  try {
    action();
    if (success != null) toast(context, success);
    return true;
  } on ActionError catch (e) {
    toast(context, e.message);
    return false;
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  TextInputType? keyboard,
}) => showDialog<String>(context: context, builder: (_) => _TextDialog(title, label, action, keyboard));

class _TextDialog extends StatefulWidget {
  const _TextDialog(this.title, this.label, this.action, this.keyboard);
  final String title, label, action;
  final TextInputType? keyboard;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: TextField(
      controller: _c,
      autofocus: true,
      keyboardType: widget.keyboard,
      decoration: InputDecoration(labelText: widget.label),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: () => Navigator.pop(context, _c.text), child: Text(widget.action)),
    ],
  );
}

Future<void> openLink(BuildContext context, Uri uri) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) toast(context, 'Tidak ada aplikasi untuk membuka tautan ini.');
}

Uri whatsappUri(String phone, String message) {
  final p = normalizePhone(phone);
  final intl = p.startsWith('0') ? '62${p.substring(1)}' : p;
  return Uri.https('wa.me', '/$intl', {'text': message});
}

Uri telUri(String phone) => Uri(scheme: 'tel', path: normalizePhone(phone));

Uri mapsUri(String address) => Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address});

/// Ambil foto dari kamera atau galeri, lalu salin ke penyimpanan aplikasi.
Future<String?> pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Ambil foto'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Pilih dari galeri'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 78,
    );
    if (file == null) return null;
    if (await File(file.path).length() > 2 * 1024 * 1024) {
      if (context.mounted) toast(context, 'Foto terlalu besar (maksimal 2 MB).');
      return null;
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/foto_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(file.path).copy(path);
    return path;
  } catch (_) {
    if (context.mounted) toast(context, 'Foto gagal diambil. Periksa izin kamera.');
    return null;
  }
}

class PhotoView extends StatelessWidget {
  const PhotoView(this.path, {super.key, required this.label, this.height = 200});
  final String? path;
  final String label;
  final double height;

  Widget _missing(String text) => Container(
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: AppColors.mist, borderRadius: BorderRadius.circular(14)),
    padding: const EdgeInsets.all(16),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return _missing('Belum ada foto.');
    return Semantics(
      image: true,
      button: true,
      label: '$label. Ketuk untuk memperbesar.',
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (c) => Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(title: Text(label)),
              body: InteractiveViewer(child: Center(child: Image.file(File(p)))),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.file(
            File(p),
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _missing('File foto tidak ditemukan di perangkat ini.'),
          ),
        ),
      ),
    );
  }
}

class NotifButton extends StatelessWidget {
  const NotifButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final n = AppScope.of(context).unreadCount;
    return IconButton(
      tooltip: n == 0 ? 'Notifikasi' : 'Notifikasi, $n belum dibaca',
      onPressed: onPressed,
      icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.notifications_outlined)),
    );
  }
}

/// Maskot mesin cuci dari layar splash prototipe.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.size = 128});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _MascotPainter()),
  );
}

class _MascotPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 128;
    canvas.scale(s);
    final body = RRect.fromLTRBR(2, 2, 126, 126, const Radius.circular(30));
    canvas.drawRRect(body, Paint()..color = Colors.white);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.line,
    );
    final pink = Paint()..color = const Color(0xFFF2B3D1);
    canvas.drawRRect(RRect.fromLTRBR(18, 17, 48, 23, const Radius.circular(3)), pink);
    canvas.drawCircle(const Offset(104, 20), 6, pink);
    canvas.drawCircle(const Offset(104, 20), 2, Paint()..color = AppColors.plum);

    const center = Offset(64, 70);
    canvas.drawCircle(center, 41, Paint()..color = AppColors.blush);
    final water = Rect.fromCircle(center: center, radius: 36);
    canvas.drawCircle(
      center,
      36,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7A8CB), AppColors.plum],
        ).createShader(water),
    );
    final eye = Paint()..color = AppColors.ink;
    canvas.drawCircle(const Offset(54, 63), 3.4, eye);
    canvas.drawCircle(const Offset(74, 63), 3.4, eye);
    canvas.drawArc(
      const Rect.fromLTRB(59, 66, 69, 76),
      .35,
      2.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = AppColors.ink,
    );
    final bubble = Paint()..color = Colors.white.withValues(alpha: .45);
    canvas.drawCircle(const Offset(43, 80), 4, bubble);
    canvas.drawCircle(const Offset(83, 81), 6, bubble);
  }

  @override
  bool shouldRepaint(_MascotPainter oldDelegate) => false;
}
