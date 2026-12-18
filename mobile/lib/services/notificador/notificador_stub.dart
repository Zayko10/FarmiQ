/// Sin notificaciones del sistema en esta plataforma: el aviso se muestra dentro de la app.
class Notificador {
  Notificador._();

  static bool get disponible => false;
  static bool get permitido => false;

  static Future<bool> pedirPermiso() async => false;

  static void mostrar(String titulo, String cuerpo) {}
}
