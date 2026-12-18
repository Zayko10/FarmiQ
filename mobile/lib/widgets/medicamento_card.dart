import 'package:flutter/material.dart';

import '../models/medicamento.dart';
import '../theme/app_theme.dart';
import 'comunes.dart';
import 'imagen_medicamento.dart';

/// Tarjeta de un medicamento en la lista de resultados.
class MedicamentoCard extends StatelessWidget {
  const MedicamentoCard({super.key, required this.medicamento, this.onTap});

  final Medicamento medicamento;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final m = medicamento;

    return TarjetaBase(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ImagenMedicamento(url: m.imagenUrl, categoria: m.categoria, tamano: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.nombre, style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  m.descripcion,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textos.bodySmall?.copyWith(color: AppColors.textoSuave),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    EtiquetaChip(
                      m.disponible ? 'Disponible' : 'Sin stock',
                      color: m.disponible ? AppColors.verde : AppColors.textoSuave,
                    ),
                    if (m.esGenerico) const EtiquetaChip('Genérico', color: AppColors.verde),
                    if (m.requiereReceta) const EtiquetaChip('Con receta', color: AppColors.naranja),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Desde', style: textos.bodySmall?.copyWith(color: AppColors.textoSuave)),
              Text(
                m.precioTexto,
                style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primario),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tarjeta pequeña para listas horizontales (sugerencias, favoritos).
class MedicamentoMini extends StatelessWidget {
  const MedicamentoMini({super.key, required this.medicamento, this.onTap, this.etiqueta});

  final Medicamento medicamento;
  final VoidCallback? onTap;
  final String? etiqueta;

  @override
  Widget build(BuildContext context) {
    final m = medicamento;
    return SizedBox(
      width: 170,
      child: TarjetaBase(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ImagenMedicamento(url: m.imagenUrl, categoria: m.categoria, tamano: 48, radio: 12),
            const SizedBox(height: 10),
            Text(
              m.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              m.principioActivo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textoSuave, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.precioTexto,
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primario),
                  ),
                ),
                if (etiqueta != null) Flexible(child: EtiquetaChip(etiqueta!, color: AppColors.verde)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
