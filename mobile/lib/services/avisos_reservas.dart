import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/notificacion.dart';
import '../models/reserva.dart';
import 'api_client.dart';
import 'eventos.dart';
import 'notificaciones_service.dart';
import 'notificador/notificador.dart';
import 'reservas_service.dart';
import 'sesion.dart';

/// HU18: vigila las reservas pendientes de pago y la bandeja de notificaciones.
/// - Muestra un aviso arriba de cualquier pantalla cuando a una reserva le quedan pocos minutos.
/// - Mantiene el contador de notificaciones sin leer (campana).
/// - En la web, si el cliente dio permiso, muestra además una notificación del navegador.
/// La API genera cada aviso una sola vez y también lo envía por correo.
class AvisosReservas extends ChangeNotifier {
  AvisosReservas._();

  static final AvisosReservas instancia = AvisosReservas._();

  final _servicio = ReservasService();
  final _bandeja = NotificacionesService();
  List<Notificacion> _notificaciones = const [];
  int _noLeidas = 0;
  final Set<String> _vistas = {};
  bool _primeraCarga = true;

  List<Notificacion> get notificaciones => _notificaciones;
  int get noLeidas => _noLeidas;
  Timer? _consulta;
  Timer? _reloj;
  List<Reserva> _pendientes = const [];
  int _avisoMinutos = 5;
  final Set<String> _descartadas = {};
  bool _activo = false;

  /// Reservas que vencen pronto y que la persona no ha descartado.
  List<Reserva> get porVencer => _pendientes
      .where((r) => r.pendiente && r.segundosAhora > 0 && r.segundosAhora <= _avisoMinutos * 60)
      .where((r) => !_descartadas.contains(_grupo(r)))
      .toList();

  int get pendientes => _pendientes.where((r) => r.pendiente && r.segundosAhora > 0).length;

  static String _grupo(Reserva r) => r.pedidoId ?? r.id;

  void iniciar() {
    if (_activo) return;
    _activo = true;
    Eventos.reservasCambiaron.addListener(consultar);
    consultar();
    _consulta = Timer.periodic(const Duration(seconds: 30), (_) => consultar());
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_pendientes.isNotEmpty) notifyListeners();
    });
  }

  void detener() {
    _activo = false;
    Eventos.reservasCambiaron.removeListener(consultar);
    _consulta?.cancel();
    _reloj?.cancel();
    _pendientes = const [];
    _notificaciones = const [];
    _noLeidas = 0;
    _vistas.clear();
    _primeraCarga = true;
    notifyListeners();
  }

  void descartar(Reserva r) {
    _descartadas.add(_grupo(r));
    notifyListeners();
  }

  Future<void> consultar() async {
    final s = Sesion.instancia;
    if (!s.autenticado || s.esPersonal) {
      if (_pendientes.isNotEmpty) {
        _pendientes = const [];
        notifyListeners();
      }
      return;
    }
    try {
      final resultados = await Future.wait([_servicio.listarConResumen(estado: 'pendiente_pago'), _bandeja.listar()]);
      final lista = resultados[0] as ListaReservas;
      final bandeja = resultados[1] as BandejaNotificaciones;
      _pendientes = lista.reservas;
      _avisoMinutos = lista.avisoMinutos;
      _notificaciones = bandeja.notificaciones;
      _noLeidas = bandeja.noLeidas;
      _avisarNuevas();
      notifyListeners();
    } on ApiException {
      // Sin conexión: se intentará en la próxima vuelta
    }
  }

  // Las notificaciones que llegan mientras la app está abierta se muestran también en el navegador
  void _avisarNuevas() {
    for (final n in _notificaciones) {
      if (_vistas.add(n.id) && !_primeraCarga && !n.leida) {
        Notificador.mostrar(n.titulo, n.mensaje);
      }
    }
    _primeraCarga = false;
  }

  Future<void> marcarLeida(Notificacion n) async {
    if (n.leida) return;
    try {
      await _bandeja.marcarLeida(n.id);
    } on ApiException {
      return;
    }
    await consultar();
  }

  Future<void> marcarTodas() async {
    try {
      await _bandeja.marcarTodas();
    } on ApiException {
      return;
    }
    await consultar();
  }
}
