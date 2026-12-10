import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'store.dart';
import 'theme.dart';
import 'ui.dart';

/// Pemindai label QR dengan isian manual sebagai cadangan.
/// Memanggil [onCode] dengan ID pesanan yang benar-benar ada.
class ScanView extends StatefulWidget {
  const ScanView({super.key, required this.onCode});
  final ValueChanged<String> onCode;

  @override
  State<ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<ScanView> {
  final _camera = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  final _manual = TextEditingController();
  bool _handled = false;

  @override
  void dispose() {
    _camera.dispose();
    _manual.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    if (_handled) return;
    final order = AppScope.of(context).orderById(raw.replaceAll('#', ''));
    if (order == null) {
      toast(context, 'Pesanan "$raw" tidak ditemukan.');
      return;
    }
    _handled = true;
    widget.onCode(order.id);
    // Siap memindai lagi setelah pengguna kembali.
    Future<void>.delayed(const Duration(seconds: 2), () => _handled = false);
  }

  @override
  Widget build(BuildContext context) => PageList(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 300,
          child: MobileScanner(
            controller: _camera,
            onDetect: (capture) {
              final v = capture.barcodes.firstOrNull?.rawValue;
              if (v != null) _submit(v);
            },
            errorBuilder: (context, error) => Container(
              color: AppColors.blush,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(24),
              child: const Text(
                'Kamera tidak tersedia. Beri izin kamera di pengaturan, atau ketik kode di bawah.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          try {
            await _camera.toggleTorch();
          } catch (_) {
            if (context.mounted) toast(context, 'Senter tidak tersedia.');
          }
        },
        icon: const Icon(Icons.flashlight_on_outlined),
        label: const Text('Nyalakan atau matikan senter'),
      ),
      const SectionTitle('Ketik kode pesanan'),
      TextField(
        controller: _manual,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Kode pesanan', hintText: 'WT-20260101-001'),
        onSubmitted: _submit,
      ),
      const SizedBox(height: 8),
      FilledButton(onPressed: () => _submit(_manual.text), child: const Text('Buka pesanan')),
    ],
  );
}

class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  /// Mengembalikan ID pesanan yang dipindai.
  static Future<String?> open(BuildContext context) =>
      Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanScreen()));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pindai label')),
    body: ScanView(onCode: (id) => Navigator.pop(context, id)),
  );
}
