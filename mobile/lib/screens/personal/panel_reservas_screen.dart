import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/inventario.dart';
import '../../services/api_client.dart';
import '../../services/panel_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/comunes.dart';
import '../../widgets/adaptativo.dart';
import '../../widgets/estado_vacio.dart';
import 'escanear_qr_screen.dart';

const _ambar = AppColors.naranja;

/// Reservas de los clientes de la botica: por pagar (con su cuenta regresiva), por entregar y entregadas.
class PanelReservasScreen extends StatefulWidget {
  const PanelReservasScreen({super.key});

  @override
  State<PanelReservasScreen> createState() => PanelReservasScreenState();
}

class PanelReservasScreenState extends State<PanelReservasScreen> {
  static const _estados = {'pagada': 'Por entregar', 'pendiente_pago': 'Por pagar', 'entregada': 'Entregadas'};

  final _servicio = PanelService();
  final _codigo = TextEditingController();

  List<ReservaPanel>? _lista;
  String _estado = 'pagada';
  String? _error;
  bool _entregando = false;
  Timer? _reloj;
  int _segundos = 0;

  @override
  void initState() {
    super.initState();
    cargar();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  void _tic() {
    if (!mounted) return;
    _segundos++;
    final lista = _lista;
    final hayPendientes = lista != null && lista.any((r) => r.estado == 'pendiente_pago');
    // Se vuelve a consultar cada 20 s para ver reservas nuevas y pagos recién hechos
    if (_segundos % 20 == 0) {
      cargar();
    } else if (hayPendientes) {
      setState(() {});
    }
  }

  void aplicarEstado(String estado) {
    setState(() {
      _estado = estado;
      _lista = null;
    });
    cargar();
  }

  Future<void> cargar() async {
    try {
      final lista = await _servicio.reservas(estado: _estado);
      if (!mounted) return;
      setState(() {
        _lista = lista;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.mensaje);
    }
  }

  // HU11: primero se valida el código o QR y se muestra qué se va a entregar; luego se confirma.
  Future<void> _validar(String codigoOQr) async {
    final texto = codigoOQr.trim();
    if (texto.isEmpty || _entregando) return;
    setState(() => _entregando = true);
    try {
      final reservas = await _servicio.validar(texto);
      if (!mounted) return;
      setState(() => _entregando = false);
      final ok = await _confirmar(reservas);
      if (ok == true) await _entregar(reservas.where((r) => r.estado == 'pagada').map((r) => r.codigo).join(','));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _entregando = false);
      mostrarMensaje(context, e.mensaje);
    }
  }

  Future<void> _escanear() async {
    final leido = await Navigator.of(context)
        .push<String>(MaterialPageRoute<String>(builder: (_) => const EscanearQrScreen()));
    if (leido != null && mounted) await _validar(leido);
  }

  Future<void> _entregar(String codigos) async {
    if (_entregando || codigos.isEmpty) return;
    setState(() => _entregando = true);
    try {
      final entregadas = await _servicio.entregar(codigos);
      if (!mounted) return;
      _codigo.clear();
      mostrarMensaje(
        context,
        entregadas.length <= 1 ? 'Entrega registrada' : '${entregadas.length} productos entregados',
      );
      setState(() => _entregando = false);
      await cargar();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _entregando = false);
      mostrarMensaje(context, e.mensaje);
    }
  }

  Future<bool?> _confirmar(List<ReservaPanel> reservas) {
    final porEntregar = reservas.where((r) => r.estado == 'pagada').toList();
    final cliente = reservas.isEmpty ? '' : reservas.first.clienteNombre;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(porEntregar.isEmpty ? 'Nada por entregar' : '¿Registrar la entrega?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cliente.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('Cliente: $cliente', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              for (final r in reservas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        r.estado == 'pagada' ? Icons.check_circle_outline : Icons.block,
                        size: 18,
                        color: r.estado == 'pagada' ? AppColors.verde : AppColors.textoSuave,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${r.cantidad} × ${r.medicamentoNombre}')),
                      Text(
                        r.estado == 'pagada' ? r.codigo : _textoEstado(r.estado),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: porEntregar.isEmpty
            ? [FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Entendido'))]
            : [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(porEntregar.length == 1 ? 'Sí, entregar' : 'Entregar ${porEntregar.length} productos'),
                ),
              ],
      ),
    );
  }

