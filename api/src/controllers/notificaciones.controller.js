const pool = require('../db');
const { liberarVencidas, avisarPorVencer } = require('../services/reservas.service');

const error500 = (res, error) => {
  console.error(error);
  return res.status(500).json({ error: 'Error interno del servidor' });
};

// HU18: bandeja de notificaciones del cliente (más recientes primero).
// Antes de responder se procesan vencimientos y avisos, así la app no depende solo del barrido periódico.
async function listarNotificaciones(req, res) {
  try {
    await liberarVencidas();
    await avisarPorVencer();
    const { rows } = await pool.query(
      `SELECT n.id, n.tipo, n.titulo, n.mensaje, n.reserva_id, n.pedido_id, n.leida, n.creado_en,
              r.estado AS reserva_estado,
              CASE WHEN r.estado = 'pendiente_pago'
                   THEN GREATEST(0, FLOOR(EXTRACT(EPOCH FROM (r.expira_en - now()))))::int
                   ELSE 0 END AS segundos_restantes
         FROM notificaciones n
         LEFT JOIN reservas r ON r.id = n.reserva_id
        WHERE n.usuario_id = $1
        ORDER BY n.creado_en DESC, n.id DESC
        LIMIT 50`,
      [req.usuario.id]
    );
    const noLeidas = rows.filter((n) => !n.leida).length;
    return res.status(200).json({ notificaciones: rows, no_leidas: noLeidas });
  } catch (error) {
    return error500(res, error);
  }
}

async function marcarLeida(req, res) {
  if (!/^\d{1,15}$/.test(req.params.id || '')) {
    return res.status(400).json({ error: 'Datos inválidos', detalles: [{ campo: 'id', mensaje: 'Identificador no válido' }] });
  }
  try {
    const { rowCount } = await pool.query('UPDATE notificaciones SET leida = true WHERE id = $1 AND usuario_id = $2', [
      req.params.id,
      req.usuario.id,
    ]);
    if (rowCount === 0) return res.status(404).json({ error: 'Notificación no encontrada' });
    return res.status(200).json({ leida: true });
  } catch (error) {
    return error500(res, error);
  }
}

async function marcarTodasLeidas(req, res) {
  try {
    const { rowCount } = await pool.query(
      'UPDATE notificaciones SET leida = true WHERE usuario_id = $1 AND NOT leida',
      [req.usuario.id]
    );
    return res.status(200).json({ marcadas: rowCount });
  } catch (error) {
    return error500(res, error);
  }
}

module.exports = { listarNotificaciones, marcarLeida, marcarTodasLeidas };
