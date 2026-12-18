import 'dart:async';

import 'package:flutter/material.dart';

import '../models/reserva.dart';
import '../services/api_client.dart';
import '../services/reservas_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import '../widgets/adaptativo.dart';
import '../widgets/comunes.dart';
import '../widgets/formulario_pago.dart';
import '../widgets/imagen_medicamento.dart';
import '../widgets/linea_estado.dart';
import '../widgets/qr_retiro.dart';

/// Reserva con cuenta regresiva de 15 minutos (HU07), pago (HU09), QR de retiro (HU10)
/// y seguimiento de su estado (HU12).
class ReservaDetalleScreen extends StatefulWidget {
  const ReservaDetalleScreen({super.key, required this.reserva});

  final Reserva reserva;

  @override
  State<ReservaDetalleScreen> createState() => _ReservaDetalleScreenState();
}

class _ReservaDetalleScreenState extends State<ReservaDetalleScreen> {
  final _servicio = ReservasService();

  late Reserva _reserva = widget.reserva;
  Timer? _reloj;
  int _tics = 0;
  bool _consultando = false;

  @override
  void initState() {
    super.initState();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
    _refrescar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  void _tic() {
    if (!mounted) return;
    _tics++;
    // Se acabó el tiempo: la API ya liberó (o liberará en segundos) el stock
    if (_reserva.pendiente && _reserva.segundosAhora <= 0) _refrescar();
    // HU12: mientras la reserva siga en curso, su estado se actualiza solo cada 10 s
    if (!_reserva.terminada && _tics % 10 == 0) _refrescar();
    if (_reserva.pendiente) setState(() {});
  }

  Future<void> _refrescar() async {
    if (_consultando) return;
    _consultando = true;
    try {
      final r = await _servicio.obtener(_reserva.id);
      if (mounted) setState(() => _reserva = r);
    } on ApiException {
      // Se mantiene lo que ya se ve
    } finally {
      _consultando = false;
    }
  }

  Future<String?> _pagar(DatosPago pago) async {
    try {
      final r = await _servicio.pagar(_reserva.id, pago);
      if (mounted) setState(() => _reserva = r.reserva);
      return null;
    } on ApiException catch (e) {
      if (e.codigo == 410 || e.codigo == 409) _refrescar();
      return e.mensaje;
    }
  }

  // HU19: cancelación voluntaria
  Future<void> _cancelar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar la reserva?'),
        content: const Text('El producto se liberará de inmediato para otros clientes.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, cancelar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      final r = await _servicio.cancelar(_reserva.id);
      if (mounted) setState(() => _reserva = r.reserva);
    } on ApiException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _reserva;
    final resumen = _resumen(r);
    final accion = _accion(r);

    final cuerpo = esEscritorio(context)
        ? SingleChildScrollView(
            padding: rellenoAdaptativo(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: resumen),
                const SizedBox(width: 24),
                Expanded(child: accion),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _refrescar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: rellenoAdaptativo(context),
              children: [
                if (r.pendiente) ...[CuentaRegresiva(segundos: r.segundosAhora), const SizedBox(height: 16)],
                resumen,
                const SizedBox(height: 16),
                accion,
              ],
            ),
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Mi reserva')),
      body: cuerpo,
    );
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'pendiente_pago':
        return AppColors.naranja;
      case 'pagada':
      case 'entregada':
        return AppColors.verde;
      case 'expirada':
        return AppColors.alerta;
      default:
        return AppColors.textoSuave;
    }
  }

  Widget _resumen(Reserva r) {
    final textos = Theme.of(context).textTheme;
    return TarjetaBase(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImagenMedicamento(url: r.imagenUrl, tamano: 52, radio: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.medicamentoNombre, style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (r.descripcionProducto.isNotEmpty)
                      Text(r.descripcionProducto, style: textos.bodySmall?.copyWith(color: AppColors.textoSuave)),
                    const SizedBox(height: 6),
                    EtiquetaChip(r.estadoTexto, color: _colorEstado(r.estado)),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          _fila('Botica', r.boticaNombre),
          _fila('Dirección', r.boticaDireccion),
          _fila('Cantidad', '${r.cantidad} × ${soles(r.precioUnitario)}'),
          _fila('Total', soles(r.total), fuerte: true),
          if (r.metodoPago != null) _fila('Pagado con', r.metodoPago!),
          const Divider(height: 28),
          Text('Seguimiento', style: textos.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          LineaEstado(reserva: r),
        ],
      ),
    );
  }

  Widget _fila(String etiqueta, String valor, {bool fuerte = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(etiqueta, style: const TextStyle(color: AppColors.textoSuave)),
          ),
          Expanded(
            child: Text(
              valor,
              style: TextStyle(
                fontWeight: fuerte ? FontWeight.w800 : FontWeight.w600,
                fontSize: fuerte ? 18 : 14,
                color: fuerte ? AppColors.primario : AppColors.texto,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accion(Reserva r) {
    if (r.pendiente) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (esEscritorio(context)) ...[CuentaRegresiva(segundos: r.segundosAhora), const SizedBox(height: 16)],
          FormularioPago(monto: r.total, onPagar: _pagar, onCancelar: _cancelar),
        ],
      );
    }
    if ((r.pagada || r.entregada) && r.codigo != null) {
      return QrRetiro(
        codigos: [r.codigo!],
        entregado: r.entregada,
        mensaje: r.entregada
            ? 'Recogiste tu pedido en ${r.boticaNombre}. ¡Gracias por tu compra!'
            : 'Muestra este QR en ${r.boticaNombre} para recoger tu pedido.'
                  '${r.requiereReceta ? '\nRecuerda llevar tu receta médica.' : ''}',
      );
    }
    if (r.estado == 'expirada') {
      return const Aviso(
        'El tiempo para pagar terminó y el producto fue liberado. Puedes volver a reservarlo si aún hay stock.',
        color: AppColors.alerta,
        icono: Icons.timer_off_outlined,
      );
    }
    return const Aviso(
      'Cancelaste esta reserva. El producto fue liberado.',
      color: AppColors.textoSuave,
      icono: Icons.cancel_outlined,
    );
  }
}
