// Notificaciones del sistema: en la web usa la API de notificaciones del navegador;
// en otras plataformas no hace nada (el aviso se ve dentro de la app).
export 'notificador_stub.dart' if (dart.library.js_interop) 'notificador_web.dart';
