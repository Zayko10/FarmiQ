import 'package:flutter/material.dart';

import '../models/reserva.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';

/// HU12: muestra en qué etapa está la reserva (reservada → pagada → entregada),
/// o si terminó cancelada o vencida.
class LineaEstado extends StatelessWidget {
  const LineaEstado({super.key, required this.reserva});

  final Reserva reserva;

  @override
  Widget build(BuildContext context) {
    final r = reserva;
    final pasos = <_Paso>[
      _Paso('Reservada', 'Stock separado por 15 minutos', fechaHora(r.creadoEn), true, Icons.shopping_bag_outlined),
    ];

    if (r.estado == 'cancelada') {
      pasos.add(
        _Paso(
          'Cancelada',
          'Cancelaste la reserva y el stock se liberó',
          fechaHora(r.canceladaEn),
          true,
          Icons.cancel_outlined,
          color: AppColors.textoSuave,
        ),
      );
    } else if (r.estado == 'expirada') {
      pasos.add(
        _Paso(
          'Vencida',
          'No se pagó a tiempo y el stock se liberó',
          fechaHora(r.expiradaEn ?? r.expiraEn),
          true,
          Icons.timer_off_outlined,
          color: AppColors.alerta,
        ),
      );
    } else {
      pasos.add(
        _Paso(
          'Pagada',
          r.pendiente ? 'Esperando tu pago' : 'Pago confirmado${r.metodoPago != null ? ' con ${r.metodoPago}' : ''}',
          fechaHora(r.pagadaEn),
          !r.pendiente,
          Icons.credit_card,
          actual: r.pendiente,
        ),
      );
      pasos.add(
        _Paso(
          'Entregada',
          r.entregada ? 'Recogiste tu pedido en ${r.boticaNombre}' : 'Muestra tu QR en ${r.boticaNombre}',
          fechaHora(r.entregadaEn),
          r.entregada,
          Icons.verified_outlined,
          actual: r.pagada,
        ),
      );
    }

    final enCurso = r.pendiente || r.pagada;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // HU12 escenario 1: estado vigente con la fecha y hora de su última actualización
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: AppColors.fondo, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const Icon(Icons.sync, size: 18, color: AppColors.primario),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Estado actual: '),
                      TextSpan(
                        text: r.estadoTexto,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: '  ·  Actualizado ${fechaHora(r.actualizadoEn ?? r.creadoEn)}'),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13, color: AppColors.texto),
                ),
              ),
              if (enCurso)
                const Tooltip(
                  message: 'Esta pantalla se actualiza sola',
                  child: Icon(Icons.wifi_tethering, size: 16, color: AppColors.verde),
                ),
            ],
          ),
        ),
        for (var i = 0; i < pasos.length; i++) _fila(context, pasos[i], ultimo: i == pasos.length - 1),
      ],
    );
  }

  Widget _fila(BuildContext context, _Paso p, {required bool ultimo}) {
    final esquema = Theme.of(context).colorScheme;
    final color = p.color ?? (p.hecho ? AppColors.verde : (p.actual ? esquema.primary : AppColors.borde));
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: p.hecho || p.actual ? color.withValues(alpha: 0.14) : AppColors.fondo,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: p.actual ? 2 : 1),
                  ),
                  child: Icon(
                    p.hecho ? Icons.check : p.icono,
                    size: 17,
                    color: p.hecho || p.actual ? color : AppColors.textoSuave,
                  ),
                ),
                if (!ultimo)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: p.hecho ? AppColors.verde.withValues(alpha: 0.5) : AppColors.borde,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: ultimo ? 0 : 16, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.titulo,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: p.hecho || p.actual ? AppColors.texto : AppColors.textoSuave,
                          ),
                        ),
                      ),
                      if (p.cuando.isNotEmpty)
                        Text(p.cuando, style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
                    ],
                  ),
                  Text(p.detalle, style: const TextStyle(fontSize: 13, color: AppColors.textoSuave)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Paso {
  const _Paso(this.titulo, this.detalle, this.cuando, this.hecho, this.icono, {this.actual = false, this.color});

  final String titulo;
  final String detalle;
  final String cuando;
  final bool hecho;
  final IconData icono;
  final bool actual;
  final Color? color;
}
