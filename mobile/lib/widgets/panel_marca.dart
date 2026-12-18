import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'logo_farmiq.dart';

/// Panel de bienvenida que acompaña al inicio de sesión en pantallas grandes.
class PanelMarca extends StatelessWidget {
  const PanelMarca({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    const beneficios = [
      (Icons.search, 'Encuentra tu medicamento', 'Por nombre comercial o principio activo.'),
      (Icons.savings_outlined, 'Ahorra con genéricos', 'Compara precios entre boticas cercanas.'),
      (Icons.timer_outlined, 'Reserva 15 minutos', 'Separamos tu producto mientras pagas.'),
      (Icons.qr_code_2, 'Recoge con tu QR', 'Sin colas: muestra tu código en la botica.'),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primario, AppColors.primarioOscuro],
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: Stack(
        children: [
          Positioned(
            right: -120,
            top: -120,
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), shape: BoxShape.circle),
            ),
          ),
          Positioned(
            left: -80,
            bottom: -110,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(color: AppColors.acento.withValues(alpha: 0.16), shape: BoxShape.circle),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                    child: const LogoFarmiq(alto: 40),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Tus medicamentos, más cerca y a mejor precio',
                    style: textos.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Busca, compara y reserva en las boticas de tu zona.',
                    style: textos.titleMedium?.copyWith(color: Colors.white.withValues(alpha: 0.8)),
                  ),
                  const SizedBox(height: 28),
                  for (final b in beneficios)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(b.$1, color: AppColors.acento),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.$2,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(b.$3, style: TextStyle(color: Colors.white.withValues(alpha: 0.75))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
