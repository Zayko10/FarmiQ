import 'package:flutter/material.dart';

import '../models/medicamento.dart';
import '../services/api_client.dart';
import '../services/avisos_reservas.dart';
import '../services/medicamentos_service.dart';
import '../services/sesion.dart';
import '../theme/app_theme.dart';
import '../widgets/adaptativo.dart';
import '../widgets/boton_carrito.dart';
import '../widgets/comunes.dart';
import '../widgets/logo_farmiq.dart';
import '../widgets/medicamento_card.dart';
import 'detalle_screen.dart';
import 'notificaciones_screen.dart';

/// Pantalla de inicio: saludo, buscador destacado, accesos rápidos y cómo funciona FarmiQ.
class InicioScreen extends StatefulWidget {
  const InicioScreen({super.key, required this.onBuscar, this.onIrReservas});

  /// Lleva a la pestaña Buscar. Si [consulta] viene con texto, busca de inmediato.
  final void Function(String consulta) onBuscar;
  final VoidCallback? onIrReservas;

  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> {
  static const List<(String, IconData)> _frecuentes = [
    ('Paracetamol', Icons.thermostat_outlined),
    ('Ibuprofeno', Icons.healing_outlined),
    ('Loratadina', Icons.local_florist_outlined),
    ('Omeprazol', Icons.restaurant_outlined),
    ('Losartán', Icons.favorite_outline),
    ('Vitamina C', Icons.wb_sunny_outlined),
  ];

  final _servicio = MedicamentosService();
  List<Medicamento> _favoritos = const [];

  @override
  void initState() {
    super.initState();
    Sesion.instancia.addListener(_cargarFavoritos);
    _cargarFavoritos();
  }

  @override
  void dispose() {
    Sesion.instancia.removeListener(_cargarFavoritos);
    super.dispose();
  }

  // HU17: los favoritos aparecen en el inicio para volver a comprarlos rápido
  Future<void> _cargarFavoritos() async {
    if (!Sesion.instancia.autenticado || Sesion.instancia.esPersonal) {
      if (mounted && _favoritos.isNotEmpty) setState(() => _favoritos = const []);
      return;
    }
    try {
      final lista = await _servicio.favoritos();
      if (mounted) setState(() => _favoritos = lista);
    } on ApiException {
      // Opcional
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final nombre = Sesion.instancia.usuario?.nombre.split(' ').first;
    final escritorio = esEscritorio(context);

    return Scaffold(
      appBar: escritorio
          ? null
          : AppBar(
              title: const LogoFarmiq(alto: 30),
              actions: [
                if (Sesion.instancia.autenticado) const BotonNotificaciones(),
                const BotonCarrito(),
                const SizedBox(width: 8),
              ],
            ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _cargarFavoritos,
          child: ListView(
            padding: rellenoAdaptativo(context, arriba: escritorio ? 32 : 8),
            children: [
              _hero(textos, nombre),
              const SizedBox(height: 20),
              _reservasEnCurso(),
              const TituloSeccion('Búsquedas frecuentes'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (texto, icono) in _frecuentes)
                    ActionChip(
                      avatar: Icon(icono, size: 18, color: AppColors.primario),
                      label: Text(texto),
                      onPressed: () => widget.onBuscar(texto),
                    ),
                ],
              ),
              if (_favoritos.isNotEmpty) ...[
                const SizedBox(height: 28),
                const TituloSeccion('Tus favoritos', subtitulo: 'Vuelve a comprarlos en un toque'),
                SizedBox(
                  height: 182,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _favoritos.length,
                    separatorBuilder: (context, i) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final m = _favoritos[i];
                      return MedicamentoMini(
                        medicamento: m,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => DetalleScreen(medicamentoId: m.id, nombre: m.nombre),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 28),
              const TituloSeccion('Así de fácil'),
              _pasos(),
              const SizedBox(height: 20),
              _ahorro(textos),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(TextTheme textos, String? nombre) {
    final escritorio = esEscritorio(context);
    final saludo = nombre == null || nombre.isEmpty ? '¡Hola! 👋' : '¡Hola, $nombre! 👋';
    final contenido = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                saludo,
                style: textos.titleMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (escritorio && Sesion.instancia.autenticado) const BotonNotificaciones(color: Colors.white),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '¿Qué medicamento necesitas hoy?',
          style: textos.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -0.6,
            fontSize: escritorio ? 32 : 26,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Compara precios, encuentra la botica más cercana con stock y reserva en segundos.',
          style: textos.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
        ),
        const SizedBox(height: 20),
        Material(
          color: Colors.white,
          elevation: 6,
          shadowColor: const Color(0x33000000),
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => widget.onBuscar(''),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.search, color: AppColors.primario),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      escritorio ? 'Nombre comercial o principio activo' : 'Nombre o principio activo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textos.bodyLarge?.copyWith(color: AppColors.textoSuave),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    decoration: const BoxDecoration(
                      color: AppColors.acento,
                      borderRadius: BorderRadius.all(Radius.circular(30)),
                    ),
                    child: const Text(
                      'Buscar',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: const [
            _DatoHero(icono: Icons.savings_outlined, texto: 'Genéricos más baratos'),
            _DatoHero(icono: Icons.timer_outlined, texto: 'Stock separado 15 min'),
            _DatoHero(icono: Icons.qr_code_2, texto: 'Retiro sin colas con QR'),
          ],
        ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primario, AppColors.primarioOscuro],
          ),
        ),
        child: Stack(
          children: [
            // Formas decorativas suaves
            Positioned(right: -60, top: -70, child: _Circulo(220, Colors.white.withValues(alpha: 0.06))),
            Positioned(right: 80, bottom: -90, child: _Circulo(180, AppColors.acento.withValues(alpha: 0.18))),
            if (escritorio)
              Positioned(
                right: 48,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(40),
                    ),
                    child: const Icon(Icons.medication_outlined, size: 84, color: Colors.white),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(escritorio ? 32 : 22, escritorio ? 30 : 24, escritorio ? 260 : 22, 24),
              child: contenido,
            ),
          ],
        ),
      ),
    );
  }

