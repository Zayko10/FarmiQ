import 'package:flutter/material.dart';

import '../services/notificador/notificador.dart';

import '../models/medicamento.dart';
import '../services/api_client.dart';
import '../services/carrito.dart';
import '../services/medicamentos_service.dart';
import '../services/reservas_service.dart';
import '../services/sesion.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import '../utils/navegacion.dart';
import '../widgets/adaptativo.dart';
import '../widgets/comunes.dart';
import '../widgets/estado_vacio.dart';
import '../widgets/imagen_medicamento.dart';
import '../widgets/sugerencias.dart';
import 'pedido_screen.dart';

/// HU06: carrito de compras. Reúne varios productos y los separa todos juntos por 15 minutos.
class CarritoScreen extends StatefulWidget {
  const CarritoScreen({super.key});

  @override
  State<CarritoScreen> createState() => _CarritoScreenState();
}

class _CarritoScreenState extends State<CarritoScreen> {
  final _reservas = ReservasService();
  final _medicamentos = MedicamentosService();
  final _carrito = Carrito.instancia;

  bool _confirmando = false;
  String? _error;
  List<Medicamento> _sugerencias = const [];
  String? _sugerenciasDe;

  @override
  void initState() {
    super.initState();
    _carrito.cargar();
    _carrito.addListener(_cargarSugerencias);
    _cargarSugerencias();
  }

  @override
  void dispose() {
    _carrito.removeListener(_cargarSugerencias);
    super.dispose();
  }

  // HU08: sugerencias a partir de todos los productos del carrito; se recalculan cuando el carrito cambia.
  // Se prefiere la botica del primer producto para que el pedido se recoja en un solo lugar.
  Future<void> _cargarSugerencias() async {
    if (_carrito.vacio) {
      if (_sugerencias.isNotEmpty && mounted) setState(() => _sugerencias = const []);
      return;
    }
    final ids = _carrito.items.map((i) => i.medicamentoId).toList()..sort();
    final clave = '${ids.join(',')}@${_carrito.items.first.boticaId}';
    if (_sugerenciasDe == clave) return;
    _sugerenciasDe = clave;
    try {
      final lista = await _medicamentos.sugerenciasCarrito(ids, boticaId: _carrito.items.first.boticaId);
      final enCarrito = _carrito.items.map((i) => i.medicamentoId).toSet();
      if (mounted) setState(() => _sugerencias = lista.where((m) => !enCarrito.contains(m.id)).toList());
    } on ApiException {
      // Las sugerencias son opcionales: si fallan, la sección se oculta
    }
  }

  Future<void> _confirmar() async {
    // HU18: permiso para avisar en el navegador cuando la reserva esté por vencer
    Notificador.pedirPermiso();
    if (!Sesion.instancia.autenticado) {
      mostrarMensaje(
        context,
        'Inicia sesión o crea una cuenta para reservar.',
        accion: SnackBarAction(label: 'Iniciar sesión', onPressed: () => irAIniciarSesion(context)),
      );
      return;
    }
    setState(() {
      _confirmando = true;
      _error = null;
    });
    try {
      final r = await _reservas.confirmarCarrito([
        for (final i in _carrito.items)
          ItemPedido(boticaId: i.boticaId, medicamentoId: i.medicamentoId, cantidad: i.cantidad),
      ]);
      _carrito.vaciar();
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PedidoScreen(pedidoId: r.pedido.id, inicial: r.pedido),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _confirmando = false;
        _error = e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _carrito,
      builder: (context, _) {
        final escritorio = esEscritorio(context);
        Widget cuerpo;
        if (_carrito.vacio) {
          cuerpo = EstadoVacio(
            icono: Icons.shopping_cart_outlined,
            titulo: 'Tu carrito está vacío',
            mensaje: 'Busca un medicamento y toca "Agregar al carrito" en la botica que prefieras.',
            accion: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Seguir buscando')),
          );
        } else {
          final lista = _listaProductos();
          final resumen = _resumen();
          cuerpo = escritorio
              ? SingleChildScrollView(
                  padding: rellenoAdaptativo(context),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: lista),
                      const SizedBox(width: 24),
                      Expanded(flex: 2, child: resumen),
                    ],
                  ),
                )
              : ListView(padding: rellenoAdaptativo(context), children: [lista, const SizedBox(height: 16), resumen]);
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('Mi carrito'),
            actions: [
              if (!_carrito.vacio)
                TextButton(onPressed: _confirmando ? null : _carrito.vaciar, child: const Text('Vaciar')),
            ],
          ),
          body: cuerpo,
        );
      },
    );
  }

  Widget _listaProductos() {
    final grupos = _carrito.porBotica;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in grupos.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: Row(
              children: [
                const Icon(Icons.storefront_outlined, size: 18, color: AppColors.textoSuave),
                const SizedBox(width: 6),
                Text('Recoges en ${g.key}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          for (final i in g.value) ...[
            TarjetaBase(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ImagenMedicamento(url: i.imagenUrl, tamano: 52, radio: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (i.descripcion.isNotEmpty)
                          Text(
                            i.descripcion,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.textoSuave),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          '${soles(i.precio)} c/u',
                          style: const TextStyle(fontSize: 13, color: AppColors.textoSuave),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SelectorCantidad(
                        valor: i.cantidad,
                        minimo: 1,
                        maximo: i.stock < Carrito.maxPorProducto ? i.stock : Carrito.maxPorProducto,
                        onCambiar: _confirmando ? null : (v) => _carrito.cambiarCantidad(i.clave, v),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            soles(i.subtotal),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primario),
                          ),
                          IconButton(
                            tooltip: 'Quitar',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: _confirmando ? null : () => _carrito.quitar(i.clave),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (_sugerencias.isNotEmpty) ...[
          const SizedBox(height: 14),
          SeccionSugerencias(
            sugerencias: _sugerencias,
            titulo: 'Completa tu pedido',
            subtitulo: 'Productos con stock que suelen llevarse junto a los de tu carrito',
            enCarrito: true,
          ),
        ],
      ],
    );
  }

  Widget _resumen() {
    final textos = Theme.of(context).textTheme;
    return TarjetaBase(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Resumen', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${_carrito.unidades} unidad${_carrito.unidades == 1 ? '' : 'es'}'),
              Text(soles(_carrito.total)),
            ],
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(
                soles(_carrito.total),
                style: textos.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primario),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Aviso(
            'Al continuar separamos todos tus productos por 15 minutos para que pagues con calma.',
            color: AppColors.primario,
            icono: Icons.timer_outlined,
          ),
          if (_carrito.requiereReceta) ...[
            const SizedBox(height: 8),
            const Aviso(
              'Algunos productos requieren receta médica. Llévala al recogerlos.',
              color: AppColors.naranja,
              icono: Icons.medical_information_outlined,
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 8), Aviso(_error!)],
          const SizedBox(height: 16),
          FilledButton.icon(
            style: estiloReservar,
            onPressed: _confirmando ? null : _confirmar,
            icon: _confirmando ? const SizedBox.shrink() : const Icon(Icons.shopping_bag_outlined),
            label: _confirmando ? cargandoEnBoton : const Text('Separar y continuar al pago'),
          ),
        ],
      ),
    );
  }
}
