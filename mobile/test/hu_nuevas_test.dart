import 'dart:convert';
import 'dart:typed_data';

import 'package:farmiq/app.dart';
import 'package:farmiq/models/reserva.dart';
import 'package:farmiq/services/carrito.dart';
import 'package:farmiq/services/sesion.dart';
import 'package:farmiq/utils/excel_inventario.dart';
import 'package:farmiq/widgets/linea_estado.dart';
import 'package:farmiq/widgets/qr_retiro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ItemCarrito _item({String med = '1', int cantidad = 1, int stock = 10}) => ItemCarrito(
      boticaId: '7',
      boticaNombre: 'Botica Elna',
      medicamentoId: med,
      nombre: 'Producto $med',
      precio: 2.5,
      cantidad: cantidad,
      stock: stock,
    );

Reserva _reserva(String estado, {String? codigo}) => Reserva.fromJson({
      'id': 1,
      'estado': estado,
      'cantidad': 2,
      'precio_unitario': 3.5,
      'total': 7,
      'segundos_restantes': estado == 'pendiente_pago' ? 600 : 0,
      'botica_id': 7,
      'botica_nombre': 'Botica Elna',
      'botica_direccion': 'Av. Siempre Viva 123',
      'medicamento_id': 3,
      'medicamento_nombre': 'Buscapina',
      'requiere_receta': false,
      'codigo': codigo,
      'creado_en': '2026-11-24T10:00:00Z',
      'pagada_en': estado == 'pagada' || estado == 'entregada' ? '2026-11-24T10:05:00Z' : null,
      'entregada_en': estado == 'entregada' ? '2026-11-24T12:00:00Z' : null,
    });

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Carrito.instancia.vaciar();
  });

  group('HU06 – Carrito', () {
    test('suma unidades del mismo producto y respeta el máximo por producto', () {
      final c = Carrito.instancia;
      expect(c.agregar(_item(cantidad: 2)), isNull);
      expect(c.agregar(_item(cantidad: 2)), isNull);
      expect(c.items.single.cantidad, 4);
      c.agregar(_item(cantidad: 3));
      expect(c.items.single.cantidad, Carrito.maxPorProducto);
      expect(c.total, closeTo(2.5 * Carrito.maxPorProducto, 0.001));
    });

    test('no deja pasar del stock de la botica y quita con cantidad 0', () {
      final c = Carrito.instancia;
      c.agregar(_item(med: '2', cantidad: 4, stock: 2));
      expect(c.cantidadDe('7', '2'), 2);
      c.cambiarCantidad('7-2', 0);
      expect(c.vacio, isTrue);
    });
  });

  group('HU10 – QR de retiro', () {
    test('el QR lleva el prefijo de FarmiQ y todos los códigos', () {
      expect(contenidoQr(['ABC234', 'XYZ789']), 'FARMIQ:ABC234,XYZ789');
    });

    testWidgets('muestra el QR y el código en texto', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: QrRetiro(codigos: ['ABC234']))));
      expect(find.text('ABC234'), findsOneWidget);
      expect(find.text('Pago confirmado'), findsOneWidget);
    });
  });

  group('HU12 – Seguimiento del estado', () {
    testWidgets('una reserva entregada muestra las tres etapas', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: LineaEstado(reserva: _reserva('entregada', codigo: 'ABC234'))),
      ));
      expect(find.text('Reservada'), findsOneWidget);
      expect(find.text('Pagada'), findsOneWidget);
      expect(find.text('Entregada'), findsOneWidget);
    });

    testWidgets('una reserva cancelada lo indica', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LineaEstado(reserva: _reserva('cancelada')))));
      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.text('Entregada'), findsNothing);
    });
  });

  group('HU28 – Lectura del Excel', () {
    test('lee un CSV con punto y coma, tildes y nombres de columna distintos', () {
      final csv = 'Producto;Concentración;Cantidad;Precio (S/)\nParacetamol MK;500 mg;30;"1,50"\n;;;\n';
      final filas = ExcelInventario.leer(Uint8List.fromList(utf8.encode(csv)), 'inventario.csv');
      expect(filas, hasLength(1));
      expect(filas.first['nombre'], 'Paracetamol MK');
      expect(filas.first['concentracion'], '500 mg');
      expect(filas.first['stock'], '30');
      expect(filas.first['precio'], '1,50');
    });

    test('rechaza un archivo sin las columnas necesarias', () {
      final csv = 'a,b\n1,2\n';
      expect(
        () => ExcelInventario.leer(Uint8List.fromList(utf8.encode(csv)), 'x.csv'),
        throwsA(isA<FormatException>()),
      );
    });

    test('la plantilla generada se puede volver a leer', () {
      final bytes = ExcelInventario.plantilla(const []);
      final filas = ExcelInventario.leer(bytes, 'plantilla.xlsx');
      expect(filas.first['nombre'], 'Paracetamol MK');
      expect(filas.first['stock'], 50);
    });
  });

  group('Diseño adaptable', () {
    testWidgets('en escritorio la navegación va en una barra lateral con el carrito', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await Sesion.instancia.cerrar();
      Sesion.instancia.entrarComoInvitado();
      await tester.pumpWidget(FarmiQApp(tema: ThemeData(useMaterial3: true)));
      await _asentar(tester);

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Mi carrito'), findsOneWidget);
      for (final etiqueta in ['Inicio', 'Buscar', 'Sedes', 'Reservas', 'Mi cuenta']) {
        expect(find.text(etiqueta), findsWidgets);
      }
    });

    testWidgets('en el teléfono se usa la barra inferior', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await Sesion.instancia.cerrar();
      Sesion.instancia.entrarComoInvitado();
      await tester.pumpWidget(FarmiQApp(tema: ThemeData(useMaterial3: true)));
      await _asentar(tester);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Avanza la animación unos instantes. No se usa pumpAndSettle porque la pestaña Sedes,
/// oculta, mantiene un indicador de carga animado mientras espera la ubicación.
Future<void> _asentar(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
