const crypto = require('crypto');
const pool = require('../db');
const config = require('../config');
const { liberarVencidas, SELECT_RESERVA } = require('../services/reservas.service');
const { procesarPago } = require('../services/pago.service');
const {
  crearReservaSchema,
  carritoSchema,
  idPedidoSchema,
  listarReservasSchema,
  idReservaSchema,
  pagoSchema,
} = require('../validators/reservas.validator');
const { detallesDeError } = require('./ubicacion.util');

const ALFABETO = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sin 0/O/1/I para evitar confusiones

function generarCodigo() {
  let codigo = '';
  for (let i = 0; i < 6; i++) codigo += ALFABETO[crypto.randomInt(ALFABETO.length)];
  return codigo;
}

const error500 = (res, error) => {
  console.error(error);
  return res.status(500).json({ error: 'Error interno del servidor' });
};

const invalido = (res, detalles) => res.status(400).json({ error: 'Datos inválidos', detalles });

async function obtenerReservaDeUsuario(db, id, usuarioId) {
  const { rows } = await db.query(SELECT_RESERVA + ' WHERE r.id = $1 AND r.usuario_id = $2', [id, usuarioId]);
  return rows[0];
}

async function obtenerPedidoDeUsuario(db, pedidoId, usuarioId) {
  const { rows } = await db.query(
    SELECT_RESERVA + ' WHERE r.pedido_id = $1 AND r.usuario_id = $2 ORDER BY b.nombre, m.nombre',
    [pedidoId, usuarioId]
  );
  return rows;
}

// Resumen de un pedido (HU06): total, si queda algo por pagar y segundos para hacerlo
function resumirPedido(pedidoId, reservas) {
  const pendientes = reservas.filter((r) => r.estado === 'pendiente_pago');
  const total = reservas.reduce((s, r) => s + r.total, 0);
  const porPagar = pendientes.reduce((s, r) => s + r.total, 0);
  return {
    id: pedidoId,
    reservas,
    total: Math.round(total * 100) / 100,
    total_por_pagar: Math.round(porPagar * 100) / 100,
    segundos_restantes: pendientes.length ? Math.min(...pendientes.map((r) => r.segundos_restantes)) : 0,
    pendiente_pago: pendientes.length > 0,
  };
}

// Límite de reservas pendientes por cliente. Un pedido del carrito cuenta como una sola.
async function pedidosPendientes(db, usuarioId) {
  const { rows } = await db.query(
    `SELECT count(DISTINCT COALESCE(pedido_id, id::text))::int AS n
       FROM reservas WHERE usuario_id = $1 AND estado = 'pendiente_pago'`,
    [usuarioId]
  );
  return rows[0].n;
}

// Separa el stock de un producto solo si alcanza (la condición va en el UPDATE para evitar
// carreras entre clientes). Devuelve { precio } o { status, cuerpo } con el error para el cliente.
async function separarStock(db, { botica_id, medicamento_id, cantidad }) {
  const separado = await db.query(
    `UPDATE inventario i
        SET stock_reservado = i.stock_reservado + $3
       FROM boticas b, medicamentos m
      WHERE i.botica_id = $1 AND i.medicamento_id = $2
        AND b.id = i.botica_id AND b.activa
        AND m.id = i.medicamento_id AND m.activo
        AND (i.stock - i.stock_reservado) >= $3
      RETURNING i.precio::float8 AS precio`,
    [botica_id, medicamento_id, cantidad]
  );
  if (separado.rowCount > 0) return { precio: separado.rows[0].precio };

  const existe = await db.query(
    `SELECT (i.stock - i.stock_reservado) AS disponible, m.nombre
       FROM inventario i
       JOIN boticas b ON b.id = i.botica_id AND b.activa
       JOIN medicamentos m ON m.id = i.medicamento_id AND m.activo
      WHERE i.botica_id = $1 AND i.medicamento_id = $2`,
    [botica_id, medicamento_id]
  );
  if (!existe.rows[0]) {
    return { status: 404, cuerpo: { error: 'Esa botica no vende este producto' } };
  }
  const disp = existe.rows[0].disponible;
  return {
    status: 409,
    producto: existe.rows[0].nombre,
    cuerpo: {
      error:
        disp > 0
          ? `Solo quedan ${disp} unidades disponibles en esta botica`
          : 'Este producto se quedó sin stock en esta botica',
      disponible: disp,
    },
  };
}

