import 'package:flutter/material.dart';

import '../models/reserva.dart';
import '../screens/pedido_screen.dart';
import '../screens/reserva_detalle_screen.dart';
import '../services/avisos_reservas.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';

/// Abre la pantalla de pago correcta: la del pedido (carrito) o la de una sola reserva.
Future<void> abrirReserva(BuildContext context, Reserva r) {
  final pedido = r.pedidoId;
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => pedido != null ? PedidoScreen(pedidoId: pedido) : ReservaDetalleScreen(reserva: r),
    ),
  );
}

/// HU18: aviso arriba de la app cuando a una reserva le quedan pocos minutos para pagarse.
class BannerExpiracion extends StatelessWidget {
  const BannerExpiracion({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AvisosReservas.instancia,
      builder: (context, _) {
        final lista = AvisosReservas.instancia.porVencer;
        if (lista.isEmpty) return const SizedBox.shrink();
        lista.sort((a, b) => a.segundosAhora.compareTo(b.segundosAhora));
        final r = lista.first;
        final nombre = r.pedidoId != null ? 'tu pedido' : r.medicamentoNombre;

        return Material(
          color: AppColors.naranjaSuave,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, color: AppColors.naranja),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: 'A $nombre le quedan '),
                          TextSpan(
                            text: mmss(r.segundosAhora),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: ' para pagar.'),
                        ],
                      ),
                      style: const TextStyle(color: AppColors.naranjaOscuro, fontWeight: FontWeight.w600),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.naranja,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => abrirReserva(context, r),
                    child: const Text('Pagar ahora'),
                  ),
                  IconButton(
                    tooltip: 'Ocultar aviso',
                    icon: const Icon(Icons.close, color: AppColors.naranja),
                    onPressed: () => AvisosReservas.instancia.descartar(r),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
