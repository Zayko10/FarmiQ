import '../models/inventario.dart';
import 'api_client.dart';

class PanelService {
  PanelService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  Future<ResumenPanel> resumen() async {
    final datos = await _api.get('/api/v1/panel/resumen');
    return ResumenPanel.fromJson(datos);
  }

  /// [filtro]: todos, sin_stock, bajo, desactualizados
  Future<List<ItemInventario>> inventario({String? q, String filtro = 'todos'}) async {
    final datos = await _api.get(
      '/api/v1/panel/inventario',
      consulta: {if (q != null && q.trim().isNotEmpty) 'q': q.trim(), 'filtro': filtro},
    );
    return (datos['productos'] as List<dynamic>? ?? [])
        .map((e) => ItemInventario.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// HU27: actualiza stock y/o precio.
  Future<ItemInventario> actualizar(String medicamentoId, {int? stock, double? precio}) async {
    final datos = await _api.patch(
      '/api/v1/panel/inventario/$medicamentoId',
      cuerpo: {'stock': ?stock, 'precio': ?precio},
    );
    return ItemInventario.fromJson(datos['producto'] as Map<String, dynamic>);
  }

  Future<List<ProductoCatalogo>> buscarCatalogo(String q) async {
    final datos = await _api.get('/api/v1/panel/catalogo', consulta: {'q': q.trim()});
    return (datos['productos'] as List<dynamic>? ?? [])
        .map((e) => ProductoCatalogo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ItemInventario> agregarAlInventario(String medicamentoId, {required int stock, required double precio}) async {
    final datos = await _api.post(
      '/api/v1/panel/inventario',
      cuerpo: {'medicamento_id': medicamentoId, 'stock': stock, 'precio': precio},
    );
    return ItemInventario.fromJson(datos['producto'] as Map<String, dynamic>);
  }

  Future<ItemInventario> crearProducto(Map<String, dynamic> producto) async {
    final datos = await _api.post('/api/v1/panel/medicamentos', cuerpo: producto);
    return ItemInventario.fromJson(datos['producto'] as Map<String, dynamic>);
  }

  /// [estado]: activas, pendiente_pago, pagada, entregada, todas
  Future<List<ReservaPanel>> reservas({String estado = 'activas'}) async {
    final datos = await _api.get('/api/v1/panel/reservas', consulta: {'estado': estado});
    return (datos['reservas'] as List<dynamic>? ?? [])
        .map((e) => ReservaPanel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// HU11: qué reservas corresponden al QR o código, sin entregarlas todavía.
  Future<List<ReservaPanel>> validar(String codigoOQr) async {
    final datos = await _api.post('/api/v1/panel/reservas/validar', cuerpo: {'qr': codigoOQr.trim()});
    return (datos['reservas'] as List<dynamic>? ?? [])
        .map((e) => ReservaPanel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Registra la entrega. Acepta un código, varios o el texto del QR.
  Future<List<ReservaPanel>> entregar(String codigoOQr) async {
    final datos = await _api.post('/api/v1/panel/reservas/entregar', cuerpo: {'qr': codigoOQr.trim()});
    return (datos['reservas'] as List<dynamic>? ?? [])
        .map((e) => ReservaPanel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// HU25: datos completos de un producto, para editarlo.
  Future<Map<String, dynamic>> medicamento(String id) async {
    final datos = await _api.get('/api/v1/panel/medicamentos/$id');
    return datos['medicamento'] as Map<String, dynamic>;
  }

  Future<void> editarMedicamento(String id, Map<String, dynamic> cambios) async {
    await _api.patch('/api/v1/panel/medicamentos/$id', cuerpo: cambios);
  }

  /// HU28: carga masiva. Con [simular] solo devuelve la vista previa.
  Future<ResultadoImportacion> importar(
    List<Map<String, dynamic>> filas, {
    bool simular = false,
    String? archivo,
  }) async {
    final datos = await _api.post(
      '/api/v1/panel/inventario/importar',
      cuerpo: {'filas': filas, 'simular': simular, 'archivo': ?archivo},
    );
    return ResultadoImportacion.fromJson(datos);
  }

  /// HU28: últimas cargas masivas de la botica, con quién las hizo.
  Future<List<RegistroImportacion>> importaciones() async {
    final datos = await _api.get('/api/v1/panel/inventario/importaciones');
    return (datos['importaciones'] as List<dynamic>? ?? [])
        .map((e) => RegistroImportacion.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

class RegistroImportacion {
  const RegistroImportacion({
    required this.archivo,
    required this.filas,
    required this.actualizados,
    required this.agregados,
    required this.creados,
    this.usuario,
    this.fecha,
  });

  final String archivo;
  final int filas;
  final int actualizados;
  final int agregados;
  final int creados;
  final String? usuario;
  final DateTime? fecha;

  factory RegistroImportacion.fromJson(Map<String, dynamic> j) => RegistroImportacion(
    archivo: j['archivo'] as String? ?? 'Archivo sin nombre',
    filas: (j['filas'] as num?)?.toInt() ?? 0,
    actualizados: (j['actualizados'] as num?)?.toInt() ?? 0,
    agregados: (j['agregados'] as num?)?.toInt() ?? 0,
    creados: (j['creados'] as num?)?.toInt() ?? 0,
    usuario: j['usuario_nombre'] as String?,
    fecha: j['creado_en'] is String ? DateTime.tryParse(j['creado_en'] as String)?.toLocal() : null,
  );
}
