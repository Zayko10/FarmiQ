import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/formato.dart';

/// Etiqueta de color (Genérico, Con receta, Disponible...).
class EtiquetaChip extends StatelessWidget {
  const EtiquetaChip(this.texto, {super.key, required this.color, this.icono});

  final String texto;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: 14, color: color), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Recuadro de aviso (error, información o advertencia).
class Aviso extends StatelessWidget {
  const Aviso(this.mensaje, {super.key, this.color = AppColors.alerta, this.icono = Icons.error_outline});

  final String mensaje;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Medidas.radioChico),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mensaje,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta blanca con borde suave, el contenedor básico de las listas.
class TarjetaBase extends StatelessWidget {
  const TarjetaBase({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Medidas.radio), boxShadow: sombraSuave),
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Medidas.radio),
          side: const BorderSide(color: AppColors.borde),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Título de sección con texto de apoyo opcional y una acción a la derecha.
class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.texto, {super.key, this.subtitulo, this.accion});

  final String texto;
  final String? subtitulo;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(texto, style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                if (subtitulo != null) Text(subtitulo!, style: textos.bodySmall?.copyWith(color: AppColors.textoSuave)),
              ],
            ),
          ),
          ?accion,
        ],
      ),
    );
  }
}

/// Selector de cantidad con botones − y +.
class SelectorCantidad extends StatelessWidget {
  const SelectorCantidad({super.key, required this.valor, required this.onCambiar, this.minimo = 1, this.maximo = 99});

  final int valor;
  final ValueChanged<int>? onCambiar;
  final int minimo;
  final int maximo;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    Widget boton(IconData icono, int nuevo, bool activo) => SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: activo ? esquema.primary.withValues(alpha: 0.10) : AppColors.fondo,
          foregroundColor: esquema.primary,
        ),
        onPressed: activo && onCambiar != null ? () => onCambiar!(nuevo) : null,
        icon: Icon(icono, size: 18),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        boton(Icons.remove, valor - 1, valor > minimo),
        SizedBox(
          width: 36,
          child: Text(
            '$valor',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
        boton(Icons.add, valor + 1, valor < maximo),
      ],
    );
  }
}

/// Indicador de carga dentro de un botón.
const Widget cargandoEnBoton = SizedBox(
  height: 22,
  width: 22,
  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
);

void mostrarMensaje(BuildContext context, String mensaje, {SnackBarAction? accion}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje), action: accion));
}

/// Indicador de la última actualización del stock (feedback del Sprint 1: más contraste y tamaño).
/// En verde si está al día; en naranja con un aviso si supera las 24 horas.
class IndicadorActualizacion extends StatelessWidget {
  const IndicadorActualizacion({super.key, required this.minutos, required this.desactualizado});

  final int minutos;
  final bool desactualizado;

  @override
  Widget build(BuildContext context) {
    final color = desactualizado ? AppColors.naranjaOscuro : AppColors.primarioOscuro;
    final fondo = desactualizado ? AppColors.naranjaSuave : AppColors.primarioSuave;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(desactualizado ? Icons.warning_amber_rounded : Icons.update, size: 18, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              desactualizado
                  ? 'Stock actualizado ${tiempoRelativo(minutos)}. Confirma con la botica antes de ir.'
                  : 'Stock actualizado ${tiempoRelativo(minutos)}',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
