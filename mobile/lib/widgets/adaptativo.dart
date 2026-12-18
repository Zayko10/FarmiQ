import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'logo_farmiq.dart';

/// Verdadero si la pantalla es ancha (escritorio o tableta horizontal).
bool esEscritorio(BuildContext context) => MediaQuery.sizeOf(context).width >= Medidas.anchoEscritorio;

/// Columnas sugeridas para una grilla de tarjetas según el ancho disponible.
int columnasPara(double ancho, {double anchoTarjeta = 360}) {
  final n = (ancho / anchoTarjeta).floor();
  return n.clamp(1, 4);
}

/// Centra el contenido y limita su ancho en pantallas grandes, para que no se estire de lado a lado.
class ContenidoCentrado extends StatelessWidget {
  const ContenidoCentrado({super.key, required this.child, this.anchoMaximo = Medidas.anchoMaximo});

  final Widget child;
  final double anchoMaximo;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: anchoMaximo),
        child: child,
      ),
    );
  }
}

/// Una sección de la navegación principal.
class Destino {
  const Destino({required this.icono, required this.iconoActivo, required this.etiqueta, this.insignia = 0});

  final IconData icono;
  final IconData iconoActivo;
  final String etiqueta;

  /// Número que se muestra sobre el ícono (por ejemplo, productos en el carrito).
  final int insignia;
}

/// Estructura principal adaptable: barra inferior en el teléfono y barra lateral en escritorio.
class ShellAdaptativo extends StatelessWidget {
  const ShellAdaptativo({
    super.key,
    required this.destinos,
    required this.indice,
    required this.onCambiar,
    required this.cuerpo,
    this.encabezado,
    this.subtitulo,
    this.pieLateral,
  });

  final List<Destino> destinos;
  final int indice;
  final ValueChanged<int> onCambiar;
  final Widget cuerpo;

  /// Se muestra arriba del cuerpo (por ejemplo, el aviso de una reserva por vencer).
  final Widget? encabezado;

  /// Texto bajo el logo en la barra lateral (por ejemplo, el nombre de la botica).
  final String? subtitulo;

  /// Contenido al pie de la barra lateral (por ejemplo, un botón).
  final Widget? pieLateral;

  Widget _icono(Destino d, bool activo) {
    final icono = Icon(activo ? d.iconoActivo : d.icono);
    if (d.insignia <= 0) return icono;
    return Badge(label: Text('${d.insignia}'), child: icono);
  }

  @override
  Widget build(BuildContext context) {
    final contenido = Column(
      children: [
        ?encabezado,
        Expanded(child: cuerpo),
      ],
    );

    if (!esEscritorio(context)) {
      return Scaffold(
        body: contenido,
        bottomNavigationBar: NavigationBar(
          selectedIndex: indice,
          onDestinationSelected: onCambiar,
          destinations: [
            for (final d in destinos)
              NavigationDestination(icon: _icono(d, false), selectedIcon: _icono(d, true), label: d.etiqueta),
          ],
        ),
      );
    }

    final esquema = Theme.of(context).colorScheme;
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 248,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(right: BorderSide(color: AppColors.borde)),
            ),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 4),
                    child: const Align(alignment: Alignment.centerLeft, child: LogoFarmiq(alto: 34)),
                  ),
                  if (subtitulo != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                      child: Text(
                        subtitulo!,
                        style: const TextStyle(color: AppColors.textoSuave, fontWeight: FontWeight.w600),
                      ),
                    ),
                  const SizedBox(height: 20),
                  for (var i = 0; i < destinos.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      child: Material(
                        color: i == indice ? esquema.primary.withValues(alpha: 0.10) : Colors.transparent,
                        borderRadius: BorderRadius.circular(Medidas.radioChico),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Medidas.radioChico),
                          onTap: () => onCambiar(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            child: Row(
                              children: [
                                IconTheme(
                                  data: IconThemeData(color: i == indice ? esquema.primary : AppColors.textoSuave),
                                  child: _icono(destinos[i], i == indice),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    destinos[i].etiqueta,
                                    style: TextStyle(
                                      fontWeight: i == indice ? FontWeight.w700 : FontWeight.w600,
                                      color: i == indice ? esquema.primary : AppColors.texto,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (pieLateral != null) Padding(padding: const EdgeInsets.all(16), child: pieLateral),
                ],
              ),
            ),
          ),
          Expanded(child: contenido),
        ],
      ),
    );
  }
}

/// Relleno lateral que centra el contenido de una lista en pantallas anchas
/// (así la lista se puede desplazar desde cualquier parte de la pantalla).
EdgeInsets rellenoAdaptativo(
  BuildContext context, {
  double arriba = 16,
  double abajo = 24,
  double lateral = 16,
  double anchoMaximo = Medidas.anchoMaximo,
}) {
  final ancho = MediaQuery.sizeOf(context).width - (esEscritorio(context) ? 248 : 0);
  final extra = (ancho - anchoMaximo) / 2;
  final lado = extra > lateral ? extra : lateral;
  return EdgeInsets.fromLTRB(lado, arriba, lado, abajo);
}
