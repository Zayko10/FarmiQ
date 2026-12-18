import 'package:flutter/material.dart';

import '../../services/sesion.dart';
import '../../widgets/adaptativo.dart';
import 'panel_cuenta_screen.dart';
import 'panel_inventario_screen.dart';
import 'panel_reservas_screen.dart';
import 'panel_resumen_screen.dart';

/// Estructura de la interfaz del personal de botica (HU20): Resumen, Inventario, Reservas y Cuenta.
/// En escritorio funciona como panel web con barra lateral; en el teléfono, con barra inferior.
class PersonalShell extends StatefulWidget {
  const PersonalShell({super.key});

  @override
  State<PersonalShell> createState() => _PersonalShellState();
}

class _PersonalShellState extends State<PersonalShell> {
  int _indice = 0;
  final _inventarioKey = GlobalKey<PanelInventarioScreenState>();
  final _reservasKey = GlobalKey<PanelReservasScreenState>();
  final _resumenKey = GlobalKey<PanelResumenScreenState>();

  void _irAInventario(String filtro) {
    setState(() => _indice = 1);
    _inventarioKey.currentState?.aplicarFiltro(filtro);
  }

  void _irAReservas(String estado) {
    setState(() => _indice = 2);
    _reservasKey.currentState?.aplicarEstado(estado);
  }

  void _alCambiarPestana(int i) {
    setState(() => _indice = i);
    // Al volver al resumen, sus números se actualizan
    if (i == 0) _resumenKey.currentState?.cargar();
  }

  @override
  Widget build(BuildContext context) {
    return ShellAdaptativo(
      indice: _indice,
      onCambiar: _alCambiarPestana,
      subtitulo: Sesion.instancia.usuario?.boticaNombre ?? 'Panel de la botica',
      destinos: const [
        Destino(icono: Icons.dashboard_outlined, iconoActivo: Icons.dashboard, etiqueta: 'Resumen'),
        Destino(icono: Icons.inventory_2_outlined, iconoActivo: Icons.inventory_2, etiqueta: 'Inventario'),
        Destino(icono: Icons.qr_code_scanner, iconoActivo: Icons.qr_code_scanner, etiqueta: 'Reservas'),
        Destino(icono: Icons.person_outline, iconoActivo: Icons.person, etiqueta: 'Cuenta'),
      ],
      cuerpo: IndexedStack(
        index: _indice,
        children: [
          PanelResumenScreen(key: _resumenKey, onIrInventario: _irAInventario, onIrReservas: _irAReservas),
          PanelInventarioScreen(key: _inventarioKey),
          PanelReservasScreen(key: _reservasKey),
          const PanelCuentaScreen(),
        ],
      ),
    );
  }
}
