import '../models/reserva.dart';
import 'api_client.dart';
import 'eventos.dart';

/// Datos de pago que escribe el cliente.
class DatosPago {
  const DatosPago.tarjeta({required String numero, required String vencimiento, required String cvv})
    : metodo = 'tarjeta',
      numeroTarjeta = numero,
      vencimientoTarjeta = vencimiento,
      cvvTarjeta = cvv,
      celular = null;

  const DatosPago.billetera({required this.metodo, required this.celular})
    : numeroTarjeta = null,
      vencimientoTarjeta = null,
      cvvTarjeta = null;

  final String metodo;
  final String? numeroTarjeta;
  final String? vencimientoTarjeta;
  final String? cvvTarjeta;
  final String? celular;

  Map<String, dynamic> toJson() => {
    'metodo': metodo,
    if (numeroTarjeta != null) 'numero_tarjeta': numeroTarjeta,
    if (vencimientoTarjeta != null) 'vencimiento': vencimientoTarjeta,
    if (cvvTarjeta != null) 'cvv': cvvTarjeta,
    if (celular != null) 'celular': celular,
  };
}

class ResultadoReserva {
  const ResultadoReserva(this.reserva, this.mensaje);
  final Reserva reserva;
  final String? mensaje;
}

class ResultadoPedido {
  const ResultadoPedido(this.pedido, this.mensaje);
  final Pedido pedido;
  final String? mensaje;
}

/// Lista de reservas con los totales del historial (HU21).
class ListaReservas {
  const ListaReservas(this.reservas, this.resumen, {this.avisoMinutos = 5});
  final List<Reserva> reservas;
  final ResumenReservas resumen;
  final int avisoMinutos;
}

/// Un producto del carrito que se envía para confirmar.
class ItemPedido {
  const ItemPedido({required this.boticaId, required this.medicamentoId, required this.cantidad});
  final String boticaId;
  final String medicamentoId;
  final int cantidad;

  Map<String, dynamic> toJson() => {'botica_id': boticaId, 'medicamento_id': medicamentoId, 'cantidad': cantidad};
}

class ReservasService {
  ReservasService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// Separa el stock por 15 minutos.
  Future<ResultadoReserva> crear({
    required String boticaId,
    required String medicamentoId,
    required int cantidad,
  }) async {
    final datos = await _api.post(
      '/api/v1/reservas',
      cuerpo: {'botica_id': boticaId, 'medicamento_id': medicamentoId, 'cantidad': cantidad},
    );
    Eventos.avisarReservas();
    return ResultadoReserva(Reserva.fromJson(datos['reserva'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }

  Future<List<Reserva>> listar() async => (await listarConResumen()).reservas;

  /// [estado]: todas, activas, historial, pendiente_pago, pagada, entregada, expirada, cancelada.
  /// [desde] y [hasta] (HU21) filtran por la fecha en que se hizo la reserva.
  Future<ListaReservas> listarConResumen({String estado = 'todas', DateTime? desde, DateTime? hasta}) async {
    String dia(DateTime f) =>
        '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';
    final datos = await _api.get(
      '/api/v1/reservas',
      consulta: {'estado': estado, if (desde != null) 'desde': dia(desde), if (hasta != null) 'hasta': dia(hasta)},
    );
    final lista = (datos['reservas'] as List<dynamic>? ?? [])
        .map((e) => Reserva.fromJson(e as Map<String, dynamic>))
        .toList();
    return ListaReservas(
      lista,
      ResumenReservas.fromJson(datos['resumen'] as Map<String, dynamic>?),
      avisoMinutos: (datos['aviso_minutos'] as num?)?.toInt() ?? 5,
    );
  }

  /// HU06: confirma el carrito. Todo el stock queda separado 15 minutos en un solo pedido.
  Future<ResultadoPedido> confirmarCarrito(List<ItemPedido> items) async {
    final datos = await _api.post(
      '/api/v1/reservas/carrito',
      cuerpo: {
        'items': [for (final i in items) i.toJson()],
      },
    );
    Eventos.avisarReservas();
    return ResultadoPedido(Pedido.fromJson(datos['pedido'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }

  Future<Pedido> obtenerPedido(String id) async {
    final datos = await _api.get('/api/v1/reservas/pedidos/$id');
    return Pedido.fromJson(datos['pedido'] as Map<String, dynamic>);
  }

  Future<ResultadoPedido> pagarPedido(String id, DatosPago pago) async {
    final datos = await _api.post('/api/v1/reservas/pedidos/$id/pagar', cuerpo: pago.toJson());
    Eventos.avisarReservas();
    return ResultadoPedido(Pedido.fromJson(datos['pedido'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }

  Future<ResultadoPedido> cancelarPedido(String id) async {
    final datos = await _api.post('/api/v1/reservas/pedidos/$id/cancelar');
    Eventos.avisarReservas();
    return ResultadoPedido(Pedido.fromJson(datos['pedido'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }

  Future<Reserva> obtener(String id) async {
    final datos = await _api.get('/api/v1/reservas/$id');
    return Reserva.fromJson(datos['reserva'] as Map<String, dynamic>);
  }

  Future<ResultadoReserva> pagar(String id, DatosPago pago) async {
    final datos = await _api.post('/api/v1/reservas/$id/pagar', cuerpo: pago.toJson());
    Eventos.avisarReservas();
    return ResultadoReserva(Reserva.fromJson(datos['reserva'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }

  Future<ResultadoReserva> cancelar(String id) async {
    final datos = await _api.post('/api/v1/reservas/$id/cancelar');
    Eventos.avisarReservas();
    return ResultadoReserva(Reserva.fromJson(datos['reserva'] as Map<String, dynamic>), datos['mensaje'] as String?);
  }
}
