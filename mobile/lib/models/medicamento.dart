/// Medicamento tal como lo devuelve la búsqueda de la API (HU03).
class Medicamento {
  const Medicamento({
    required this.id,
    required this.nombre,
    required this.principioActivo,
    required this.concentracion,
    required this.presentacion,
    required this.esGenerico,
    required this.requiereReceta,
    required this.disponible,
    this.precioDesde,
    this.categoria,
    this.imagenUrl,
    this.tipo,
    this.boticaId,
    this.boticaNombre,
    this.stockDisponible,
  });

  final String id;
  final String nombre;
  final String principioActivo;
  final String concentracion;
  final String presentacion;
  final bool esGenerico;
  final bool requiereReceta;
  final bool disponible;
  final double? precioDesde;
  final String? categoria;
  final String? imagenUrl;

  /// Solo en sugerencias (HU08): "relacionado" o "complementario".
  final String? tipo;

  /// Solo en sugerencias (HU08): botica que lo tiene (la del carrito o la de menor precio).
  final String? boticaId;
  final String? boticaNombre;
  final int? stockDisponible;

  factory Medicamento.fromJson(Map<String, dynamic> json) {
    return Medicamento(
      id: json['id'].toString(),
      nombre: json['nombre'] as String,
      principioActivo: json['principio_activo'] as String? ?? '',
      concentracion: json['concentracion'] as String? ?? '',
      presentacion: json['presentacion'] as String? ?? '',
      esGenerico: json['es_generico'] as bool? ?? false,
      requiereReceta: json['requiere_receta'] as bool? ?? false,
      disponible: json['disponible'] as bool? ?? false,
      precioDesde: (json['precio_desde'] as num?)?.toDouble(),
      categoria: json['categoria'] as String?,
      imagenUrl: json['imagen_url'] as String?,
      tipo: json['tipo'] as String?,
      boticaId: json['botica_id']?.toString(),
      boticaNombre: json['botica_nombre'] as String?,
      stockDisponible: (json['stock_disponible'] as num?)?.toInt(),
    );
  }

  /// Ejemplo: "Paracetamol · 500 mg · Tabletas x 20"
  String get descripcion {
    return [principioActivo, concentracion, presentacion].where((parte) => parte.isNotEmpty).join(' · ');
  }

  String get precioTexto {
    final precio = precioDesde;
    return precio == null ? '—' : 'S/ ${precio.toStringAsFixed(2)}';
  }
}
