import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/reservas_service.dart';
import '../theme/app_theme.dart';
import '../utils/formato.dart';
import 'comunes.dart';

/// HU09: formulario de la pasarela de pago (tarjeta, Yape o Plin).
/// [onPagar] devuelve un mensaje de error para mostrar, o null si el pago salió bien.
class FormularioPago extends StatefulWidget {
  const FormularioPago({super.key, required this.monto, required this.onPagar, this.onCancelar, this.textoCancelar});

  final double monto;
  final Future<String?> Function(DatosPago pago) onPagar;
  final Future<void> Function()? onCancelar;
  final String? textoCancelar;

  @override
  State<FormularioPago> createState() => _FormularioPagoState();
}

class _FormularioPagoState extends State<FormularioPago> {
  static const _metodos = {
    'tarjeta': ('Tarjeta', Icons.credit_card),
    'yape': ('Yape', Icons.phone_iphone),
    'plin': ('Plin', Icons.phone_android),
  };

  String _metodo = 'tarjeta';
  bool _procesando = false;
  String? _error;

  final _numero = TextEditingController();
  final _vencimiento = TextEditingController();
  final _cvv = TextEditingController();
  final _celular = TextEditingController();

  @override
  void dispose() {
    _numero.dispose();
    _vencimiento.dispose();
    _cvv.dispose();
    _celular.dispose();
    super.dispose();
  }

  DatosPago? _datos() {
    if (_metodo == 'tarjeta') {
      final numero = _numero.text.replaceAll(' ', '');
      if (numero.length < 13) return _falla('Escribe el número completo de tu tarjeta.');
      if (!RegExp(r'^(0[1-9]|1[0-2])/\d{2}$').hasMatch(_vencimiento.text)) {
        return _falla('El vencimiento debe tener el formato MM/AA.');
      }
      if (_cvv.text.length < 3) return _falla('Escribe el código de seguridad (CVV).');
      return DatosPago.tarjeta(numero: numero, vencimiento: _vencimiento.text, cvv: _cvv.text);
    }
    if (!RegExp(r'^9\d{8}$').hasMatch(_celular.text)) {
      return _falla('El celular debe tener 9 dígitos y empezar con 9.');
    }
    return DatosPago.billetera(metodo: _metodo, celular: _celular.text);
  }

  DatosPago? _falla(String mensaje) {
    setState(() => _error = mensaje);
    return null;
  }

  Future<void> _pagar() async {
    setState(() => _error = null);
    final pago = _datos();
    if (pago == null) return;
    setState(() => _procesando = true);
    final error = await widget.onPagar(pago);
    if (!mounted) return;
    setState(() {
      _procesando = false;
      _error = error;
    });
  }

  Future<void> _cancelar() async {
    setState(() => _procesando = true);
    await widget.onCancelar?.call();
    if (mounted) setState(() => _procesando = false);
  }

  InputDecoration _campo(String etiqueta, IconData icono) =>
      InputDecoration(labelText: etiqueta, counterText: '', prefixIcon: Icon(icono));

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final esquema = Theme.of(context).colorScheme;

    return TarjetaBase(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Cómo quieres pagar?', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final m in _metodos.entries) ...[
                Expanded(
                  child: _OpcionMetodo(
                    etiqueta: m.value.$1,
                    icono: m.value.$2,
                    activo: _metodo == m.key,
                    onTap: _procesando ? null : () => setState(() => _metodo = m.key),
                  ),
                ),
                if (m.key != 'plin') const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (_metodo == 'tarjeta') ...[
            TextField(
              controller: _numero,
              keyboardType: TextInputType.number,
              maxLength: 19,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))],
              decoration: _campo('Número de tarjeta', Icons.credit_card),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _vencimiento,
                    keyboardType: TextInputType.number,
                    maxLength: 5,
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9/]'))],
                    decoration: _campo('Vence (MM/AA)', Icons.event_outlined),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _cvv,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _campo('CVV', Icons.lock_outline),
                  ),
                ),
              ],
            ),
          ] else
            TextField(
              controller: _celular,
              keyboardType: TextInputType.phone,
              maxLength: 9,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _campo('Celular de tu cuenta ${_metodo == 'yape' ? 'Yape' : 'Plin'}', Icons.phone_outlined),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: esquema.primary),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Pago simulado para pruebas: una tarjeta que termina en 0000 o un celular que termina en 000 se rechaza.',
                  style: TextStyle(fontSize: 12, color: AppColors.textoSuave),
                ),
              ),
            ],
          ),
          if (_error != null) ...[const SizedBox(height: 12), Aviso(_error!)],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _procesando ? null : _pagar,
            icon: _procesando ? const SizedBox.shrink() : const Icon(Icons.lock_outline),
            label: _procesando ? cargandoEnBoton : Text('Pagar ${soles(widget.monto)}'),
          ),
          if (widget.onCancelar != null) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: _procesando ? null : _cancelar,
              style: TextButton.styleFrom(foregroundColor: AppColors.alerta),
              child: Text(widget.textoCancelar ?? 'Cancelar reserva'),
            ),
          ],
        ],
      ),
    );
  }
}

class _OpcionMetodo extends StatelessWidget {
  const _OpcionMetodo({required this.etiqueta, required this.icono, required this.activo, this.onTap});

  final String etiqueta;
  final IconData icono;
  final bool activo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Material(
      color: activo ? esquema.primary.withValues(alpha: 0.08) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Medidas.radioChico),
        side: BorderSide(color: activo ? esquema.primary : AppColors.borde, width: activo ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Medidas.radioChico),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Icon(icono, color: activo ? esquema.primary : AppColors.textoSuave),
              const SizedBox(height: 4),
              Text(
                etiqueta,
                style: TextStyle(fontWeight: FontWeight.w700, color: activo ? esquema.primary : AppColors.texto),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cuenta regresiva grande del plazo de pago (HU07).
class CuentaRegresiva extends StatelessWidget {
  const CuentaRegresiva({super.key, required this.segundos, this.totalSegundos = 15 * 60, this.texto});

  final int segundos;
  final int totalSegundos;
  final String? texto;

  @override
  Widget build(BuildContext context) {
    final urgente = segundos <= 5 * 60;
    final color = urgente ? AppColors.alerta : Theme.of(context).colorScheme.primary;
    final progreso = (segundos / totalSegundos).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Medidas.radio),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.timer_outlined, color: color, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  texto ?? 'Tu producto está separado. Paga en',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            mmss(segundos),
            style: TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: color, letterSpacing: 2),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progreso,
              minHeight: 8,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            urgente
                ? '¡Quedan pocos minutos! Si no pagas a tiempo, el producto se libera.'
                : 'Si no pagas antes de que termine, el producto se libera automáticamente.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppColors.textoSuave),
          ),
        ],
      ),
    );
  }
}
