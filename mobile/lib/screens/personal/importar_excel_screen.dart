import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/inventario.dart';
import '../../services/api_client.dart';
import '../../services/panel_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/excel_inventario.dart';
import '../../utils/formato.dart';
import '../../widgets/adaptativo.dart';
import '../../widgets/comunes.dart';

/// HU28: carga masiva del inventario desde la hoja de Excel que ya usa la botica.
/// 1) Elegir el archivo, 2) ver la vista previa (no guarda nada), 3) confirmar.
class ImportarExcelScreen extends StatefulWidget {
  const ImportarExcelScreen({super.key});

  @override
  State<ImportarExcelScreen> createState() => _ImportarExcelScreenState();
}

class _ImportarExcelScreenState extends State<ImportarExcelScreen> {
  final _servicio = PanelService();

  String? _archivo;
  List<Map<String, dynamic>>? _filas;
  ResultadoImportacion? _vista;
  ResultadoImportacion? _final;
  bool _trabajando = false;
  String? _error;
  List<RegistroImportacion> _historial = const [];

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  Future<void> _cargarHistorial() async {
    try {
      final lista = await _servicio.importaciones();
      if (mounted) setState(() => _historial = lista);
    } on ApiException {
      // El historial es informativo
    }
  }

  Future<void> _elegir() async {
    setState(() {
      _error = null;
      _vista = null;
      _final = null;
    });
    try {
      final elegidos = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'csv'],
        dialogTitle: 'Elige tu hoja de inventario',
      );
      if (elegidos.isEmpty) return;
      final archivo = elegidos.first;
      // HU28 escenario 1: solo se aceptan .xlsx o .csv
      final nombre = archivo.name.toLowerCase();
      if (!nombre.endsWith('.xlsx') && !nombre.endsWith('.csv')) {
        _fallo('El archivo "${archivo.name}" no es válido. Sube una hoja de Excel (.xlsx) o un archivo .csv.');
        return;
      }
      setState(() => _trabajando = true);
      final bytes = await archivo.readAsBytes();
      final filas = ExcelInventario.leer(bytes, archivo.name);
      final vista = await _servicio.importar(filas, simular: true, archivo: archivo.name);
      if (!mounted) return;
      setState(() {
        _archivo = archivo.name;
        _filas = filas;
        _vista = vista;
        _trabajando = false;
      });
    } on FormatException catch (e) {
      if (mounted) _fallo(e.message);
    } on ApiException catch (e) {
      if (mounted) _fallo(e.mensaje);
    } catch (_) {
      if (mounted) _fallo('No pudimos abrir el archivo. Inténtalo de nuevo.');
    }
  }

  void _fallo(String mensaje) {
    setState(() {
      _trabajando = false;
      _error = mensaje;
    });
  }

  Future<void> _guardar() async {
    final filas = _filas;
    if (filas == null) return;
    setState(() => _trabajando = true);
    try {
      final r = await _servicio.importar(filas, archivo: _archivo);
      if (!mounted) return;
      setState(() {
        _final = r;
        _trabajando = false;
      });
      _cargarHistorial();
    } on ApiException catch (e) {
      if (mounted) _fallo(e.mensaje);
    }
  }

  // HU28 escenario 2: se pueden descartar las filas con errores y volver a ver la vista previa
  Future<void> _descartarErrores() async {
    final filas = _filas;
    final vista = _vista;
    if (filas == null || vista == null) return;
    final conError = vista.errores.map((e) => e.fila).toSet();
    final validas = [
      for (var i = 0; i < filas.length; i++)
        if (!conError.contains(i + 2)) filas[i],
    ];
    if (validas.isEmpty) {
      _fallo('Ninguna fila es válida. Corrige el archivo y vuelve a elegirlo.');
      return;
    }
    setState(() {
      _trabajando = true;
      _error = null;
    });
    try {
      final nueva = await _servicio.importar(validas, simular: true, archivo: _archivo);
      if (!mounted) return;
      setState(() {
        _filas = validas;
        _vista = nueva;
        _trabajando = false;
      });
      mostrarMensaje(context, 'Se descartaron ${conError.length} fila(s) con errores.');
    } on ApiException catch (e) {
      if (mounted) _fallo(e.mensaje);
    }
  }

  Future<void> _descargarPlantilla() async {
    setState(() => _trabajando = true);
    try {
      final items = await _servicio.inventario();
      final bytes = ExcelInventario.plantilla(items);
      await FilePicker.saveFile(
        fileName: 'inventario_farmiq.xlsx',
        bytes: bytes,
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        dialogTitle: 'Guardar plantilla',
      );
    } on ApiException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje);
    } catch (_) {
      if (mounted) mostrarMensaje(context, 'No pudimos guardar la plantilla en este dispositivo.');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final r = _final ?? _vista;

    return Scaffold(
      appBar: AppBar(title: const Text('Cargar inventario desde Excel')),
      body: ListView(
        padding: rellenoAdaptativo(context, anchoMaximo: 820),
        children: [
          TarjetaBase(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: AppColors.verdeSuave,
                      child: Icon(Icons.table_view_outlined, color: AppColors.verde),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Usa tu hoja de siempre',
                        style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'La primera fila debe tener los títulos de las columnas. Necesitamos al menos nombre, stock y precio. '
                  'Para crear productos que no están en el catálogo agrega principio activo, concentración, presentación y categoría.',
                  style: TextStyle(color: AppColors.textoSuave),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final c in ExcelInventario.columnas) EtiquetaChip(c, color: AppColors.primario)],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: _trabajando ? null : _elegir,
                      icon: const Icon(Icons.upload_file),
                      label: Text(_archivo == null ? 'Elegir archivo (.xlsx o .csv)' : 'Elegir otro archivo'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _trabajando ? null : _descargarPlantilla,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Descargar plantilla con mi inventario'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_trabajando)
            const Center(
              child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
            ),
          if (_error != null) Aviso(_error!),
          if (r != null && !_trabajando) ...[
            Text(
              _final != null ? 'Listo: inventario actualizado' : 'Vista previa de "$_archivo"',
              style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              _final != null ? (r.mensaje ?? '') : 'Todavía no se guardó nada. Revisa y confirma.',
              style: const TextStyle(color: AppColors.textoSuave),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _dato('${r.actualizados}', 'se actualizan', AppColors.primario),
                _dato('${r.agregados}', 'se agregan', AppColors.verde),
                _dato('${r.creados}', 'productos nuevos', AppColors.verde),
                _dato('${r.sinCambios}', 'sin cambios', AppColors.textoSuave),
                _dato(
                  '${r.errores.length}',
                  'con errores',
                  r.errores.isEmpty ? AppColors.textoSuave : AppColors.alerta,
                ),
              ],
            ),
            if (r.errores.isNotEmpty) ...[
              const SizedBox(height: 16),
              TarjetaBase(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Filas con errores', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    const Text(
                      'Para confirmar, corrige estas filas en tu archivo y vuelve a elegirlo, o descártalas.',
                      style: TextStyle(fontSize: 12, color: AppColors.textoSuave),
                    ),
                    const SizedBox(height: 8),
                    for (final e in r.errores.take(50))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 64,
                              child: Text('Fila ${e.fila}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Expanded(
                              child: Text(e.mensaje, style: const TextStyle(color: AppColors.alerta)),
                            ),
                          ],
                        ),
                      ),
                    if (r.errores.length > 50) Text('… y ${r.errores.length - 50} más'),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_final == null && r.errores.isNotEmpty)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.alerta),
                    onPressed: _descartarErrores,
                    icon: const Icon(Icons.playlist_remove),
                    label: Text('Descartar ${r.errores.length} fila${r.errores.length == 1 ? '' : 's'} con error'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _elegir,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Subir archivo corregido'),
                  ),
                ],
              )
            else if (_final == null)
              FilledButton.icon(
                onPressed: r.correctas == 0 ? null : _guardar,
                icon: const Icon(Icons.check),
                label: Text('Confirmar y guardar ${r.correctas} fila${r.correctas == 1 ? '' : 's'}'),
              )
            else
              FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Volver al inventario')),
          ],
          // HU28 escenario 4: trazabilidad de cada carga (cuándo y quién)
          if (_historial.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Cargas anteriores', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TarjetaBase(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < _historial.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.description_outlined, color: AppColors.primario),
                      title: Text(_historial[i].archivo, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${fechaHora(_historial[i].fecha)} · ${_historial[i].usuario ?? 'Usuario eliminado'}',
                      ),
                      trailing: Text(
                        '${_historial[i].filas} filas',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textoSuave),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dato(String valor, String etiqueta, Color color) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Medidas.radioChico),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valor,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color),
          ),
          Text(etiqueta, style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
        ],
      ),
    );
  }
}
