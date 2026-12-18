import 'package:web/web.dart' as web;

/// Notificaciones del navegador (HU18). Requieren HTTPS en producción y que el cliente dé permiso.
class Notificador {
  Notificador._();

  static bool get disponible {
    try {
      return web.window.isSecureContext &&
          web.Notification.permission != 'denied';
    } catch (_) {
      return false;
    }
  }

  static bool get permitido {
    try {
      return web.Notification.permission == 'granted';
    } catch (_) {
      return false;
    }
  }

  /// Pide permiso una sola vez (el navegador recuerda la respuesta).
  static Future<bool> pedirPermiso() async {
    try {
      if (!web.window.isSecureContext) return false;
      if (web.Notification.permission == 'default') {
        await web.Notification.requestPermission().toDart;
      }
      return permitido;
    } catch (_) {
      return false;
    }
  }

  static void mostrar(String titulo, String cuerpo) {
    if (!permitido) return;
    try {
      web.Notification(
        titulo,
        web.NotificationOptions(
          body: cuerpo,
          icon: 'icons/Icon-192.png',
          tag: 'farmiq-$titulo',
        ),
      );
    } catch (_) {
      // Si el navegador no lo permite, queda el aviso dentro de la app
    }
  }
}
