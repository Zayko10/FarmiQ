import 'package:flutter/material.dart';

import '../models/notificacion.dart';
import '../services/api_client.dart';
import '../services/avisos_reservas.dart';
import '../services/notificador/notificador.dart';
import '../services/reservas_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import '../widgets/adaptativo.dart';
import '../widgets/banner_expiracion.dart';
import '../widgets/comunes.dart';
import '../widgets/estado_vacio.dart';
import 'pedido_screen.dart';

/// HU18: bandeja de notificaciones del cliente. Cada aviso trae el código de la reserva,
/// el tiempo restante y un acceso directo al pago mientras siga pendiente.
class NotificacionesScreen extends StatefulWidget {
  const NotificacionesScreen({super.key});

  @override
  State<NotificacionesScreen> createState() => _NotificacionesScreenState();
}

class _NotificacionesScreenState extends State<NotificacionesScreen> {
  final _avisos = AvisosReservas.instancia;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _avisos.consultar();
  }

  Future<void> _abrir(Notificacion n) async {
    _avisos.marcarLeida(n);
    final id = n.reservaId;
    if (id == null || _abriendo) return;
    setState(() => _abriendo = true);
    try {
      final pedido = n.pedidoId;
      if (pedido != null) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PedidoScreen(pedidoId: pedido)));
      } else {
        final reserva = await ReservasService().obtener(id);
        if (!mounted) return;
        await abrirReserva(context, reserva);
      }
    } on ApiException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  Future<void> _activarNavegador() async {
    final ok = await Notificador.pedirPermiso();
    if (!mounted) return;
    setState(() {});
    mostrarMensaje(
      context,
      ok
          ? 'Listo: te avisaremos también con una notificación del navegador.'
          : 'El navegador no permitió las notificaciones.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _avisos,
      builder: (context, _) {
        final lista = _avisos.notificaciones;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notificaciones'),
            actions: [
              if (_avisos.noLeidas > 0)
                TextButton(onPressed: _avisos.marcarTodas, child: const Text('Marcar todo como leído')),
              const SizedBox(width: 8),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _avisos.consultar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: rellenoAdaptativo(context, anchoMaximo: 760),
              children: [
                if (Notificador.disponible && !Notificador.permitido) ...[
                  TarjetaBase(
                    color: AppColors.primarioSuave,
                    child: Row(
                      children: [
                        const Icon(Icons.notifications_active_outlined, color: AppColors.primario),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text('Activa los avisos del navegador para enterarte aunque estés en otra pestaña.'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: _activarNavegador, child: const Text('Activar')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (lista.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: EstadoVacio(
                      icono: Icons.notifications_none,
                      titulo: 'No tienes notificaciones',
                      mensaje: 'Te avisaremos aquí cuando a una reserva le queden pocos minutos para pagarse.',
                    ),
                  )
                else
                  for (final n in lista) ...[_tarjeta(n), const SizedBox(height: 10)],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tarjeta(Notificacion n) {
    final color = n.porVencer ? AppColors.naranja : AppColors.alerta;
    return TarjetaBase(
      onTap: n.reservaId == null ? null : () => _abrir(n),
      color: n.leida ? Colors.white : const Color(0xFFFFFAF6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(n.porVencer ? Icons.timer_outlined : Icons.timer_off_outlined, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(n.titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    if (!n.leida)
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(color: AppColors.acento, shape: BoxShape.circle),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(n.mensaje, style: const TextStyle(color: AppColors.textoSuave)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(fechaHora(n.creadoEn), style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
                    const Spacer(),
                    if (n.puedePagar)
                      FilledButton.icon(
                        style: estiloReservar.copyWith(
                          minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
                          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
                        ),
                        onPressed: _abriendo ? null : () => _abrir(n),
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: Text('Pagar · quedan ${mmss(n.segundosRestantes)}'),
                      )
                    else if (n.reservaId != null)
                      TextButton(onPressed: _abriendo ? null : () => _abrir(n), child: const Text('Ver reserva')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Campana con el número de notificaciones sin leer.
class BotonNotificaciones extends StatelessWidget {
  const BotonNotificaciones({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AvisosReservas.instancia,
      builder: (context, _) {
        final n = AvisosReservas.instancia.noLeidas;
        return IconButton(
          tooltip: 'Notificaciones',
          onPressed: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificacionesScreen())),
          icon: Badge(
            isLabelVisible: n > 0,
            backgroundColor: AppColors.acento,
            label: Text('$n'),
            child: Icon(n > 0 ? Icons.notifications_active_outlined : Icons.notifications_none, color: color),
          ),
        );
      },
    );
  }
}
