import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/inventario.dart';
import '../../services/api_client.dart';
import '../../services/panel_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/comunes.dart';
import '../../widgets/adaptativo.dart';
import '../../widgets/estado_vacio.dart';
import '../../widgets/imagen_medicamento.dart';
import 'editar_producto_screen.dart';
import 'importar_excel_screen.dart';
import 'agregar_producto_screen.dart';
import 'nuevo_producto_screen.dart';

const _ambar = AppColors.naranja;

/// HU27: inventario de la botica. Se actualiza el stock y el precio de cada producto.
class PanelInventarioScreen extends StatefulWidget {
  const PanelInventarioScreen({super.key});

  @override
  State<PanelInventarioScreen> createState() => PanelInventarioScreenState();
}

class PanelInventarioScreenState extends State<PanelInventarioScreen> {
  static const _filtros = {
    'todos': 'Todos',
    'sin_stock': 'Sin stock',
    'bajo': 'Stock bajo',
    'desactualizados': 'Sin actualizar',
  };

  final _servicio = PanelService();
  final _busqueda = TextEditingController();
  Timer? _espera;

  List<ItemInventario>? _items;
  String _filtro = 'todos';
  String? _error;

  @override
  void initState() {
    super.initState();
    cargar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _busqueda.dispose();
    super.dispose();
  }

  void aplicarFiltro(String filtro) {
    setState(() => _filtro = filtro);
    cargar();
  }

