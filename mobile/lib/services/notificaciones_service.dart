import '../models/notificacion.dart';
import 'api_client.dart';

class BandejaNotificaciones {
  const BandejaNotificaciones(this.notificaciones, this.noLeidas);

  final List<Notificacion> notificaciones;
  final int noLeidas;
}

/// HU18: bandeja de notificaciones del cliente.
class NotificacionesService {
  NotificacionesService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  Future<BandejaNotificaciones> listar() async {
    final datos = await _api.get('/api/v1/notificaciones');
    final lista = (datos['notificaciones'] as List<dynamic>? ?? [])
        .map((e) => Notificacion.fromJson(e as Map<String, dynamic>))
        .toList();
    return BandejaNotificaciones(lista, (datos['no_leidas'] as num?)?.toInt() ?? 0);
  }

  Future<void> marcarLeida(String id) => _api.post('/api/v1/notificaciones/$id/leer');

  Future<void> marcarTodas() => _api.post('/api/v1/notificaciones/leer-todas');
}
