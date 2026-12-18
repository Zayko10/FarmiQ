import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/reserva.dart';
import '../theme/app_theme.dart';
import 'comunes.dart';

/// HU10: código QR de retiro. El personal de la botica lo escanea desde su panel (HU11).
/// Debajo se muestra el código en texto, por si la cámara de la botica no funciona.
class QrRetiro extends StatelessWidget {
  const QrRetiro({super.key, required this.codigos, this.titulo, this.mensaje, this.entregado = false});

  final List<String> codigos;
  final String? titulo;
  final String? mensaje;
  final bool entregado;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Medidas.radio),
        border: Border.all(color: AppColors.verde.withValues(alpha: 0.35), width: 1.5),
        boxShadow: sombraSuave,
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(entregado ? Icons.verified : Icons.check_circle, color: AppColors.verde),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  titulo ?? (entregado ? 'Pedido entregado' : 'Pago confirmado'),
                  style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (codigos.isNotEmpty)
            Opacity(
              opacity: entregado ? 0.35 : 1,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borde),
                ),
                child: QrImageView(
                  data: contenidoQr(codigos),
                  size: 200,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.texto),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.texto,
                  ),
                  semanticsLabel: 'Código QR de retiro',
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            codigos.length == 1 ? 'Código de retiro' : 'Códigos de retiro',
            style: const TextStyle(color: AppColors.textoSuave),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              for (final c in codigos)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: c));
                    mostrarMensaje(context, 'Código copiado');
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      c,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 5,
                        color: AppColors.verde,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (mensaje != null) ...[
            const SizedBox(height: 10),
            Text(
              mensaje!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textoSuave),
            ),
          ],
        ],
      ),
    );
  }
}
