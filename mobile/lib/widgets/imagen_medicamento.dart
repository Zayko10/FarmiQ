import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ícono y color de cada categoría, para que las tarjetas sean fáciles de reconocer.
({IconData icono, Color color}) estiloCategoria(String? categoria) {
  switch (categoria) {
    case 'Dolor y fiebre':
      return (icono: Icons.thermostat_outlined, color: const Color(0xFFE0733A));
    case 'Dolor muscular':
      return (icono: Icons.accessibility_new_outlined, color: const Color(0xFFD9534F));
    case 'Alergias':
      return (icono: Icons.local_florist_outlined, color: const Color(0xFF8E6BC9));
    case 'Digestivo':
      return (icono: Icons.restaurant_outlined, color: const Color(0xFF3C9D73));
    case 'Tos y gripe':
    case 'Garganta':
    case 'Respiratorio':
      return (icono: Icons.air_outlined, color: const Color(0xFF3A8FD6));
    case 'Vitaminas':
      return (icono: Icons.wb_sunny_outlined, color: const Color(0xFFE2A50E));
    case 'Primeros auxilios':
      return (icono: Icons.healing_outlined, color: const Color(0xFFD64545));
    case 'Antibióticos':
      return (icono: Icons.coronavirus_outlined, color: const Color(0xFF2E8B8B));
    case 'Diabetes':
      return (icono: Icons.bloodtype_outlined, color: const Color(0xFFC2416B));
    case 'Presión arterial':
    case 'Colesterol':
      return (icono: Icons.favorite_outline, color: const Color(0xFFD64560));
    default:
      return (icono: Icons.medication_outlined, color: AppColors.primario);
  }
}

/// Imagen del producto (HU25). Si no hay imagen o no carga, muestra un ícono de su categoría.
class ImagenMedicamento extends StatelessWidget {
  const ImagenMedicamento({super.key, this.url, this.categoria, this.tamano = 64, this.radio = 16});

  final String? url;
  final String? categoria;
  final double tamano;
  final double radio;

  @override
  Widget build(BuildContext context) {
    final estilo = estiloCategoria(categoria);
    final respaldo = Container(
      width: tamano,
      height: tamano,
      decoration: BoxDecoration(
        color: estilo.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radio),
      ),
      child: Icon(estilo.icono, color: estilo.color, size: tamano * 0.5),
    );
    final enlace = url;
    if (enlace == null || enlace.isEmpty) return respaldo;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radio),
      child: Container(
        width: tamano,
        height: tamano,
        color: Colors.white,
        child: Image.network(
          enlace,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => respaldo,
          loadingBuilder: (context, child, progreso) => progreso == null ? child : respaldo,
        ),
      ),
    );
  }
}
