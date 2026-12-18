import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un producto en el carrito (HU06): qué medicamento, de qué botica y cuántas unidades.
class ItemCarrito {
  const ItemCarrito({
    required this.boticaId,
    required this.boticaNombre,
    required this.medicamentoId,
    required this.nombre,
    required this.precio,
    required this.cantidad,
    required this.stock,
    this.descripcion = '',
    this.requiereReceta = false,
    this.imagenUrl,
  });

  final String boticaId;
  final String boticaNombre;
  final String medicamentoId;
  final String nombre;
  final double precio;
  final int cantidad;
  final int stock;
  final String descripcion;
  final bool requiereReceta;
  final String? imagenUrl;

  String get clave => '$boticaId-$medicamentoId';
  double get subtotal => precio * cantidad;

  ItemCarrito conCantidad(int nueva) => ItemCarrito(
    boticaId: boticaId,
    boticaNombre: boticaNombre,
    medicamentoId: medicamentoId,
    nombre: nombre,
    precio: precio,
    cantidad: nueva,
    stock: stock,
    descripcion: descripcion,
    requiereReceta: requiereReceta,
    imagenUrl: imagenUrl,
  );

  Map<String, dynamic> toJson() => {
    'botica_id': boticaId,
    'botica_nombre': boticaNombre,
    'medicamento_id': medicamentoId,
    'nombre': nombre,
    'precio': precio,
    'cantidad': cantidad,
    'stock': stock,
    'descripcion': descripcion,
    'requiere_receta': requiereReceta,
    'imagen_url': imagenUrl,
  };

  factory ItemCarrito.fromJson(Map<String, dynamic> j) => ItemCarrito(
    boticaId: j['botica_id'].toString(),
    boticaNombre: j['botica_nombre'] as String? ?? '',
    medicamentoId: j['medicamento_id'].toString(),
    nombre: j['nombre'] as String? ?? '',
    precio: (j['precio'] as num?)?.toDouble() ?? 0,
    cantidad: (j['cantidad'] as num?)?.toInt() ?? 1,
    stock: (j['stock'] as num?)?.toInt() ?? 1,
    descripcion: j['descripcion'] as String? ?? '',
    requiereReceta: j['requiere_receta'] as bool? ?? false,
    imagenUrl: j['imagen_url'] as String?,
  );
}

/// Carrito de compras del cliente (HU06). Se guarda en el dispositivo hasta confirmar la reserva.
class Carrito extends ChangeNotifier {
  Carrito._();

  static final Carrito instancia = Carrito._();

  static const _clave = 'farmiq_carrito';

  /// Igual que en la API: máximo de unidades por producto y de productos distintos.
  static const int maxPorProducto = 5;
  static const int maxProductos = 10;

  final List<ItemCarrito> _items = [];
  bool _cargado = false;

  List<ItemCarrito> get items => List.unmodifiable(_items);
  bool get vacio => _items.isEmpty;
  int get unidades => _items.fold(0, (s, i) => s + i.cantidad);
  double get total => _items.fold(0.0, (s, i) => s + i.subtotal);
  bool get requiereReceta => _items.any((i) => i.requiereReceta);

  /// Productos agrupados por botica, para mostrar dónde se recoge cada cosa.
  Map<String, List<ItemCarrito>> get porBotica {
    final mapa = <String, List<ItemCarrito>>{};
    for (final i in _items) {
      mapa.putIfAbsent(i.boticaNombre, () => []).add(i);
    }
    return mapa;
  }

  int cantidadDe(String boticaId, String medicamentoId) {
    for (final i in _items) {
      if (i.boticaId == boticaId && i.medicamentoId == medicamentoId) return i.cantidad;
    }
    return 0;
  }

  Future<void> cargar() async {
    if (_cargado) return;
    _cargado = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final texto = prefs.getString(_clave);
      if (texto != null) {
        _items
          ..clear()
          ..addAll((jsonDecode(texto) as List<dynamic>).map((e) => ItemCarrito.fromJson(e as Map<String, dynamic>)));
        notifyListeners();
      }
    } catch (_) {
      // Un carrito dañado se descarta
    }
  }

  Future<void> _guardar() async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_clave, jsonEncode([for (final i in _items) i.toJson()]));
    } catch (_) {}
  }

  /// Agrega unidades. Devuelve un mensaje si no se pudo (límite o stock), o null si todo bien.
  String? agregar(ItemCarrito nuevo) {
    final i = _items.indexWhere((x) => x.clave == nuevo.clave);
    final limite = nuevo.stock < maxPorProducto ? nuevo.stock : maxPorProducto;
    if (i < 0) {
      if (_items.length >= maxProductos) return 'Tu carrito puede tener hasta $maxProductos productos distintos.';
      final cantidad = nuevo.cantidad > limite ? limite : nuevo.cantidad;
      if (cantidad <= 0) return 'Este producto no tiene stock en esta botica.';
      _items.add(nuevo.conCantidad(cantidad));
      _guardar();
      return cantidad < nuevo.cantidad ? 'Solo pudimos agregar $cantidad unidades (máximo por producto).' : null;
    }
    final actual = _items[i];
    final suma = actual.cantidad + nuevo.cantidad;
    if (actual.cantidad >= limite) return 'Ya tienes el máximo de unidades de este producto ($limite).';
    _items[i] = nuevo.conCantidad(suma > limite ? limite : suma);
    _guardar();
    return null;
  }

  void cambiarCantidad(String clave, int cantidad) {
    final i = _items.indexWhere((x) => x.clave == clave);
    if (i < 0) return;
    if (cantidad <= 0) {
      _items.removeAt(i);
    } else {
      final it = _items[i];
      final limite = it.stock < maxPorProducto ? it.stock : maxPorProducto;
      _items[i] = it.conCantidad(cantidad > limite ? limite : cantidad);
    }
    _guardar();
  }

  void quitar(String clave) => cambiarCantidad(clave, 0);

  void vaciar() {
    _items.clear();
    _guardar();
  }
}
