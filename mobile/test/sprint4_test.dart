import 'package:farmiq/models/medicamento.dart';
import 'package:farmiq/models/notificacion.dart';
import 'package:farmiq/models/reserva.dart';
import 'package:farmiq/services/carrito.dart';
import 'package:farmiq/widgets/comunes.dart';
import 'package:farmiq/widgets/linea_estado.dart';
import 'package:farmiq/widgets/sugerencias.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _envolver(Widget hijo) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: hijo)));

Medicamento _sugerencia() => Medicamento.fromJson({
  'id': '28',
  'nombre': 'Vitamina C MK',
  'principio_activo': 'Ácido ascórbico',
  'concentracion': '500 mg',
  'presentacion': 'Tabletas x 30',
  'categoria': 'Vitaminas',
  'precio': 10.0,
  'precio_desde': 10.0,
  'disponible': true,
  'stock_disponible': 12,
  'botica_id': '1',
  'botica_nombre': 'Botica Elna',
  'tipo': 'complementario',
});

void main() {
  group('HU08 – Sugerencias', () {
    testWidgets('muestra nombre, presentación, precio y botica', (tester) async {
      await tester.pumpWidget(_envolver(SeccionSugerencias(sugerencias: [_sugerencia()])));
      expect(find.text('Vitamina C MK'), findsOneWidget);
      expect(find.text('500 mg · Tabletas x 30'), findsOneWidget);
      expect(find.text('S/ 10.00'), findsOneWidget);
      expect(find.text('Botica Elna'), findsOneWidget);
      expect(find.text('Complemento'), findsOneWidget);
    });

    testWidgets('sin sugerencias la sección no se muestra', (tester) async {
      await tester.pumpWidget(_envolver(const SeccionSugerencias(sugerencias: [])));
      expect(find.text('También te puede interesar'), findsNothing);
    });

    testWidgets('el botón agrega la sugerencia al carrito respetando el stock', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Carrito.instancia.vaciar();
      await tester.pumpWidget(_envolver(SeccionSugerencias(sugerencias: [_sugerencia()])));
      await tester.tap(find.byTooltip('Agregar al carrito'));
      await tester.pump();
      expect(Carrito.instancia.cantidadDe('1', '28'), 1);
      expect(find.textContaining('se agregó a tu carrito'), findsOneWidget);
      Carrito.instancia.vaciar();
    });
  });

  group('HU12 – Estado con su última actualización', () {
    testWidgets('la línea de estado muestra el estado actual y la hora de actualización', (tester) async {
      final r = Reserva.fromJson({
        'id': 7,
        'estado': 'pagada',
        'cantidad': 1,
        'precio_unitario': 5,
        'total': 5,
        'segundos_restantes': 0,
        'botica_id': 1,
        'botica_nombre': 'Botica Elna',
        'botica_direccion': 'Av. Principal 123',
        'medicamento_id': 2,
        'medicamento_nombre': 'Paracetamol',
        'creado_en': '2026-12-10T14:00:00Z',
        'pagada_en': '2026-12-10T14:05:00Z',
        'actualizado_en': '2026-12-10T14:05:00Z',
      });
      await tester.pumpWidget(_envolver(LineaEstado(reserva: r)));
      expect(find.textContaining('Estado actual: '), findsOneWidget);
      expect(find.textContaining('Actualizado 10 dic'), findsOneWidget);
    });
  });

  group('HU18 – Notificaciones', () {
    test('un aviso por vencer de una reserva pendiente permite ir a pagar', () {
      final n = Notificacion.fromJson({
        'id': 1,
        'tipo': 'por_vencer',
        'titulo': 'Tu reserva está por vencer',
        'mensaje': 'A tu reserva #7 le quedan unos 3 minutos.',
        'reserva_id': 7,
        'reserva_estado': 'pendiente_pago',
        'segundos_restantes': 170,
        'leida': false,
      });
      expect(n.puedePagar, isTrue);
    });

    test('si la reserva ya se pagó o venció, no se ofrece pagar', () {
      final pagada = Notificacion.fromJson({
        'id': 1,
        'tipo': 'por_vencer',
        'titulo': 't',
        'mensaje': 'm',
        'reserva_estado': 'pagada',
        'segundos_restantes': 0,
      });
      final vencida = Notificacion.fromJson({'id': 2, 'tipo': 'vencida', 'titulo': 't', 'mensaje': 'm'});
      expect(pagada.puedePagar, isFalse);
      expect(vencida.puedePagar, isFalse);
    });
  });

  group('Indicador de última actualización del stock', () {
    testWidgets('avisa con más contraste cuando supera 24 horas', (tester) async {
      await tester.pumpWidget(_envolver(const IndicadorActualizacion(minutos: 30 * 60, desactualizado: true)));
      expect(find.textContaining('Confirma con la botica'), findsOneWidget);
      await tester.pumpWidget(_envolver(const IndicadorActualizacion(minutos: 20, desactualizado: false)));
      expect(find.text('Stock actualizado hace 20 min'), findsOneWidget);
    });
  });
}
