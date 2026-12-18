import '../utils/formato.dart';

/// HU18: aviso para el cliente (reserva por vencer o vencida).
class Notificacion {
  const Notificacion({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    required this.leida,
    this.reservaId,
    this.pedidoId,
    this.reservaEstado,
    this.segundosRestantes = 0,
    this.creadoEn,
  });

  final String id;
  final String tipo;
  final String titulo;
  final String mensaje;
  final bool leida;
  final String? reservaId;
  final String? pedidoId;
  final String? reservaEstado;
  final int segundosRestantes;
  final DateTime? creadoEn;

  bool get porVencer => tipo == 'por_vencer';

  /// Se puede ir a pagar si la reserva sigue pendiente.
  bool get puedePagar => porVencer && reservaEstado == 'pendiente_pago' && segundosRestantes > 0;

  factory Notificacion.fromJson(Map<String, dynamic> j) => Notificacion(
    id: j['id'].toString(),
    tipo: j['tipo'] as String? ?? '',
    titulo: j['titulo'] as String? ?? '',
    mensaje: j['mensaje'] as String? ?? '',
    leida: j['leida'] as bool? ?? false,
    reservaId: j['reserva_id']?.toString(),
    pedidoId: j['pedido_id'] as String?,
    reservaEstado: j['reserva_estado'] as String?,
    segundosRestantes: entero(j['segundos_restantes']),
    creadoEn: fecha(j['creado_en']),
  );
}
