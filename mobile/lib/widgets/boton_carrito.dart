import 'package:flutter/material.dart';

import '../screens/carrito_screen.dart';
import '../services/carrito.dart';

/// Ícono del carrito con la cantidad de unidades (HU06). Va en la barra superior.
class BotonCarrito extends StatelessWidget {
  const BotonCarrito({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Carrito.instancia,
      builder: (context, _) {
        final n = Carrito.instancia.unidades;
        return IconButton(
          tooltip: 'Mi carrito',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CarritoScreen())),
          icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.shopping_cart_outlined)),
        );
      },
    );
  }
}