  Widget _reservasEnCurso() {
    return ListenableBuilder(
      listenable: AvisosReservas.instancia,
      builder: (context, _) {
        final n = AvisosReservas.instancia.pendientes;
        if (n == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: TarjetaBase(
            color: AppColors.naranjaSuave,
            onTap: widget.onIrReservas,
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: AppColors.naranja),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    n == 1 ? 'Tienes 1 reserva pendiente de pago' : 'Tienes $n reservas pendientes de pago',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.naranjaOscuro),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.naranja),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pasos() {
    const pasos = [
      (Icons.search, 'Busca', 'Por nombre o principio activo'),
      (Icons.shopping_cart_outlined, 'Reserva', 'Separamos tu producto 15 min'),
      (Icons.credit_card, 'Paga', 'Con tarjeta, Yape o Plin'),
      (Icons.qr_code_2, 'Recoge', 'Muestra tu QR en la botica'),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final columnas = c.maxWidth >= 700 ? 4 : 2;
        final ancho = (c.maxWidth - (columnas - 1) * 12) / columnas;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < pasos.length; i++)
              SizedBox(
                width: ancho,
                child: TarjetaBase(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppColors.primarioSuave,
                            child: Icon(pasos[i].$1, color: AppColors.primario, size: 20),
                          ),
                          const Spacer(),
                          Text(
                            '${i + 1}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.borde, fontSize: 22),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(pasos[i].$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(pasos[i].$3, style: const TextStyle(fontSize: 12, color: AppColors.textoSuave)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _ahorro(TextTheme textos) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.verdeSuave, borderRadius: BorderRadius.circular(Medidas.radio)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.savings_outlined, color: AppColors.verde, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Compara y ahorra', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  'Te mostramos los genéricos con el mismo principio activo y cuánto te ahorras.',
                  style: textos.bodyMedium?.copyWith(color: AppColors.textoSuave),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DatoHero extends StatelessWidget {
  const _DatoHero({required this.icono, required this.texto});

  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 18, color: AppColors.acento),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            texto,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _Circulo extends StatelessWidget {
  const _Circulo(this.tamano, this.color);

  final double tamano;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: tamano,
    height: tamano,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
