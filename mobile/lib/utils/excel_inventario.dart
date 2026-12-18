import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;

import '../models/inventario.dart';

/// HU28: lectura y armado de la hoja de Excel de inventario.
///
/// Columnas reconocidas (no importa el orden, las mayúsculas ni las tildes):
///   id · nombre · principio activo · concentración · presentación · categoría · genérico · receta · stock · precio
/// Solo "nombre" (o "id"), "stock" y "precio" son obligatorias.
class ExcelInventario {
  ExcelInventario._();

  static const columnas = [
    'id',
    'nombre',
    'principio activo',
    'concentracion',
    'presentacion',
    'categoria',
    'generico',
    'receta',
    'stock',
    'precio',
  ];

  static const _sinonimos = <String, String>{
    'id': 'medicamento_id',
    'medicamento_id': 'medicamento_id',
    'codigo': 'medicamento_id',
    'nombre': 'nombre',
    'producto': 'nombre',
    'medicamento': 'nombre',
    'nombre_comercial': 'nombre',
    'principio_activo': 'principio_activo',
    'principio': 'principio_activo',
    'concentracion': 'concentracion',
    'presentacion': 'presentacion',
    'categoria': 'categoria',
    'generico': 'es_generico',
    'es_generico': 'es_generico',
    'receta': 'requiere_receta',
    'requiere_receta': 'requiere_receta',
    'con_receta': 'requiere_receta',
    'stock': 'stock',
    'cantidad': 'stock',
    'existencias': 'stock',
    'unidades': 'stock',
    'precio': 'precio',
    'precio_s/': 'precio',
    'precio_(s/)': 'precio',
    'precio_soles': 'precio',
    'precio_unitario': 'precio',
  };

  static String _normalizar(String texto) {
    const conTilde = 'áéíóúüñ';
    const sinTilde = 'aeiouun';
    var t = texto.trim().toLowerCase();
    for (var i = 0; i < conTilde.length; i++) {
      t = t.replaceAll(conTilde[i], sinTilde[i]);
    }
    return t.replaceAll(RegExp(r'\s+'), '_');
  }

  /// Convierte el archivo (.xlsx o .csv) en filas listas para enviar a la API.
  /// Lanza [FormatException] con un mensaje para el usuario si el archivo no sirve.
  static List<Map<String, dynamic>> leer(Uint8List bytes, String nombreArchivo) {
    final tabla = nombreArchivo.toLowerCase().endsWith('.csv') ? _leerCsv(bytes) : _leerXlsx(bytes);
    if (tabla.isEmpty) throw const FormatException('El archivo está vacío.');

    final encabezados = tabla.first.map((c) => _sinonimos[_normalizar(c?.toString() ?? '')]).toList();
    if (!encabezados.contains('stock') ||
        !encabezados.contains('precio') ||
        !(encabezados.contains('nombre') || encabezados.contains('medicamento_id'))) {
      throw const FormatException(
        'No encontramos las columnas necesarias. La primera fila debe tener al menos: nombre, stock y precio.',
      );
    }

    final filas = <Map<String, dynamic>>[];
    for (final fila in tabla.skip(1)) {
      final mapa = <String, dynamic>{};
      for (var i = 0; i < encabezados.length && i < fila.length; i++) {
        final clave = encabezados[i];
        final valor = fila[i];
        if (clave == null || valor == null || valor.toString().trim().isEmpty) continue;
        mapa[clave] = valor;
      }
      if (mapa.isNotEmpty) filas.add(mapa);
    }
    if (filas.isEmpty) throw const FormatException('El archivo no tiene filas con datos debajo de los encabezados.');
    return filas;
  }

  static List<List<Object?>> _leerXlsx(Uint8List bytes) {
    final xl.Excel libro;
    try {
      libro = xl.Excel.decodeBytes(bytes);
    } catch (_) {
      throw const FormatException(
        'No pudimos leer el archivo. Guárdalo como Excel (.xlsx) o CSV e inténtalo de nuevo.',
      );
    }
    if (libro.tables.isEmpty) return const [];
    final hoja = libro.tables.values.first;
    return [
      for (final fila in hoja.rows) [for (final celda in fila) _valor(celda?.value)],
    ];
  }

  static Object? _valor(xl.CellValue? v) {
    return switch (v) {
      null => null,
      xl.IntCellValue(:final value) => value,
      xl.DoubleCellValue(:final value) => value,
      xl.BoolCellValue(:final value) => value,
      xl.TextCellValue() => v.toString(),
      _ => v.toString(),
    };
  }

  static List<List<Object?>> _leerCsv(Uint8List bytes) {
    var texto = utf8.decode(bytes, allowMalformed: true);
    if (texto.startsWith('﻿')) texto = texto.substring(1);
    final lineas = const LineSplitter().convert(texto).where((l) => l.trim().isNotEmpty).toList();
    if (lineas.isEmpty) return const [];
    // Excel en español suele guardar CSV con punto y coma
    final separador = lineas.first.split(';').length > lineas.first.split(',').length ? ';' : ',';
    return [for (final l in lineas) _partirCsv(l, separador)];
  }

  static List<Object?> _partirCsv(String linea, String sep) {
    final partes = <Object?>[];
    final actual = StringBuffer();
    var comillas = false;
    for (var i = 0; i < linea.length; i++) {
      final c = linea[i];
      if (c == '"') {
        if (comillas && i + 1 < linea.length && linea[i + 1] == '"') {
          actual.write('"');
          i++;
        } else {
          comillas = !comillas;
        }
      } else if (c == sep && !comillas) {
        partes.add(actual.toString().trim());
        actual.clear();
      } else {
        actual.write(c);
      }
    }
    partes.add(actual.toString().trim());
    return partes;
  }

  /// Hoja de Excel con el inventario actual, para editarla y volver a cargarla.
  static Uint8List plantilla(List<ItemInventario> items) {
    final libro = xl.Excel.createExcel();
    final nombreHoja = libro.getDefaultSheet() ?? 'Sheet1';
    libro.rename(nombreHoja, 'Inventario');
    final hoja = libro['Inventario'];
    hoja.appendRow([for (final c in columnas) xl.TextCellValue(c)]);
    for (final i in items) {
      hoja.appendRow([
        xl.IntCellValue(int.tryParse(i.medicamentoId) ?? 0),
        xl.TextCellValue(i.nombre),
        xl.TextCellValue(i.principioActivo),
        xl.TextCellValue(i.concentracion),
        xl.TextCellValue(i.presentacion),
        xl.TextCellValue(i.categoria),
        xl.TextCellValue(i.esGenerico ? 'sí' : 'no'),
        xl.TextCellValue(i.requiereReceta ? 'sí' : 'no'),
        xl.IntCellValue(i.stock),
        xl.DoubleCellValue(i.precio),
      ]);
    }
    if (items.isEmpty) {
      hoja.appendRow([
        null,
        xl.TextCellValue('Paracetamol MK'),
        xl.TextCellValue('Paracetamol'),
        xl.TextCellValue('500 mg'),
        xl.TextCellValue('Tabletas x 100'),
        xl.TextCellValue('Dolor y fiebre'),
        xl.TextCellValue('sí'),
        xl.TextCellValue('no'),
        xl.IntCellValue(50),
        xl.DoubleCellValue(8.5),
      ]);
    }
    return Uint8List.fromList(libro.encode() ?? const []);
  }
}
