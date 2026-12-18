import '../utils/formato.dart';

/// Reserva de un producto en una botica, con plazo para pagar (15 minutos).
class Reserva {
  Reserva({
    required this.id,
    required this.estado,
    required this.cantidad,
    required this.precioUnitario,
    required this.total,
    required this.segundosRestantes,
    required this.boticaId,
    required this.boticaNombre,
    required this.boticaDireccion,
    required this.medicamentoId,
    required this.medicamentoNombre,
    required this.requiereReceta,
    this.codigo,
    this.metodoPago,
    this.concentracion,
    this.presentacion,
    this.pedidoId,
    this.imagenUrl,
    this.creadoEn,
    this.pagadaEn,
    this.entregadaEn,
    this.canceladaEn,
    this.expiraEn,
    this.expiradaEn,
    this.actualizadoEn,
  }) : venceLocal = DateTime.now().add(Duration(seconds: segundosRestantes));

  final String id;
  final String estado;
  final int cantidad;
  final double precioUnitario;
  final double total;
  final int segundosRestantes;
  final String boticaId;
  final String boticaNombre;
  final String boticaDireccion;
  final String medicamentoId;
  final String medicamentoNombre;
  final bool requiereReceta;
  final String? codigo;
  final String? metodoPago;
  final String? concentracion;
  final String? presentacion;

  /// HU06: reservas creadas juntas desde el carrito comparten pedido.
  final String? pedidoId;
  final String? imagenUrl;

  /// HU12: momentos de cada etapa.
  final DateTime? creadoEn;
  final DateTime? pagadaEn;
  final DateTime? entregadaEn;
  final DateTime? canceladaEn;
  final DateTime? expiraEn;
  final DateTime? expiradaEn;

  /// HU12: fecha y hora de la última actualización del estado.
  final DateTime? actualizadoEn;

  /// Momento en que vence según el reloj del dispositivo (calculado con los segundos que dio la API,
  /// así no depende de que el reloj del teléfono esté bien).
  final DateTime venceLocal;

  bool get pendiente => estado == 'pendiente_pago';
  bool get pagada => estado == 'pagada';
  bool get entregada => estado == 'entregada';
  bool get terminada => estado == 'entregada' || estado == 'expirada' || estado == 'cancelada';

  int get segundosAhora {
    if (!pendiente) return 0;
    final s = venceLocal.difference(DateTime.now()).inSeconds;
    return s < 0 ? 0 : s;
  }

  String get descripcionProducto =>
      [concentracion, presentacion].whereType<String>().where((p) => p.isNotEmpty).join(' · ');

  String get estadoTexto => textoEstado(estado);

  static String textoEstado(String estado) {
    switch (estado) {
      case 'pendiente_pago':
        return 'Pendiente de pago';
      case 'pagada':
        return 'Pagada · por recoger';
      case 'entregada':
        return 'Entregada';
      case 'expirada':
        return 'Vencida';
      case 'cancelada':
        return 'Cancelada';
      default:
        return estado;
    }
  }

  factory Reserva.fromJson(Map<String, dynamic> json) {
    return Reserva(
      id: json['id'].toString(),
      estado: json['estado'] as String,
      cantidad: entero(json['cantidad'], 1),
      precioUnitario: decimal(json['precio_unitario']) ?? 0,
      total: decimal(json['total']) ?? 0,
      segundosRestantes: entero(json['segundos_restantes']),
      boticaId: json['botica_id'].toString(),
      boticaNombre: json['botica_nombre'] as String? ?? '',
      boticaDireccion: json['botica_direccion'] as String? ?? '',
      medicamentoId: json['medicamento_id'].toString(),
      medicamentoNombre: json['medicamento_nombre'] as String? ?? '',
      requiereReceta: json['requiere_receta'] as bool? ?? false,
      codigo: json['codigo'] as String?,
      metodoPago: json['metodo_pago'] as String?,
      concentracion: json['concentracion'] as String?,
      presentacion: json['presentacion'] as String?,
      pedidoId: json['pedido_id'] as String?,
      imagenUrl: json['imagen_url'] as String?,
      creadoEn: fecha(json['creado_en']),
      pagadaEn: fecha(json['pagada_en']),
      entregadaEn: fecha(json['entregada_en']),
      canceladaEn: fecha(json['cancelada_en']),
      expiraEn: fecha(json['expira_en']),
      expiradaEn: fecha(json['expirada_en']),
      actualizadoEn: fecha(json['actualizado_en']),
    );
  }
}

/// HU06: varias reservas confirmadas juntas desde el carrito. Se pagan con un solo cobro.
class Pedido {
  Pedido({
    required this.id,
    required this.reservas,
    required this.total,
    required this.totalPorPagar,
    required this.segundosRestantes,
    required this.pendientePago,
  }) : venceLocal = DateTime.now().add(Duration(seconds: segundosRestantes));

  final String id;
  final List<Reserva> reservas;
  final double total;
  final double totalPorPagar;
  final int segundosRestantes;
  final bool pendientePago;
  final DateTime venceLocal;

  int get segundosAhora {
    if (!pendientePago) return 0;
    final s = venceLocal.difference(DateTime.now()).inSeconds;
    return s < 0 ? 0 : s;
  }

  /// Códigos de retiro de lo ya pagado (van dentro del QR).
  List<String> get codigos => reservas.map((r) => r.codigo).whereType<String>().toList();

  factory Pedido.fromJson(Map<String, dynamic> json) {
    return Pedido(
      id: json['id'] as String,
      reservas: (json['reservas'] as List<dynamic>? ?? [])
          .map((e) => Reserva.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: decimal(json['total']) ?? 0,
      totalPorPagar: decimal(json['total_por_pagar']) ?? 0,
      segundosRestantes: entero(json['segundos_restantes']),
      pendientePago: json['pendiente_pago'] as bool? ?? false,
    );
  }
}

/// HU21: totales del historial del cliente.
class ResumenReservas {
  const ResumenReservas({this.compras = 0, this.totalGastado = 0, this.pendientesPago = 0, this.porRecoger = 0});

  final int compras;
  final double totalGastado;
  final int pendientesPago;
  final int porRecoger;

  factory ResumenReservas.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ResumenReservas();
    return ResumenReservas(
      compras: entero(json['compras']),
      totalGastado: decimal(json['total_gastado']) ?? 0,
      pendientesPago: entero(json['pendientes_pago']),
      porRecoger: entero(json['por_recoger']),
    );
  }
}

/// Texto que va dentro del código QR de retiro (HU10). El panel de la botica lo lee (HU11).
String contenidoQr(List<String> codigos) => 'FARMIQ:${codigos.join(',')}';
