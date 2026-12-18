import 'package:flutter/material.dart';

import '../models/medicamento.dart';
import '../screens/carrito_screen.dart';
import '../screens/detalle_screen.dart';
import '../services/carrito.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'comunes.dart';
import 'imagen_medicamento.dart';

/// HU08: fila horizontal de productos sugeridos. Si la lista está vacía no se muestra nada (escenario 4).
class SeccionSugerencias extends StatelessWidget {
  const SeccionSugerencias({
    super.key,
    required this.sugerencias,
    this.titulo = 'También te puede interesar',
    this.subtitulo = 'Productos relacionados y que suelen llevarse juntos',
    this.enCarrito = false,
  });

  final List<Medicamento> sugerencias;
  final bool enCarrito;
  final String titulo;
  final String subtitulo;

  @override
  Widget build(BuildContext context) {
    if (sugerencias.isEmpty) return const SizedBox.shrink();
    final textos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: AppColors.acentoSuave, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.auto_awesome_outlined, size: 18, color: AppColors.acento),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(subtitulo, style: textos.bodySmall?.copyWith(color: AppColors.textoSuave)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 214,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: sugerencias.length,
            separatorBuilder: (context, i) => const SizedBox(width: 12),
            itemBuilder: (context, i) => TarjetaSugerencia(medicamento: sugerencias[i], enCarrito: enCarrito),
          ),
        ),
      ],
    );
  }
}

/// Tarjeta de un producto sugerido: nombre, presentación, precio y botica (escenario 1),
/// con acceso al detalle y botón para agregarlo al carrito respetando el stock (escenario 3).
class TarjetaSugerencia extends StatelessWidget {
  const TarjetaSugerencia({super.key, required this.medicamento, this.enCarrito = false});

  final Medicamento medicamento;
  final bool enCarrito;

  void _agregar(BuildContext context) {
    final m = medicamento;
    final boticaId = m.boticaId;
    if (boticaId == null) return;
    final error = Carrito.instancia.agregar(
      ItemCarrito(
        boticaId: boticaId,
        boticaNombre: m.boticaNombre ?? '',
        medicamentoId: m.id,
        nombre: m.nombre,
        precio: m.precioDesde ?? 0,
        cantidad: 1,
        stock: m.stockDisponible ?? 1,
        descripcion: [m.concentracion, m.presentacion].where((t) => t.isNotEmpty).join(' · '),
        requiereReceta: m.requiereReceta,
        imagenUrl: m.imagenUrl,
      ),
    );
    mostrarMensaje(
      context,
      error ?? '${m.nombre} se agregó a tu carrito',
      accion: error == null && !enCarrito
          ? SnackBarAction(
              label: 'Ver carrito',
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CarritoScreen())),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = medicamento;
    final complemento = m.tipo == 'complementario';
    return SizedBox(
      width: 196,
      child: TarjetaBase(
        padding: const EdgeInsets.all(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DetalleScreen(medicamentoId: m.id, nombre: m.nombre),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ImagenMedicamento(url: m.imagenUrl, categoria: m.categoria, tamano: 44, radio: 12),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: EtiquetaChip(
                        complemento ? 'Complemento' : 'Relacionado',
                        color: complemento ? AppColors.naranja : AppColors.primario,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              m.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              [m.concentracion, m.presentacion].where((t) => t.isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textoSuave, fontSize: 12),
            ),
            const SizedBox(height: 6),
            if (m.boticaNombre != null)
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 14, color: AppColors.textoSuave),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      m.boticaNombre!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textoSuave, fontSize: 12),
                    ),
                  ),
                ],
              ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    soles(m.precioDesde),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.primario),
                  ),
                ),
                if (m.boticaId != null)
                  IconButton.filled(
                    tooltip: 'Agregar al carrito',
                    style: IconButton.styleFrom(backgroundColor: AppColors.acento, foregroundColor: Colors.white),
                    onPressed: () => _agregar(context),
                    icon: const Icon(Icons.add_shopping_cart, size: 20),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
