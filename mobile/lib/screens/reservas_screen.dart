import 'dart:async';

import 'package:flutter/material.dart';

import '../models/reserva.dart';
import '../services/api_client.dart';
import '../services/eventos.dart';
import '../services/reservas_service.dart';
import '../services/sesion.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import '../utils/navegacion.dart';
import '../widgets/adaptativo.dart';
import '../widgets/banner_expiracion.dart';
import '../widgets/comunes.dart';
import '../widgets/estado_vacio.dart';
import '../widgets/imagen_medicamento.dart';
import 'notificaciones_screen.dart';

/// Mis reservas: las que están en curso (HU12, con su cuenta regresiva y estado)
/// y el historial de compras y reservas anteriores (HU21).
class ReservasScreen extends StatefulWidget {
  const ReservasScreen({super.key});

  @override
  State<ReservasScreen> createState() => _ReservasScreenState();
}

class _ReservasScreenState extends State<ReservasScreen> {
  static const _filtrosHistorial = {
    'historial': 'Todas',
    'entregada': 'Entregadas',
    'cancelada': 'Canceladas',
    'expirada': 'Vencidas',
  };

  final _servicio = ReservasService();
  List<Reserva>? _activas;
  List<Reserva>? _historial;
  ResumenReservas _resumen = const ResumenReservas();
  String _filtro = 'historial';
  DateTimeRange? _rango;
  String? _error;
  Timer? _reloj;
  int _tics = 0;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    Eventos.reservasCambiaron.addListener(_cargar);
    Sesion.instancia.addListener(_alCambiarSesion);
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
    _cargar();
  }

  @override
  void dispose() {
    Eventos.reservasCambiaron.removeListener(_cargar);
    Sesion.instancia.removeListener(_alCambiarSesion);
    _reloj?.cancel();
    super.dispose();
  }

  void _alCambiarSesion() {
    if (!Sesion.instancia.autenticado) {
      if (mounted) {
        setState(() {
          _activas = null;
          _historial = null;
        });
      }
    } else {
      _cargar();
    }
  }

  void _tic() {
    if (!mounted) return;
    _tics++;
    final lista = _activas;
    if (lista == null) return;
    // Si alguna llegó a cero, o cada 15 s, se vuelve a consultar para ver su estado real (HU12)
    if (lista.any((r) => r.pendiente && r.segundosAhora <= 0) || (lista.isNotEmpty && _tics % 15 == 0)) {
      _cargar();
    }
    if (lista.any((r) => r.pendiente)) setState(() {});
  }

  Future<void> _cargar() async {
    if (!Sesion.instancia.autenticado || _cargando) return;
    _cargando = true;
    try {
      final resultados = await Future.wait([
        _servicio.listarConResumen(estado: 'activas'),
        _servicio.listarConResumen(estado: _filtro, desde: _rango?.start, hasta: _rango?.end),
      ]);
      if (!mounted) return;
      setState(() {
        _activas = resultados[0].reservas;
        _historial = resultados[1].reservas;
        _resumen = resultados[1].resumen;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.mensaje);
    } finally {
      _cargando = false;
    }
  }

  // HU21 escenario 3: filtro por rango de fechas
  Future<void> _elegirRango() async {
    final hoy = DateTime.now();
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(hoy.year - 2),
      lastDate: DateTime(hoy.year, hoy.month, hoy.day),
      initialDateRange: _rango,
      helpText: 'Filtrar por fecha de la reserva',
      saveText: 'Aplicar',
    );
    if (rango == null || !mounted) return;
    setState(() {
      _rango = rango;
      _historial = null;
    });
    _cargar();
  }

  void _quitarRango() {
    setState(() {
      _rango = null;
      _historial = null;
    });
    _cargar();
  }

  void _cambiarFiltro(String filtro) {
    setState(() {
      _filtro = filtro;
      _historial = null;
    });
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    if (!Sesion.instancia.autenticado) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mis reservas')),
        body: EstadoVacio(
          icono: Icons.receipt_long_outlined,
          titulo: 'Inicia sesión para ver tus reservas',
          mensaje: 'Reserva un medicamento y págalo en 15 minutos para asegurar tu stock.',
          accion: FilledButton(onPressed: () => irAIniciarSesion(context), child: const Text('Iniciar sesión')),
        ),
      );
    }

    final activas = _activas;
    if (_error != null && activas == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mis reservas')),
        body: EstadoVacio(
          icono: Icons.wifi_off_outlined,
          titulo: 'No pudimos cargar tus reservas',
          mensaje: _error,
          accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mis reservas'),
          actions: const [BotonNotificaciones(), SizedBox(width: 8)],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: activas == null || activas.isEmpty ? 'En curso' : 'En curso (${activas.length})'),
              const Tab(text: 'Historial'),
            ],
          ),
        ),
        body: TabBarView(children: [_enCurso(), _historialVista()]),
      ),
    );
  }

  Widget _grilla(List<Reserva> lista, {List<Widget> encabezado = const []}) {
    return LayoutBuilder(
      builder: (context, c) {
        final columnas = columnasPara(c.maxWidth.clamp(0, Medidas.anchoMaximo).toDouble(), anchoTarjeta: 420);
        final filas = <Widget>[];
        for (var i = 0; i < lista.length; i += columnas) {
          filas.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var j = 0; j < columnas; j++) ...[
                    if (j > 0) const SizedBox(width: 12),
                    Expanded(child: i + j < lista.length ? _tarjeta(lista[i + j]) : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: rellenoAdaptativo(context),
            children: [...encabezado, ...filas],
          ),
        );
      },
    );
  }

  Widget _enCurso() {
    final lista = _activas;
    if (lista == null) return const Center(child: CircularProgressIndicator());
    if (lista.isEmpty) {
      return const EstadoVacio(
        icono: Icons.receipt_long_outlined,
        titulo: 'No tienes reservas en curso',
        mensaje: 'Busca un medicamento y toca "Reservar" o agrégalo al carrito.',
      );
    }
    return _grilla(lista);
  }

  Widget _historialVista() {
    final lista = _historial;
    final encabezado = <Widget>[
      _tarjetaResumen(),
      const SizedBox(height: 14),
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final f in _filtrosHistorial.entries) ...[
              ChoiceChip(label: Text(f.value), selected: _filtro == f.key, onSelected: (_) => _cambiarFiltro(f.key)),
              const SizedBox(width: 8),
            ],
            const SizedBox(width: 4),
            InputChip(
              avatar: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(_rango == null ? 'Fechas' : '${fechaCorta(_rango!.start)} – ${fechaCorta(_rango!.end)}'),
              selected: _rango != null,
              onPressed: _elegirRango,
              onDeleted: _rango == null ? null : _quitarRango,
              deleteButtonTooltipMessage: 'Quitar filtro de fechas',
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
    ];
    if (lista == null) {
      return ListView(
        padding: rellenoAdaptativo(context),
        children: [
          ...encabezado,
          const Center(child: CircularProgressIndicator()),
        ],
      );
    }
    if (lista.isEmpty) {
      return ListView(
        padding: rellenoAdaptativo(context),
        children: [
          ...encabezado,
          EstadoVacio(
            icono: Icons.history,
            titulo: _rango != null || _filtro != 'historial'
                ? 'No hay reservas que coincidan con el filtro'
                : 'Aún no tienes compras ni reservas anteriores',
            mensaje: _rango != null || _filtro != 'historial'
                ? 'Prueba con otro estado o rango de fechas.'
                : 'Cuando una reserva se entregue, se cancele o venza, aparecerá aquí.',
          ),
        ],
      );
    }
    return _grilla(lista, encabezado: encabezado);
  }

  Widget _tarjetaResumen() {
    final esquema = Theme.of(context).colorScheme;
    Widget dato(String valor, String etiqueta, IconData icono) => Expanded(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), shape: BoxShape.circle),
            child: Icon(icono, color: esquema.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(valor, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                Text(etiqueta, style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
              ],
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primarioSuave, AppColors.verdeSuave]),
        borderRadius: BorderRadius.circular(Medidas.radio),
      ),
      child: Row(
        children: [
          dato('${_resumen.compras}', 'compras realizadas', Icons.shopping_bag_outlined),
          dato(soles(_resumen.totalGastado), 'en total', Icons.payments_outlined),
        ],
      ),
    );
  }

  Widget _tarjeta(Reserva r) {
    final color = r.pendiente
        ? AppColors.naranja
        : (r.pagada || r.entregada)
        ? AppColors.verde
        : r.estado == 'expirada'
        ? AppColors.alerta
        : AppColors.textoSuave;
    final urgente = r.pendiente && r.segundosAhora <= 5 * 60;

    return TarjetaBase(
      onTap: () async {
        await abrirReserva(context, r);
        if (mounted) _cargar();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImagenMedicamento(url: r.imagenUrl, tamano: 46, radio: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.medicamentoNombre,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${r.cantidad} × ${soles(r.precioUnitario)} · ${r.boticaNombre}',
                      style: const TextStyle(color: AppColors.textoSuave, fontSize: 13),
                    ),
                  ],
                ),
              ),
              EtiquetaChip(r.estadoTexto, color: color),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (r.pendiente) ...[
                Icon(Icons.timer_outlined, size: 18, color: urgente ? AppColors.alerta : color),
                const SizedBox(width: 4),
                Text(
                  'Paga en ${mmss(r.segundosAhora)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: urgente ? AppColors.alerta : color),
                ),
              ] else if (r.pagada && r.codigo != null) ...[
                const Icon(Icons.qr_code_2, size: 18, color: AppColors.verde),
                const SizedBox(width: 4),
                Text('Código ${r.codigo}', style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.5)),
              ] else
                Text(
                  fechaCorta(r.entregadaEn ?? r.canceladaEn ?? r.creadoEn),
                  style: const TextStyle(fontSize: 12, color: AppColors.textoSuave),
                ),
              if (r.pedidoId != null) ...[
                const SizedBox(width: 8),
                const EtiquetaChip('Carrito', color: AppColors.primario, icono: Icons.shopping_cart_outlined),
              ],
              const Spacer(),
              Text(
                soles(r.total),
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primario),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              Text('Reserva #${r.id}', style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
              const Spacer(),
              const Icon(Icons.sync, size: 14, color: AppColors.textoSuave),
              const SizedBox(width: 4),
              Text(
                'Actualizado ${fechaHora(r.actualizadoEn ?? r.creadoEn)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textoSuave),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