  static String _textoEstado(String estado) =>
      const {
        'entregada': 'Ya entregada',
        'pendiente_pago': 'Sin pagar',
        'expirada': 'Vencida',
        'cancelada': 'Cancelada',
      }[estado] ??
      estado;

  Future<void> _confirmarEntrega(ReservaPanel r) => _validar(r.codigo);

  void _validarEscrito() {
    final c = _codigo.text.trim();
    if (c.length != 6) {
      mostrarMensaje(context, 'El código tiene 6 caracteres.');
      return;
    }
    _validar(c);
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;

    Widget cuerpo;
    if (_error != null && lista == null) {
      cuerpo = EstadoVacio(
        icono: Icons.wifi_off_outlined,
        titulo: 'No pudimos cargar las reservas',
        mensaje: _error,
        accion: FilledButton(onPressed: cargar, child: const Text('Reintentar')),
      );
    } else if (lista == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (lista.isEmpty) {
      cuerpo = EstadoVacio(
        icono: Icons.receipt_long_outlined,
        titulo: 'No hay reservas ${_estados[_estado]!.toLowerCase()}',
      );
    } else {
      cuerpo = RefreshIndicator(
        onRefresh: cargar,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: rellenoAdaptativo(context, arriba: 4),
          itemCount: lista.length,
          separatorBuilder: (context, i) => const SizedBox(height: 8),
          itemBuilder: (context, i) => _tarjeta(lista[i]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reservas')),
      body: Column(
        children: [
          Padding(
            padding: rellenoAdaptativo(context, arriba: 8, abajo: 4),
            child: TarjetaBase(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Entregar un pedido', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 4),
                  const Text(
                    'Escanea el QR del cliente o escribe su código de retiro.',
                    style: TextStyle(color: AppColors.textoSuave, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _entregando ? null : _escanear,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Escanear QR'),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: TextField(
                          controller: _codigo,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 6,
                          decoration: InputDecoration(
                            hintText: 'Código (6 caracteres)',
                            counterText: '',
                            prefixIcon: const Icon(Icons.keyboard_outlined),
                            suffixIcon: IconButton(
                              tooltip: 'Validar código',
                              icon: const Icon(Icons.arrow_forward),
                              onPressed: _entregando ? null : _validarEscrito,
                            ),
                          ),
                          onSubmitted: (_) => _validarEscrito(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: rellenoAdaptativo(context, arriba: 6, abajo: 6),
              children: [
                for (final e in _estados.entries) ...[
                  ChoiceChip(label: Text(e.value), selected: _estado == e.key, onSelected: (_) => aplicarEstado(e.key)),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(child: cuerpo),
        ],
      ),
    );
  }

  Widget _tarjeta(ReservaPanel r) {
    final pendiente = r.estado == 'pendiente_pago';
    final pagada = r.estado == 'pagada';

    return TarjetaBase(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r.cantidad} × ${r.medicamentoNombre}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              Text(soles(r.total), style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          if (r.descripcionProducto != null)
            Text(r.descripcionProducto!, style: const TextStyle(color: AppColors.textoSuave, fontSize: 12)),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.person_outline, size: 16, color: AppColors.textoSuave),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  r.clienteTelefono == null || r.clienteTelefono!.isEmpty
                      ? r.clienteNombre
                      : '${r.clienteNombre} · ${r.clienteTelefono}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (pendiente)
            Row(
              children: [
                const Icon(Icons.timer_outlined, size: 18, color: _ambar),
                const SizedBox(width: 4),
                Text(
                  'Vence en ${mmss(r.segundosAhora)} si no paga',
                  style: const TextStyle(color: _ambar, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          if (pagada)
            Row(
              children: [
                const EtiquetaChip('Pagada', color: AppColors.verde),
                const SizedBox(width: 8),
                Text(r.codigo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20, letterSpacing: 3)),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                  onPressed: _entregando ? null : () => _confirmarEntrega(r),
                  child: const Text('Entregar'),
                ),
              ],
            ),
          if (r.estado == 'entregada') const EtiquetaChip('Entregada', color: AppColors.verde),
        ],
      ),
    );
  }
}
