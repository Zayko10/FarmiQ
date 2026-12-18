const pool = require('../db');
const config = require('../config');
const { enviarCorreo } = require('./correo.service');

// Libera las reservas cuyo plazo de pago venció: las marca como "expirada" y devuelve
// las unidades al stock disponible. Es seguro llamarla muchas veces y desde varios procesos a la vez.
// HU12 (escenario 3) y HU18 (escenario 4): el cliente recibe solo el aviso de vencimiento.
async function liberarVencidas(db = pool) {
  const { rowCount } = await db.query(
    `WITH vencidas AS (
       UPDATE reservas
          SET estado = 'expirada', expirada_en = now()
        WHERE estado = 'pendiente_pago' AND expira_en <= now()
        RETURNING id, usuario_id, botica_id, medicamento_id, cantidad, pedido_id
     ), por_producto AS (
       SELECT botica_id, medicamento_id, SUM(cantidad)::int AS cantidad
         FROM vencidas
        GROUP BY botica_id, medicamento_id
     ), aviso AS (
       INSERT INTO notificaciones (usuario_id, tipo, titulo, mensaje, reserva_id, pedido_id)
       SELECT v.usuario_id, 'vencida', 'Tu reserva venció',
              'La reserva #' || v.id || ' de ' || m.nombre ||
              ' venció sin pago y el producto fue liberado. Puedes volver a reservarlo si aún hay stock.',
              v.id, v.pedido_id
         FROM vencidas v JOIN medicamentos m ON m.id = v.medicamento_id
       ON CONFLICT (reserva_id, tipo) DO NOTHING
     )
     UPDATE inventario i
        SET stock_reservado = GREATEST(0, i.stock_reservado - p.cantidad)
       FROM por_producto p
      WHERE i.botica_id = p.botica_id AND i.medicamento_id = p.medicamento_id`
  );
  return rowCount;
}

// HU18: avisa una sola vez a los clientes cuyas reservas están por vencer sin pagar.
// Escenario 1: notificación con el código de reserva, el tiempo restante y acceso directo al pago.
// Escenario 2: la marca aviso_expiracion_en (y el índice único) evita avisos duplicados.
// Escenarios 3 y 4: solo se consideran reservas todavía pendientes y no vencidas.
// Devuelve cuántos avisos se generaron (uno por reserva suelta o por pedido del carrito).
async function avisarPorVencer(db = pool) {
  const minutos = config.avisoExpiracionMinutos();
  const { rows } = await db.query(
    `WITH marcadas AS (
       UPDATE reservas
          SET aviso_expiracion_en = now()
        WHERE estado = 'pendiente_pago'
          AND aviso_expiracion_en IS NULL
          AND expira_en > now()
          AND expira_en <= now() + ($1::int * interval '1 minute')
        RETURNING id, usuario_id, medicamento_id, pedido_id, expira_en
     )
     SELECT u.id AS usuario_id, u.email, u.nombre,
            COALESCE(mk.pedido_id, mk.id::text) AS grupo,
            MIN(mk.id) AS reserva_id,
            MIN(mk.pedido_id) AS pedido_id,
            string_agg('#' || mk.id, ', ' ORDER BY mk.id) AS codigos,
            MIN(mk.expira_en) AS expira_en,
            string_agg(m.nombre, ', ' ORDER BY m.nombre) AS productos
       FROM marcadas mk
       JOIN usuarios u ON u.id = mk.usuario_id
       JOIN medicamentos m ON m.id = mk.medicamento_id
      GROUP BY u.id, u.email, u.nombre, COALESCE(mk.pedido_id, mk.id::text)`,
    [minutos]
  );

  for (const r of rows) {
    const restantes = Math.max(1, Math.round((new Date(r.expira_en).getTime() - Date.now()) / 60000));
    const mensaje =
      `A tu reserva ${r.codigos} (${r.productos}) le quedan unos ${restantes} minutos. ` +
      'Completa el pago para no perder el producto separado.';
    await db.query(
      `INSERT INTO notificaciones (usuario_id, tipo, titulo, mensaje, reserva_id, pedido_id)
       VALUES ($1, 'por_vencer', 'Tu reserva está por vencer', $2, $3, $4)
       ON CONFLICT (reserva_id, tipo) DO NOTHING`,
      [r.usuario_id, mensaje, r.reserva_id, r.pedido_id]
    );
    await enviarCorreo({
      para: r.email,
      asunto: 'FarmiQ: tu reserva está por vencer',
      texto: `Hola ${r.nombre}. ${mensaje} Ingresa a FarmiQ > Reservas para pagar.`,
    });
  }
  return rows.length;
}

// Consulta común de una reserva con los datos de la botica y del medicamento
const SELECT_RESERVA = `
  SELECT r.id, r.estado, r.cantidad, r.pedido_id,
         r.precio_unitario::float8 AS precio_unitario,
         r.total::float8           AS total,
         r.creado_en, r.expira_en, r.pagada_en, r.entregada_en, r.cancelada_en, r.expirada_en, r.metodo_pago,
         r.actualizado_en,
         CASE WHEN r.estado = 'pendiente_pago'
              THEN GREATEST(0, FLOOR(EXTRACT(EPOCH FROM (r.expira_en - now()))))::int
              ELSE 0 END AS segundos_restantes,
         CASE WHEN r.estado IN ('pagada', 'entregada') THEN r.codigo END AS codigo,
         b.id AS botica_id, b.nombre AS botica_nombre, b.direccion AS botica_direccion,
         b.latitud::float8 AS botica_latitud, b.longitud::float8 AS botica_longitud,
         m.id AS medicamento_id, m.nombre AS medicamento_nombre,
         m.concentracion, m.presentacion, m.requiere_receta, m.imagen_url
    FROM reservas r
    JOIN boticas b ON b.id = r.botica_id
    JOIN medicamentos m ON m.id = r.medicamento_id`;

// HU10/HU11: el QR contiene "FARMIQ:" seguido de uno o varios códigos de retiro separados por comas.
const PREFIJO_QR = 'FARMIQ:';

function extraerCodigos(texto) {
  if (typeof texto !== 'string') return [];
  let limpio = texto.trim().toUpperCase();
  if (limpio.startsWith(PREFIJO_QR)) limpio = limpio.slice(PREFIJO_QR.length);
  const codigos = limpio
    .split(/[\s,;]+/)
    .map((c) => c.trim())
    .filter((c) => /^[A-Z0-9]{6}$/.test(c));
  return [...new Set(codigos)].slice(0, 20);
}

module.exports = { liberarVencidas, avisarPorVencer, SELECT_RESERVA, PREFIJO_QR, extraerCodigos };