// Inserta la reserva con un código de retiro único (si choca con otro, solo se repite el INSERT)
async function insertarReserva(db, { usuarioId, botica_id, medicamento_id, cantidad, precio, minutos, pedidoId }) {
  const total = Math.round(precio * cantidad * 100) / 100;
  for (let intento = 0; intento < 5; intento++) {
    try {
      await db.query('SAVEPOINT nueva');
      const ins = await db.query(
        `INSERT INTO reservas (usuario_id, botica_id, medicamento_id, cantidad, precio_unitario, total, codigo,
                               expira_en, pedido_id)
         VALUES ($1, $2, $3, $4, $5, $6, $7, now() + ($8::int * interval '1 minute'), $9)
         RETURNING id`,
        [usuarioId, botica_id, medicamento_id, cantidad, precio, total, generarCodigo(), minutos, pedidoId || null]
      );
      return ins.rows[0].id;
    } catch (error) {
      await db.query('ROLLBACK TO SAVEPOINT nueva');
      if (error.code !== '23505') throw error;
    }
  }
  throw new Error('No se pudo generar un código de reserva único');
}

const mensajeLimiteActivas = (n) =>
  `Ya tienes ${n} reservas pendientes de pago. Págalas o cancélalas antes de reservar más.`;

// Crea una reserva y "separa" el stock durante los minutos configurados (15 por defecto)
async function crearReserva(req, res) {
  const datos = crearReservaSchema.safeParse(req.body);
  if (!datos.success) return invalido(res, detallesDeError(datos.error));

  const { botica_id, medicamento_id, cantidad } = datos.data;
  const maxCantidad = config.reservaMaxCantidad();
  if (cantidad > maxCantidad) {
    return invalido(res, [{ campo: 'cantidad', mensaje: `Puedes reservar hasta ${maxCantidad} unidades por pedido` }]);
  }

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const activas = await pedidosPendientes(cliente, req.usuario.id);
    if (activas >= config.reservaMaxActivas()) {
      await cliente.query('ROLLBACK');
      return res.status(409).json({ error: mensajeLimiteActivas(activas) });
    }

    const separado = await separarStock(cliente, { botica_id, medicamento_id, cantidad });
    if (separado.status) {
      await cliente.query('ROLLBACK');
      return res.status(separado.status).json(separado.cuerpo);
    }

    const minutos = config.reservaMinutos();
    const id = await insertarReserva(cliente, {
      usuarioId: req.usuario.id,
      botica_id,
      medicamento_id,
      cantidad,
      precio: separado.precio,
      minutos,
    });
    await cliente.query('COMMIT');

    const reserva = await obtenerReservaDeUsuario(pool, id, req.usuario.id);
    return res.status(201).json({
      reserva,
      minutos_para_pagar: minutos,
      mensaje: `Separamos tu producto por ${minutos} minutos. Si no pagas en ese tiempo, se libera automáticamente.`,
    });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

// HU06: confirma el carrito. Separa el stock de todos los productos a la vez (todo o nada)
// y los agrupa en un pedido que se paga con un solo cobro.
async function confirmarCarrito(req, res) {
  const datos = carritoSchema.safeParse(req.body);
  if (!datos.success) return invalido(res, detallesDeError(datos.error));

  // Si el mismo producto de la misma botica viene dos veces, se suman las cantidades
  const unidos = new Map();
  for (const item of datos.data.items) {
    const clave = `${item.botica_id}-${item.medicamento_id}`;
    const previo = unidos.get(clave);
    unidos.set(clave, previo ? { ...previo, cantidad: previo.cantidad + item.cantidad } : { ...item });
  }
  const items = [...unidos.values()];

  const maxItems = config.carritoMaxItems();
  if (items.length > maxItems) {
    return invalido(res, [{ campo: 'items', mensaje: `Tu carrito puede tener hasta ${maxItems} productos distintos` }]);
  }
  const maxCantidad = config.reservaMaxCantidad();
  if (items.some((i) => i.cantidad > maxCantidad)) {
    return invalido(res, [{ campo: 'cantidad', mensaje: `Puedes reservar hasta ${maxCantidad} unidades por producto` }]);
  }

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const activas = await pedidosPendientes(cliente, req.usuario.id);
    if (activas >= config.reservaMaxActivas()) {
      await cliente.query('ROLLBACK');
      return res.status(409).json({ error: mensajeLimiteActivas(activas) });
    }

    // Orden fijo para que dos carritos simultáneos no se bloqueen entre sí
    items.sort((a, b) => a.botica_id - b.botica_id || a.medicamento_id - b.medicamento_id);

    const pedidoId = crypto.randomUUID();
    const minutos = config.reservaMinutos();
    for (const item of items) {
      const separado = await separarStock(cliente, item);
      if (separado.status) {
        await cliente.query('ROLLBACK');
        const cuerpo = { ...separado.cuerpo, botica_id: String(item.botica_id), medicamento_id: String(item.medicamento_id) };
        if (separado.producto) cuerpo.error = `${separado.producto}: ${cuerpo.error}`;
        return res.status(separado.status).json(cuerpo);
      }
      await insertarReserva(cliente, { usuarioId: req.usuario.id, ...item, precio: separado.precio, minutos, pedidoId });
    }
    await cliente.query('COMMIT');

    const reservas = await obtenerPedidoDeUsuario(pool, pedidoId, req.usuario.id);
    return res.status(201).json({
      pedido: resumirPedido(pedidoId, reservas),
      minutos_para_pagar: minutos,
      mensaje: `Separamos tus productos por ${minutos} minutos. Paga antes de que se liberen.`,
    });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

// "Mis reservas" (HU12) e historial (HU21): primero las pendientes de pago, luego las más recientes
async function listarReservas(req, res) {
  const f = listarReservasSchema.safeParse(req.query);
  if (!f.success) return invalido(res, detallesDeError(f.error));

  const filtros = {
    todas: '',
    activas: "AND r.estado IN ('pendiente_pago', 'pagada')",
    historial: "AND r.estado IN ('entregada', 'expirada', 'cancelada')",
    pendiente_pago: "AND r.estado = 'pendiente_pago'",
    pagada: "AND r.estado = 'pagada'",
    entregada: "AND r.estado = 'entregada'",
    expirada: "AND r.estado = 'expirada'",
    cancelada: "AND r.estado = 'cancelada'",
  };

  // HU21 escenario 3: rango de fechas (se compara con la fecha de creación, en hora de Lima)
  const params = [req.usuario.id];
  let rango = '';
  if (f.data.desde) {
    params.push(f.data.desde);
    rango += ` AND (r.creado_en AT TIME ZONE 'America/Lima')::date >= $${params.length}::date`;
  }
  if (f.data.hasta) {
    params.push(f.data.hasta);
    rango += ` AND (r.creado_en AT TIME ZONE 'America/Lima')::date <= $${params.length}::date`;
  }
  // En curso: primero lo pendiente de pago. Historial: de la más reciente a la más antigua (HU21 escenario 1).
  const orden = ['activas', 'pendiente_pago'].includes(f.data.estado)
    ? "(r.estado = 'pendiente_pago') DESC, r.creado_en DESC"
    : 'r.creado_en DESC, r.id DESC';

  try {
    await liberarVencidas();
    const { rows } = await pool.query(
      SELECT_RESERVA +
        ` WHERE r.usuario_id = $1 ${filtros[f.data.estado]} ${rango}
          ORDER BY ${orden}
          LIMIT 200`,
      params
    );
    const resumen = await pool.query(
      `SELECT count(*) FILTER (WHERE estado IN ('pagada', 'entregada'))::int AS compras,
              COALESCE(sum(total) FILTER (WHERE estado IN ('pagada', 'entregada')), 0)::float8 AS total_gastado,
              count(*) FILTER (WHERE estado = 'pendiente_pago')::int AS pendientes_pago,
              count(*) FILTER (WHERE estado = 'pagada')::int AS por_recoger
         FROM reservas WHERE usuario_id = $1`,
      [req.usuario.id]
    );
    const cuerpo = { reservas: rows, resumen: resumen.rows[0], aviso_minutos: config.avisoExpiracionMinutos() };
    if (rows.length === 0) {
      cuerpo.mensaje =
        rango || !['todas', 'historial'].includes(f.data.estado)
          ? 'No hay reservas que coincidan con el filtro'
          : 'Aún no tienes reservas ni compras registradas';
    }
    return res.status(200).json(cuerpo);
  } catch (error) {
    return error500(res, error);
  }
}

async function obtenerReserva(req, res) {
  const id = idReservaSchema.safeParse(req.params);
  if (!id.success) return invalido(res, detallesDeError(id.error));
  try {
    await liberarVencidas();
    const reserva = await obtenerReservaDeUsuario(pool, id.data.id, req.usuario.id);
    if (!reserva) return res.status(404).json({ error: 'Reserva no encontrada' });
    return res.status(200).json({ reserva });
  } catch (error) {
    return error500(res, error);
  }
}

async function obtenerPedido(req, res) {
  const id = idPedidoSchema.safeParse(req.params);
  if (!id.success) return invalido(res, detallesDeError(id.error));
  try {
    await liberarVencidas();
    const reservas = await obtenerPedidoDeUsuario(pool, id.data.pedido, req.usuario.id);
    if (reservas.length === 0) return res.status(404).json({ error: 'Pedido no encontrado' });
    return res.status(200).json({ pedido: resumirPedido(id.data.pedido, reservas) });
  } catch (error) {
    return error500(res, error);
  }
}

// Cobra y confirma un grupo de reservas ya bloqueadas (FOR UPDATE) dentro de la transacción.
// Devuelve null si todo salió bien o { status, cuerpo, commit } con el error.
async function cobrar(cliente, reservas, pago) {
  const pendientes = reservas.filter((r) => r.estado === 'pendiente_pago');

  if (pendientes.length === 0) {
    if (reservas.some((r) => r.estado === 'expirada')) {
      return {
        status: 410,
        commit: true, // conserva la liberación de stock hecha antes
        cuerpo: {
          error: 'El tiempo para pagar terminó y el producto fue liberado. Puedes volver a reservarlo si aún hay stock.',
          estado: 'expirada',
        },
      };
    }
    return { status: 409, cuerpo: { error: 'Esta reserva ya no está pendiente de pago', estado: reservas[0].estado } };
  }

  const monto = Math.round(pendientes.reduce((s, r) => s + r.total, 0) * 100) / 100;
  const cobro = await procesarPago({ metodo: pago.metodo, datos: pago, monto });
  if (!cobro.aprobado) {
    return { status: 402, cuerpo: { error: cobro.motivo, estado: 'pendiente_pago' } };
  }

  for (const r of pendientes) {
    await cliente.query(
      `UPDATE inventario
          SET stock = stock - $3, stock_reservado = stock_reservado - $3
        WHERE botica_id = $1 AND medicamento_id = $2`,
      [r.botica_id, r.medicamento_id, r.cantidad]
    );
  }
  await cliente.query(
    `UPDATE reservas
        SET estado = 'pagada', pagada_en = now(), metodo_pago = $2, pago_referencia = $3
      WHERE id = ANY($1::bigint[])`,
    [pendientes.map((r) => r.id), cobro.descripcion, cobro.referencia]
  );
  return null;
}

const SELECT_PARA_PAGO =
  'SELECT id, estado, cantidad, total::float8 AS total, botica_id, medicamento_id FROM reservas ';

// Paga una reserva dentro del plazo. El stock ya estaba separado: ahora se descuenta de verdad.
async function pagarReserva(req, res) {
  const id = idReservaSchema.safeParse(req.params);
  const pago = pagoSchema.safeParse(req.body);
  if (!id.success || !pago.success) {
    return invalido(res, [
      ...(id.success ? [] : detallesDeError(id.error)),
      ...(pago.success ? [] : detallesDeError(pago.error)),
    ]);
  }

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const { rows } = await cliente.query(SELECT_PARA_PAGO + 'WHERE id = $1 AND usuario_id = $2 FOR UPDATE', [
      id.data.id,
      req.usuario.id,
    ]);
    if (!rows[0]) {
      await cliente.query('ROLLBACK');
      return res.status(404).json({ error: 'Reserva no encontrada' });
    }

    const fallo = await cobrar(cliente, rows, pago.data);
    if (fallo) {
      await cliente.query(fallo.commit ? 'COMMIT' : 'ROLLBACK');
      return res.status(fallo.status).json(fallo.cuerpo);
    }
    await cliente.query('COMMIT');

    const actualizada = await obtenerReservaDeUsuario(pool, rows[0].id, req.usuario.id);
    return res.status(200).json({
      reserva: actualizada,
      mensaje: 'Pago confirmado. Presenta tu código QR de retiro en la botica.',
    });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

// HU06 + HU09: paga todo lo pendiente del pedido del carrito con un solo cobro
async function pagarPedido(req, res) {
  const id = idPedidoSchema.safeParse(req.params);
  const pago = pagoSchema.safeParse(req.body);
  if (!id.success || !pago.success) {
    return invalido(res, [
      ...(id.success ? [] : detallesDeError(id.error)),
      ...(pago.success ? [] : detallesDeError(pago.error)),
    ]);
  }

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const { rows } = await cliente.query(
      SELECT_PARA_PAGO + 'WHERE pedido_id = $1 AND usuario_id = $2 ORDER BY id FOR UPDATE',
      [id.data.pedido, req.usuario.id]
    );
    if (rows.length === 0) {
      await cliente.query('ROLLBACK');
      return res.status(404).json({ error: 'Pedido no encontrado' });
    }

    const fallo = await cobrar(cliente, rows, pago.data);
    if (fallo) {
      await cliente.query(fallo.commit ? 'COMMIT' : 'ROLLBACK');
      return res.status(fallo.status).json(fallo.cuerpo);
    }
    await cliente.query('COMMIT');

    const reservas = await obtenerPedidoDeUsuario(pool, id.data.pedido, req.usuario.id);
    return res.status(200).json({
      pedido: resumirPedido(id.data.pedido, reservas),
      mensaje: 'Pago confirmado. Presenta tu código QR en la botica para recoger tus productos.',
    });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

const MENSAJES_NO_CANCELABLE = {
  pagada: 'Esta reserva ya está pagada. Para anularla acércate a la botica.',
  entregada: 'Esta reserva ya fue entregada.',
  expirada: 'Esta reserva ya venció.',
  cancelada: 'Esta reserva ya estaba cancelada.',
};

// Devuelve el stock separado de las reservas pendientes y las marca como canceladas
async function liberarYCancelar(cliente, pendientes) {
  for (const r of pendientes) {
    await cliente.query(
      `UPDATE inventario SET stock_reservado = GREATEST(0, stock_reservado - $3)
        WHERE botica_id = $1 AND medicamento_id = $2`,
      [r.botica_id, r.medicamento_id, r.cantidad]
    );
  }
  await cliente.query("UPDATE reservas SET estado = 'cancelada', cancelada_en = now() WHERE id = ANY($1::bigint[])", [
    pendientes.map((r) => r.id),
  ]);
}

const SELECT_PARA_CANCELAR = 'SELECT id, estado, cantidad, botica_id, medicamento_id FROM reservas ';

// HU19: cancela una reserva pendiente y devuelve el stock de inmediato
async function cancelarReserva(req, res) {
  const id = idReservaSchema.safeParse(req.params);
  if (!id.success) return invalido(res, detallesDeError(id.error));

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const { rows } = await cliente.query(SELECT_PARA_CANCELAR + 'WHERE id = $1 AND usuario_id = $2 FOR UPDATE', [
      id.data.id,
      req.usuario.id,
    ]);
    const reserva = rows[0];

    if (!reserva) {
      await cliente.query('ROLLBACK');
      return res.status(404).json({ error: 'Reserva no encontrada' });
    }
    if (reserva.estado !== 'pendiente_pago') {
      await cliente.query('COMMIT');
      return res.status(409).json({ error: MENSAJES_NO_CANCELABLE[reserva.estado], estado: reserva.estado });
    }

    await liberarYCancelar(cliente, [reserva]);
    await cliente.query('COMMIT');

    const actualizada = await obtenerReservaDeUsuario(pool, reserva.id, req.usuario.id);
    return res.status(200).json({ reserva: actualizada, mensaje: 'Reserva cancelada. El producto fue liberado.' });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

// HU19 + HU06: cancela todo lo que siga pendiente en un pedido del carrito
async function cancelarPedido(req, res) {
  const id = idPedidoSchema.safeParse(req.params);
  if (!id.success) return invalido(res, detallesDeError(id.error));

  const cliente = await pool.connect();
  try {
    await cliente.query('BEGIN');
    await liberarVencidas(cliente);

    const { rows } = await cliente.query(
      SELECT_PARA_CANCELAR + 'WHERE pedido_id = $1 AND usuario_id = $2 ORDER BY id FOR UPDATE',
      [id.data.pedido, req.usuario.id]
    );
    if (rows.length === 0) {
      await cliente.query('ROLLBACK');
      return res.status(404).json({ error: 'Pedido no encontrado' });
    }
    const pendientes = rows.filter((r) => r.estado === 'pendiente_pago');
    if (pendientes.length === 0) {
      await cliente.query('COMMIT');
      return res.status(409).json({ error: MENSAJES_NO_CANCELABLE[rows[0].estado], estado: rows[0].estado });
    }

    await liberarYCancelar(cliente, pendientes);
    await cliente.query('COMMIT');

    const reservas = await obtenerPedidoDeUsuario(pool, id.data.pedido, req.usuario.id);
    return res.status(200).json({
      pedido: resumirPedido(id.data.pedido, reservas),
      mensaje: 'Pedido cancelado. Los productos fueron liberados.',
    });
  } catch (error) {
    await cliente.query('ROLLBACK').catch(() => {});
    return error500(res, error);
  } finally {
    cliente.release();
  }
}

module.exports = {
  crearReserva,
  confirmarCarrito,
  listarReservas,
  obtenerReserva,
  obtenerPedido,
  pagarReserva,
  pagarPedido,
  cancelarReserva,
  cancelarPedido,
};
