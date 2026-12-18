import 'package:flutter/material.dart';

import '../services/avisos_reservas.dart';
import '../services/carrito.dart';
import '../services/sesion.dart';
import '../theme/app_theme.dart';
import '../widgets/adaptativo.dart';
import '../widgets/banner_expiracion.dart';
import 'buscar_screen.dart';
import 'carrito_screen.dart';
import 'cuenta_screen.dart';
import 'inicio_screen.dart';
import 'notificaciones_screen.dart';
import 'reservas_screen.dart';
import 'sedes_screen.dart';

/// Estructura principal del cliente: 5 secciones. En el teléfono la navegación va abajo;
/// en escritorio, en una barra lateral.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _indice = 0;
  final _buscarKey = GlobalKey<BuscarScreenState>();

  @override
  void initState() {
    super.initState();
    Carrito.instancia.cargar();
    // HU18: vigila las reservas por vencer mientras la app está abierta
    if (Sesion.instancia.autenticado) AvisosReservas.instancia.iniciar();
  }

  @override
  void dispose() {
    AvisosReservas.instancia.detener();
    super.dispose();
  }

  void _irABuscar(String consulta) {
    setState(() => _indice = 1);
    _buscarKey.currentState?.buscar(consulta);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Carrito.instancia, AvisosReservas.instancia]),
      builder: (context, _) => ShellAdaptativo(
        indice: _indice,
        onCambiar: (i) => setState(() => _indice = i),
        encabezado: const BannerExpiracion(),
        pieLateral: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (Sesion.instancia.autenticado) ...[
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificacionesScreen())),
                icon: Badge(
                  isLabelVisible: AvisosReservas.instancia.noLeidas > 0,
                  backgroundColor: AppColors.acento,
                  label: Text('${AvisosReservas.instancia.noLeidas}'),
                  child: const Icon(Icons.notifications_none),
                ),
                label: const Text('Notificaciones'),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CarritoScreen())),
              icon: Badge(
                isLabelVisible: Carrito.instancia.unidades > 0,
                backgroundColor: AppColors.acento,
                label: Text('${Carrito.instancia.unidades}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
              label: const Text('Mi carrito'),
            ),
          ],
        ),
        destinos: [
          const Destino(icono: Icons.home_outlined, iconoActivo: Icons.home, etiqueta: 'Inicio'),
          const Destino(icono: Icons.search, iconoActivo: Icons.search, etiqueta: 'Buscar'),
          const Destino(icono: Icons.place_outlined, iconoActivo: Icons.place, etiqueta: 'Sedes'),
          Destino(
            icono: Icons.receipt_long_outlined,
            iconoActivo: Icons.receipt_long,
            etiqueta: 'Reservas',
            insignia: AvisosReservas.instancia.pendientes,
          ),
          const Destino(icono: Icons.person_outline, iconoActivo: Icons.person, etiqueta: 'Mi cuenta'),
        ],
        cuerpo: IndexedStack(
          index: _indice,
          children: [
            InicioScreen(onBuscar: _irABuscar, onIrReservas: () => setState(() => _indice = 3)),
            BuscarScreen(key: _buscarKey),
            const SedesScreen(),
            const ReservasScreen(),
            const CuentaScreen(),
          ],
        ),
      ),
    );
  }
}
