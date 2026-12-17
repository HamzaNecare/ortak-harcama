import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'invite.dart';

/// Kamerayla davet karekodu okur ve kodu döndürür. Görüntü cihazda işlenir, kaydedilmez.
class ScanInviteScreen extends StatefulWidget {
  const ScanInviteScreen({super.key});

  @override
  State<ScanInviteScreen> createState() => _ScanInviteScreenState();
}

class _ScanInviteScreenState extends State<ScanInviteScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  bool _notInvite = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || !mounted) return;
    for (final b in capture.barcodes) {
      final code = parseInvite(b.rawValue ?? '');
      if (code != null) {
        _done = true; // kamera aynı karekodu art arda bildirir; ekran bir kez kapanmalı
        Navigator.of(context).pop(code);
        return;
      }
    }
    if (!_notInvite && capture.barcodes.isNotEmpty) setState(() => _notInvite = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Karekodu okut')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (_, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    error.errorCode == MobileScannerErrorCode.permissionDenied
                        ? 'Kamera izni verilmedi. Telefonun ayarlarından izin verebilir ya da '
                            'davet kodunu elle yazabilirsin.'
                        : 'Kamera açılamadı. Davet kodunu elle yazabilirsin.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _notInvite
                    ? 'Bu karekod bir grup daveti değil. Gruptaki "Karekodu göster" ile açılanı okut.'
                    : 'Arkadaşının grup ekranındaki karekodu kameraya göster.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
