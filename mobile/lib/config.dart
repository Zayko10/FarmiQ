import 'package:flutter/foundation.dart';

// Se puede forzar con: flutter run --dart-define=API_URL=http://192.168.1.50:3000
const String _apiUrlDefinida = String.fromEnvironment('API_URL');

/// Dirección de la API según dónde corre la app.
String get apiBaseUrl {
  if (_apiUrlDefinida.isNotEmpty) return _apiUrlDefinida;
  if (kIsWeb) {
    // Desarrollo (flutter run -d chrome): la API corre aparte en el puerto 3000.
    final base = Uri.base;
    final local = base.host == 'localhost' || base.host == '127.0.0.1';
    if (local && base.port != 80 && base.port != 443) return 'http://${base.host}:3000';
    // Producción (AWS): la web y la API se sirven desde el mismo dominio; el proxy envía /api a la API.
    return Uri.base.origin;
  }
  // El emulador de Android ve la PC en 10.0.2.2
  if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:3000';
  return 'http://localhost:3000';
}
