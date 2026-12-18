import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../theme/app_theme.dart';

/// HU11: lee el código QR que muestra el cliente. Devuelve el texto leído.
/// Si la cámara no está disponible, la pantalla lo explica y se puede escribir el código a mano.
class EscanearQrScreen extends StatefulWidget {
  const EscanearQrScreen({super.key});

  @override
  State<EscanearQrScreen> createState() => _EscanearQrScreenState();
}

class _EscanearQrScreenState extends State<EscanearQrScreen> {
  final _controlador = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _leido = false;

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  void _alDetectar(BarcodeCapture captura) {
    if (_leido) return;
    for (final b in captura.barcodes) {
      final texto = b.rawValue;
      if (texto != null && texto.isNotEmpty) {
        _leido = true;
        Navigator.of(context).pop(texto);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear QR del cliente'),
        actions: [
          IconButton(
            tooltip: 'Linterna',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controlador.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Cambiar de cámara',
            icon: const Icon(Icons.cameraswitch_outlined),
            onPressed: () => _controlador.switchCamera(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Medidas.radio),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(
                          controller: _controlador,
                          onDetect: _alDetectar,
                          errorBuilder: (context, error) => Container(
                            color: Colors.white,
                            padding: const EdgeInsets.all(24),
                            alignment: Alignment.center,
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.no_photography_outlined, size: 48, color: AppColors.textoSuave),
                                SizedBox(height: 12),
                                Text(
                                  'No pudimos usar la cámara. Revisa que hayas dado permiso o escribe el código a mano.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 230,
                              height: 230,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: Colors.white, width: 4),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Apunta la cámara al código QR que el cliente tiene en su app FarmiQ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textoSuave),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.keyboard_outlined),
                  label: const Text('Escribir el código a mano'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
