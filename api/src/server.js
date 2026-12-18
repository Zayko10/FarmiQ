require('dotenv').config();
const app = require('./app');
const { liberarVencidas, avisarPorVencer } = require('./services/reservas.service');

const PORT = process.env.PORT || 3000;

// En producción no se inicia sin una clave propia para firmar las sesiones
const secreto = process.env.JWT_SECRET || '';
if (process.env.NODE_ENV === 'production' && (secreto.length < 32 || secreto.startsWith('genera_una_clave'))) {
  console.error('JWT_SECRET no está configurado o es muy corto. Genera uno con: openssl rand -hex 32');
  process.exit(1);
}

// Cada 30 segundos se liberan las reservas cuyo plazo de pago (15 min) ya venció.
// Además, cada consulta de reservas y cada pago liberan las vencidas antes de responder.
const INTERVALO_MS = 30 * 1000;

async function barrer() {
  try {
    const n = await liberarVencidas();
    if (n > 0) console.log(`Reservas vencidas liberadas: ${n} producto(s) devueltos al stock`);
    // HU18: aviso por correo a quienes les quedan pocos minutos para pagar
    const avisos = await avisarPorVencer();
    if (avisos > 0) console.log(`Avisos de reserva por vencer enviados: ${avisos}`);
  } catch (error) {
    console.error('Error al liberar reservas vencidas:', error.message);
  }
}

// Detrás del proxy (Caddy) se respeta la IP real del cliente
app.set('trust proxy', 1);

app.listen(PORT, () => {
  console.log(`API escuchando en http://localhost:${PORT}`);
  barrer();
  setInterval(barrer, INTERVALO_MS);
});