  Future<void> cargar() async {
    try {
      final lista = await _servicio.inventario(q: _busqueda.text, filtro: _filtro);
      if (!mounted) return;
      setState(() {
        _items = lista;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.mensaje);
    }
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), cargar);
  }

  Future<void> _editar(ItemInventario item) async {
    final actualizado = await showModalBottomSheet<ItemInventario>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _EditarSheet(item: item, servicio: _servicio, onEditarFicha: () => _editarFicha(item)),
      ),
    );
    if (actualizado != null && mounted) {
      mostrarMensaje(context, '${actualizado.nombre} actualizado');
      cargar();
    }
  }

  // HU25: editar datos, imagen y ficha técnica
  Future<void> _editarFicha(ItemInventario item) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EditarProductoScreen(medicamentoId: item.medicamentoId, nombre: item.nombre),
      ),
    );
    if (cambio == true && mounted) cargar();
  }

  // HU28: carga masiva desde Excel
  Future<void> _importar() async {
    final cambio = await Navigator.of(context)
        .push<bool>(MaterialPageRoute<bool>(builder: (_) => const ImportarExcelScreen()));
    if (cambio == true && mounted) cargar();
  }

  Future<void> _agregar() async {
    final opcion = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Agregar del catálogo'),
              subtitle: const Text('El producto ya existe en FarmiQ: solo indica tu stock y precio'),
              onTap: () => Navigator.pop(ctx, 'catalogo'),
            ),
            ListTile(
              leading: const Icon(Icons.table_view_outlined),
              title: const Text('Cargar varios desde Excel'),
              subtitle: const Text('Sube tu hoja de inventario y actualiza todo de una vez'),
              onTap: () => Navigator.pop(ctx, 'excel'),
            ),
            ListTile(
              leading: const Icon(Icons.add_box_outlined),
              title: const Text('Crear producto nuevo'),
              subtitle: const Text('Registra un producto con su información completa'),
              onTap: () => Navigator.pop(ctx, 'nuevo'),
            ),
          ],
        ),
      ),
    );
    if (opcion == null || !mounted) return;
    if (opcion == 'excel') return _importar();

    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => opcion == 'catalogo' ? const AgregarProductoScreen() : const NuevoProductoScreen(),
      ),
    );
    if (cambio == true && mounted) cargar();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;

    Widget lista;
    if (_error != null && items == null) {
      lista = EstadoVacio(
        icono: Icons.wifi_off_outlined,
        titulo: 'No pudimos cargar el inventario',
        mensaje: _error,
        accion: FilledButton(onPressed: cargar, child: const Text('Reintentar')),
      );
    } else if (items == null) {
      lista = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      lista = const EstadoVacio(
        icono: Icons.inventory_2_outlined,
        titulo: 'No hay productos con ese filtro',
        mensaje: 'Cambia el filtro o agrega productos con el botón de abajo.',
      );
    } else {
      final desactualizados = items.where((i) => i.desactualizado).length;
      lista = LayoutBuilder(
        builder: (context, c) {
          final relleno = rellenoAdaptativo(context, arriba: 4, abajo: 90);
          final columnas = columnasPara(c.maxWidth - relleno.horizontal, anchoTarjeta: 420);
          return RefreshIndicator(
            onRefresh: cargar,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // HU27: alerta de productos sin actualizar en las últimas 24 horas
                if (desactualizados > 0 && _filtro != 'desactualizados')
                  SliverPadding(
                    padding: relleno.copyWith(bottom: 10),
                    sliver: SliverToBoxAdapter(
                      child: TarjetaBase(
                        color: AppColors.naranjaSuave,
                        onTap: () => aplicarFiltro('desactualizados'),
                        child: Row(
                          children: [
                            const Icon(Icons.update, color: _ambar),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '$desactualizados producto${desactualizados == 1 ? '' : 's'} sin actualizar hace más de 24 h. '
                                'Revisa su stock antes de que un cliente reserve.',
                                style: const TextStyle(color: AppColors.naranjaOscuro, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: _ambar),
                          ],
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: relleno.copyWith(top: desactualizados > 0 && _filtro != 'desactualizados' ? 0 : relleno.top),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columnas,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 152,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) => _fila(items[i]),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario'),
        actions: [
          TextButton.icon(
            onPressed: _importar,
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('Excel'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _agregar,
        backgroundColor: Theme.of(context).colorScheme.secondary,
        foregroundColor: Theme.of(context).colorScheme.onSecondary,
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      ),
      body: Column(
        children: [
          Padding(
            padding: rellenoAdaptativo(context, arriba: 8, abajo: 4),
            child: TextField(
              controller: _busqueda,
              onChanged: _alEscribir,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o principio activo',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: rellenoAdaptativo(context, arriba: 6, abajo: 6),
              children: [
                for (final f in _filtros.entries) ...[
                  ChoiceChip(label: Text(f.value), selected: _filtro == f.key, onSelected: (_) => aplicarFiltro(f.key)),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(child: lista),
        ],
      ),
    );
  }

  Widget _fila(ItemInventario p) {
    final sinStock = p.disponible <= 0;
    final bajo = !sinStock && p.disponible <= 5;
    final colorStock = sinStock ? AppColors.alerta : (bajo ? _ambar : AppColors.verde);

    return TarjetaBase(
      onTap: () => _editar(p),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ImagenMedicamento(url: p.imagenUrl, categoria: p.categoria, tamano: 48, radio: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  p.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Text(
                  p.descripcion,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textoSuave, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    EtiquetaChip('Físico ${p.stock}', color: AppColors.textoSuave),
                    if (p.stockReservado > 0) EtiquetaChip('Reservado ${p.stockReservado}', color: _ambar),
                    if (p.desactualizado)
                      const EtiquetaChip('Revisar stock', color: _ambar, icono: Icons.warning_amber_rounded),
                    if (p.requiereReceta) const EtiquetaChip('Con receta', color: AppColors.textoSuave),
                  ],
                ),
                const SizedBox(height: 6),
                // HU27 escenario 1: última actualización de cada producto (y quién la hizo)
                Row(
                  children: [
                    Icon(Icons.update, size: 14, color: p.desactualizado ? _ambar : AppColors.textoSuave),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Actualizado ${fechaHora(p.actualizadoEn)}'
                        '${p.actualizadoPor != null ? ' · ${p.actualizadoPor}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: p.desactualizado ? FontWeight.w700 : FontWeight.w500,
                          color: p.desactualizado ? AppColors.naranjaOscuro : AppColors.textoSuave,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${p.disponible}',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: colorStock),
              ),
              Text('disponibles', style: TextStyle(fontSize: 11, color: colorStock)),
              const SizedBox(height: 2),
              Text(soles(p.precio), style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Hoja para cambiar el stock y el precio de un producto.
class _EditarSheet extends StatefulWidget {
  const _EditarSheet({required this.item, required this.servicio, required this.onEditarFicha});

  final ItemInventario item;
  final PanelService servicio;
  final VoidCallback onEditarFicha;

  @override
  State<_EditarSheet> createState() => _EditarSheetState();
}

class _EditarSheetState extends State<_EditarSheet> {
  late final TextEditingController _stock = TextEditingController(text: '${widget.item.stock}');
  late final TextEditingController _precio = TextEditingController(text: widget.item.precio.toStringAsFixed(2));
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _stock.dispose();
    _precio.dispose();
    super.dispose();
  }

  void _sumar(int delta) {
    final actual = int.tryParse(_stock.text) ?? 0;
    final nuevo = actual + delta;
    _stock.text = '${nuevo < 0 ? 0 : nuevo}';
  }

  Future<void> _guardar() async {
    final stock = int.tryParse(_stock.text.trim());
    final precio = double.tryParse(_precio.text.trim().replaceAll(',', '.'));
    if (stock == null || stock < 0) {
      setState(() => _error = 'El stock debe ser un número entero, 0 o mayor.');
      return;
    }
    if (precio == null || precio < 0) {
      setState(() => _error = 'El precio debe ser un número válido.');
      return;
    }

    final navegador = Navigator.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      // Se envía siempre ambos valores: refrescar el inventario también cuenta como "actualizado"
      final actualizado = await widget.servicio.actualizar(widget.item.medicamentoId, stock: stock, precio: precio);
      navegador.pop(actualizado);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final textos = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(i.nombre, style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(i.descripcion, style: textos.bodySmall?.copyWith(color: AppColors.textoSuave)),
            if (i.stockReservado > 0) ...[
              const SizedBox(height: 8),
              Aviso(
                'Hay ${i.stockReservado} unidades reservadas por clientes. El stock físico no puede ser menor a esa cantidad.',
                color: _ambar,
                icono: Icons.lock_clock,
              ),
            ],
            const SizedBox(height: 16),
            Text('Stock físico en la botica', style: textos.labelLarge),
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton.outlined(onPressed: _guardando ? null : () => _sumar(-1), icon: const Icon(Icons.remove)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _stock,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(onPressed: _guardando ? null : () => _sumar(1), icon: const Icon(Icons.add)),
                const SizedBox(width: 4),
                TextButton(onPressed: _guardando ? null : () => _sumar(10), child: const Text('+10')),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _precio,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Precio (S/)', prefixIcon: const Icon(Icons.sell_outlined)),
            ),
            if (_error != null) ...[const SizedBox(height: 10), Aviso(_error!)],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: _guardando ? cargandoEnBoton : const Text('Guardar'),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _guardando
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onEditarFicha();
                    },
              icon: const Icon(Icons.edit_note),
              label: const Text('Editar datos, imagen y ficha técnica'),
            ),
          ],
        ),
      ),
    );
  }
}
