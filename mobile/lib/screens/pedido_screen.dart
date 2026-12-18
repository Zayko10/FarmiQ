import 'dart:async';

import 'package:flutter/material.dart';

import '../models/reserva.dart';
import '../services/api_client.dart';
import '../services/reservas_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import '../widgets/adaptativo.dart';
import '../widgets/comunes.dart';
import '../widgets/estado_vacio.dart';
import '../widgets/formulario_pago.dart';
import '../widgets/imagen_medicamento.dart';
import '../widgets/qr_retiro.dart';

/// HU06 + HU09 + HU10: pedido del carrito. Se paga con un solo cobro y luego muestra el QR de retiro.
class PedidoScreen extends StatefulWidget {
  const PedidoScreen({super.key, required this.pedidoId, this.inicial});

  final String pedidoId;
  final Pedido? inicial;

  @override
  State<PedidoScreen> createState() => _PedidoScreenState();
}

class _PedidoScreenState extends State<PedidoScreen> {
  final _servicio = ReservasService();
  late Pedido? _pedido = widget.inicial;
  String? _error;
  Timer? _reloj;
  int _tics = 0;
  bool _consultando = false;

  @override
  void initState() {
    super.initState();
    _refrescar();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  // HU12: el estado se vuelve a consultar cada 10 s (por ejemplo, para ver cuando la botica entrega)
  void _tic() {
    if (!mounted) return;
    _tics++;
    final p = _pedido;
    if (p != null && p.pendientePago && p.segundosAhora <= 0) _refrescar();
    if (_tics % 10 == 0) _refrescar();
    setState(() {});
  }

  Future<void> _refrescar() async {
    if (_consultando) return;
    _consultando = true;
    try {
      final p = await _servicio.obtenerPedido(widget.pedidoId);
      if (mounted) setState(() => _pedido = p);
    } on ApiException catch (e) {
      if (mounted && _pedido == null) setState(() => _error = e.mensaje);
    } finally {
      _consultando = false;
    }
  }

  Future<String?> _pagar(DatosPago pago) async {
    try {
      final r = await _servicio.pagarPedido(widget.pedidoId, pago);
      if (mounted) setState(() => _pedido = r.pedido);
      return null;
    } on ApiException catch (e) {
      if (e.codigo == 410 || e.codigo == 409) _refrescar();
      return e.mensaje;
    }
  }

  Future<void> _cancelar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar el pedido?'),
        content: const Text('Todos los productos se liberarán de inmediato.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, cancelar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await _servicio.cancelarPedido(widget.pedidoId);
      if (mounted) setState(() => _pedido = r.pedido);
    } on ApiException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _pedido;
    Widget cuerpo;
    if (p == null) {
      cuerpo = _error != null
          ? EstadoVacio(
              icono: Icons.wifi_off_outlined,
              titulo: 'No pudimos cargar tu pedido',
              mensaje: _error,
              accion: FilledButton(onPressed: _refrescar, child: const Text('Reintentar')),
            )
          : const Center(child: CircularProgressIndicator());
    } else {
      final productos = _productos(p);
      final accion = _accion(p);
      cuerpo = esEscritorio(context)
          ? SingleChildScrollView(
              padding: rellenoAdaptativo(context),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: productos),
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
                  if (p.pendientePago) ...[CuentaRegresiva(segundos: p.segundosAhora), const SizedBox(height: 16)],
                  productos,
                  const SizedBox(height: 16),
                  accion,
                ],
              ),
            );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Mi pedido')),
      body: cuerpo,
    );
  }

  Color _color(String estado) {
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

  Widget _productos(Pedido p) {
    final textos = Theme.of(context).textTheme;
    return TarjetaBase(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${p.reservas.length} productos', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final r in p.reservas) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  ImagenMedicamento(url: r.imagenUrl, tamano: 44, radio: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.medicamentoNombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${r.cantidad} × ${soles(r.precioUnitario)} · ${r.boticaNombre}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textoSuave),
                        ),
                        const SizedBox(height: 4),
                        EtiquetaChip(r.estadoTexto, color: _color(r.estado)),
                      ],
                    ),
                  ),
                  Text(soles(r.total), style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ],
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(
                soles(p.total),
                style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primario),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _accion(Pedido p) {
    final escritorio = esEscritorio(context);
    if (p.pendientePago) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (escritorio) ...[CuentaRegresiva(segundos: p.segundosAhora), const SizedBox(height: 16)],
          FormularioPago(
            monto: p.totalPorPagar,
            onPagar: _pagar,
            onCancelar: _cancelar,
            textoCancelar: 'Cancelar pedido',
          ),
        ],
      );
    }

    // Lo pagado se agrupa por botica: cada botica escanea su propio QR
    final pagadas = p.reservas.where((r) => r.codigo != null).toList();
    if (pagadas.isEmpty) {
      final vencido = p.reservas.any((r) => r.estado == 'expirada');
      return Aviso(
        vencido
            ? 'El tiempo para pagar terminó y los productos fueron liberados. Puedes volver a reservarlos si aún hay stock.'
            : 'Cancelaste este pedido. Los productos fueron liberados.',
        color: vencido ? AppColors.alerta : AppColors.textoSuave,
        icono: vencido ? Icons.timer_off_outlined : Icons.cancel_outlined,
      );
    }
    final porBotica = <String, List<Reserva>>{};
    for (final r in pagadas) {
      porBotica.putIfAbsent(r.boticaNombre, () => []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in porBotica.entries) ...[
          QrRetiro(
            codigos: [for (final r in g.value) r.codigo!],
            entregado: g.value.every((r) => r.entregada),
            titulo: g.value.every((r) => r.entregada) ? 'Entregado en ${g.key}' : 'Para recoger en ${g.key}',
            mensaje: g.value.every((r) => r.entregada)
                ? '¡Gracias por tu compra!'
                : 'Muestra este QR en ${g.key}. ${g.value.first.boticaDireccion}'
                      '${g.value.any((r) => r.requiereReceta) ? '\nRecuerda llevar tu receta médica.' : ''}',
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}
