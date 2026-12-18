import 'package:flutter/material.dart';

import '../../services/api_client.dart';
import '../../services/panel_service.dart';
import '../../widgets/adaptativo.dart';
import '../../widgets/comunes.dart';
import '../../widgets/estado_vacio.dart';
import '../../widgets/imagen_medicamento.dart';
import 'nuevo_producto_screen.dart' show categoriasProducto;

/// HU25: edición del catálogo. El personal corrige nombre, principio activo, presentación,
/// si es genérico, la imagen y la ficha técnica de un producto que vende su botica.
class EditarProductoScreen extends StatefulWidget {
  const EditarProductoScreen({super.key, required this.medicamentoId, this.nombre});

  final String medicamentoId;
  final String? nombre;

  @override
  State<EditarProductoScreen> createState() => _EditarProductoScreenState();
}

class _EditarProductoScreenState extends State<EditarProductoScreen> {
  static const _camposTexto = [
    'nombre',
    'principio_activo',
    'concentracion',
    'presentacion',
    'laboratorio',
    'imagen_url',
    'dosis_referencial',
    'descripcion',
    'indicaciones',
    'contraindicaciones',
    'efectos_adversos',
    'conservacion',
    'prospecto_url',
  ];

  final _servicio = PanelService();
  final Map<String, TextEditingController> _c = {for (final k in _camposTexto) k: TextEditingController()};
  Map<String, dynamic>? _original;
  String _categoria = categoriasProducto.first;
  bool _generico = false;
  bool _receta = false;
  bool _guardando = false;
  String? _error;
  String? _errorCarga;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final m = await _servicio.medicamento(widget.medicamentoId);
      if (!mounted) return;
      setState(() {
        _original = m;
        for (final k in _camposTexto) {
          _c[k]!.text = (m[k] as String?) ?? '';
        }
        final cat = m['categoria'] as String? ?? '';
        _categoria = categoriasProducto.contains(cat) ? cat : 'Otros';
        _generico = m['es_generico'] as bool? ?? false;
        _receta = m['requiere_receta'] as bool? ?? false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorCarga = e.mensaje);
    }
  }

  Future<void> _guardar() async {
    final o = _original;
    if (o == null) return;
    for (final k in ['nombre', 'principio_activo', 'concentracion', 'presentacion']) {
      if (_c[k]!.text.trim().isEmpty) {
        setState(() => _error = 'Completa los campos marcados con *.');
        return;
      }
    }
    // Solo se envía lo que cambió
    final cambios = <String, dynamic>{};
    for (final k in _camposTexto) {
      final nuevo = _c[k]!.text.trim();
      if (nuevo != ((o[k] as String?) ?? '')) cambios[k] = nuevo;
    }
    if (_categoria != o['categoria']) cambios['categoria'] = _categoria;
    if (_generico != o['es_generico']) cambios['es_generico'] = _generico;
    if (_receta != o['requiere_receta']) cambios['requiere_receta'] = _receta;
    if (cambios.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }

    final navegador = Navigator.of(context);
    final mensajero = ScaffoldMessenger.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await _servicio.editarMedicamento(widget.medicamentoId, cambios);
      mensajero.showSnackBar(const SnackBar(content: Text('Producto actualizado')));
      navegador.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    }
  }

  Widget _campo(String clave, String etiqueta, {String? ayuda, int lineas = 1, TextInputType? teclado}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _c[clave],
        minLines: lineas,
        maxLines: lineas == 1 ? 1 : lineas + 2,
        keyboardType: teclado,
        onChanged: clave == 'imagen_url' ? (_) => setState(() {}) : null,
        decoration: InputDecoration(labelText: etiqueta, helperText: ayuda),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titulo = widget.nombre ?? 'Editar producto';
    if (_errorCarga != null) {
      return Scaffold(
        appBar: AppBar(title: Text(titulo)),
        body: EstadoVacio(
          icono: Icons.wifi_off_outlined,
          titulo: 'No pudimos cargar el producto',
          mensaje: _errorCarga,
          accion: FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
        ),
      );
    }
    if (_original == null) {
      return Scaffold(
        appBar: AppBar(title: Text(titulo)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final escritorio = esEscritorio(context);
    final datos = <Widget>[
      const TituloSeccion('Datos del producto', subtitulo: 'Los cambios los verán todos los clientes'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ImagenMedicamento(url: _c['imagen_url']!.text.trim(), categoria: _categoria, tamano: 84, radio: 20),
          const SizedBox(width: 14),
          Expanded(
            child: _campo(
              'imagen_url',
              'Imagen (enlace)',
              ayuda: 'Pega el enlace https de una foto del producto',
              teclado: TextInputType.url,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _campo('nombre', 'Nombre comercial *'),
      _campo('principio_activo', 'Principio activo *'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _campo('concentracion', 'Concentración *')),
          const SizedBox(width: 10),
          Expanded(child: _campo('presentacion', 'Presentación *')),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: _categoria,
          decoration: const InputDecoration(labelText: 'Categoría *'),
          items: [for (final c in categoriasProducto) DropdownMenuItem(value: c, child: Text(c))],
          onChanged: (v) => setState(() => _categoria = v ?? _categoria),
        ),
      ),
      _campo('laboratorio', 'Laboratorio'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Es genérico'),
        value: _generico,
        onChanged: (v) => setState(() => _generico = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Requiere receta médica'),
        value: _receta,
        onChanged: (v) => setState(() => _receta = v),
      ),
    ];
    final ficha = <Widget>[
      const TituloSeccion('Ficha técnica', subtitulo: 'Si la dosis queda vacía, la ficha figura como "no disponible"'),
      _campo('dosis_referencial', 'Dosis referencial', lineas: 2),
      _campo('descripcion', 'Descripción', lineas: 2),
      _campo('indicaciones', 'Para qué se usa', lineas: 2),
      _campo('contraindicaciones', 'Contraindicaciones', lineas: 2),
      _campo('efectos_adversos', 'Efectos adversos', lineas: 2),
      _campo('conservacion', 'Conservación'),
      _campo('prospecto_url', 'Enlace del prospecto', teclado: TextInputType.url),
    ];
    final pie = <Widget>[
      if (_error != null) ...[Aviso(_error!), const SizedBox(height: 12)],
      FilledButton(
        onPressed: _guardando ? null : _guardar,
        child: _guardando ? cargandoEnBoton : const Text('Guardar cambios'),
      ),
      const SizedBox(height: 24),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: ListView(
        padding: rellenoAdaptativo(context, anchoMaximo: escritorio ? 1100 : 760),
        children: escritorio
            ? [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TarjetaBase(child: Column(children: datos)),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: TarjetaBase(child: Column(children: ficha)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(width: 280, child: Column(children: pie)),
                ),
              ]
            : [
                TarjetaBase(child: Column(children: datos)),
                const SizedBox(height: 16),
                TarjetaBase(child: Column(children: ficha)),
                const SizedBox(height: 16),
                ...pie,
              ],
      ),
    );
  }
}
