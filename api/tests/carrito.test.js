const request = require('supertest');
const app = require('../src/app');
const pool = require('../src/db');
const { avisarPorVencer } = require('../src/services/reservas.service');

// HU06 (carrito), HU09 (pago del pedido), HU10 (código QR), HU12/HU21 (estado e historial), HU18 (aviso)
const sufijo = Date.now();
const password = 'clave12345';
const TARJETA_OK = { metodo: 'tarjeta', numero_tarjeta: '4111 1111 1111 1111', vencimiento: '12/99', cvv: '123' };

let token;
let elna;
const ids = {};
const originales = {};

const con = (req) => req.set('Authorization', 'Bearer ' + token);
const inventario = async (medId) =>
  (
    await pool.query('SELECT stock, stock_reservado FROM inventario WHERE botica_id = $1 AND medicamento_id = $2', [
      elna,
      medId,
    ])
  ).rows[0];
const carrito = (items) => con(request(app).post('/api/v1/reservas/carrito')).send({ items });

beforeAll(async () => {
  const email = `carrito-test-${sufijo}@correo.com`;
  await request(app).post('/api/v1/auth/registro').send({ nombre: 'Cliente Carrito', email, password, acepta_terminos: true });
  token = (await request(app).post('/api/v1/auth/login').send({ email, password })).body.token;

  elna = (await pool.query("SELECT id FROM boticas WHERE nombre = 'Botica Elna'")).rows[0].id;
  for (const nombre of ['Buscapina', 'Omeprazol MK', 'Suero Oral MK']) {
    ids[nombre] = (await pool.query('SELECT id FROM medicamentos WHERE nombre = $1', [nombre])).rows[0].id;
    originales[ids[nombre]] = await inventario(ids[nombre]);
  }
});

afterAll(async () => {
  await pool.query("DELETE FROM usuarios WHERE email LIKE 'carrito-test-%'");
  for (const [medId, o] of Object.entries(originales)) {
    await pool.query('UPDATE inventario SET stock = $1, stock_reservado = $2 WHERE botica_id = $3 AND medicamento_id = $4', [
      o.stock,
      o.stock_reservado,
      elna,
      medId,
    ]);
  }
  await pool.end();
});

describe('HU06 – Carrito de compras', () => {
  let pedido;

  it('rechaza un carrito vacío', async () => {
    const res = await carrito([]);
    expect(res.statusCode).toBe(400);
    expect(res.body.detalles[0].mensaje).toMatch(/vacío/);
  });

  it('si un producto no alcanza, no separa nada (todo o nada)', async () => {
    const antes = await inventario(ids.Buscapina);
    const res = await carrito([
      { botica_id: elna, medicamento_id: ids.Buscapina, cantidad: 1 },
      { botica_id: elna, medicamento_id: ids['Suero Oral MK'], cantidad: 5 }, // solo hay 3
    ]);
    expect(res.statusCode).toBe(409);
    expect(res.body.error).toMatch(/Suero Oral MK/);
    expect(await inventario(ids.Buscapina)).toEqual(antes);
  });

  it('separa todos los productos en un solo pedido', async () => {
    const res = await carrito([
      { botica_id: elna, medicamento_id: ids.Buscapina, cantidad: 2 },
      { botica_id: elna, medicamento_id: ids['Omeprazol MK'], cantidad: 1 },
      { botica_id: elna, medicamento_id: ids.Buscapina, cantidad: 1 }, // repetido: se suma
    ]);
    expect(res.statusCode).toBe(201);
    pedido = res.body.pedido;
    expect(pedido.reservas).toHaveLength(2);
    expect(pedido.pendiente_pago).toBe(true);
    expect(pedido.segundos_restantes).toBeGreaterThan(14 * 60);
    const buscapina = pedido.reservas.find((r) => r.medicamento_nombre === 'Buscapina');
    expect(buscapina.cantidad).toBe(3);
    expect(pedido.total).toBeCloseTo(pedido.reservas.reduce((s, r) => s + r.total, 0), 2);
    expect((await inventario(ids.Buscapina)).stock_reservado).toBe(originales[ids.Buscapina].stock_reservado + 3);
  });

  it('el pedido cuenta como una sola reserva pendiente y se consulta por su id', async () => {
    const res = await con(request(app).get(`/api/v1/reservas/pedidos/${pedido.id}`));
    expect(res.statusCode).toBe(200);
    expect(res.body.pedido.reservas).toHaveLength(2);

    const lista = await con(request(app).get('/api/v1/reservas').query({ estado: 'activas' }));
    expect(lista.body.resumen.pendientes_pago).toBe(2);
    expect(lista.body.reservas.every((r) => r.pedido_id === pedido.id)).toBe(true);
  });

  it('HU18: avisa una sola vez cuando el pedido está por vencer', async () => {
    await pool.query("UPDATE reservas SET expira_en = now() + interval '3 minutes' WHERE pedido_id = $1", [pedido.id]);
    const log = jest.spyOn(console, 'log').mockImplementation(() => {});
    expect(await avisarPorVencer()).toBeGreaterThanOrEqual(1);
    const segunda = await pool.query('SELECT count(*)::int AS n FROM reservas WHERE pedido_id = $1 AND aviso_expiracion_en IS NULL', [
      pedido.id,
    ]);
    expect(segunda.rows[0].n).toBe(0);
    log.mockRestore();
  });

  it('HU09: paga todo el pedido con un solo cobro y entrega los códigos QR', async () => {
    const rechazo = await con(request(app).post(`/api/v1/reservas/pedidos/${pedido.id}/pagar`)).send({
      ...TARJETA_OK,
      numero_tarjeta: '4111111111110000',
    });
    expect(rechazo.statusCode).toBe(402);

    const res = await con(request(app).post(`/api/v1/reservas/pedidos/${pedido.id}/pagar`)).send(TARJETA_OK);
    expect(res.statusCode).toBe(200);
    expect(res.body.pedido.pendiente_pago).toBe(false);
    for (const r of res.body.pedido.reservas) {
      expect(r.estado).toBe('pagada');
      expect(r.codigo).toMatch(/^[A-Z0-9]{6}$/);
    }
    const buscapina = await inventario(ids.Buscapina);
    expect(buscapina.stock).toBe(originales[ids.Buscapina].stock - 3);
    expect(buscapina.stock_reservado).toBe(originales[ids.Buscapina].stock_reservado);

    const otraVez = await con(request(app).post(`/api/v1/reservas/pedidos/${pedido.id}/pagar`)).send(TARJETA_OK);
    expect(otraVez.statusCode).toBe(409);
  });

  it('HU19: cancelar un pedido libera todo su stock', async () => {
    const nuevo = await carrito([
      { botica_id: elna, medicamento_id: ids['Omeprazol MK'], cantidad: 2 },
      { botica_id: elna, medicamento_id: ids['Suero Oral MK'], cantidad: 1 },
    ]);
    expect(nuevo.statusCode).toBe(201);
    const res = await con(request(app).post(`/api/v1/reservas/pedidos/${nuevo.body.pedido.id}/cancelar`));
    expect(res.statusCode).toBe(200);
    expect(res.body.pedido.reservas.every((r) => r.estado === 'cancelada')).toBe(true);
    expect((await inventario(ids['Suero Oral MK'])).stock_reservado).toBe(originales[ids['Suero Oral MK']].stock_reservado);
  });

  it('HU21: el historial filtra las reservas terminadas y resume lo gastado', async () => {
    const res = await con(request(app).get('/api/v1/reservas').query({ estado: 'historial' }));
    expect(res.statusCode).toBe(200);
    expect(res.body.reservas.length).toBeGreaterThanOrEqual(2);
    expect(res.body.reservas.every((r) => ['entregada', 'expirada', 'cancelada'].includes(r.estado))).toBe(true);
    expect(res.body.resumen.compras).toBe(2);
    expect(res.body.resumen.total_gastado).toBeGreaterThan(0);

    const malo = await con(request(app).get('/api/v1/reservas').query({ estado: 'otra' }));
    expect(malo.statusCode).toBe(400);
  });

  it('un id de pedido inválido responde 400 y uno inexistente 404', async () => {
    expect((await con(request(app).get('/api/v1/reservas/pedidos/abc'))).statusCode).toBe(400);
    const res = await con(request(app).get('/api/v1/reservas/pedidos/00000000-0000-4000-8000-000000000000'));
    expect(res.statusCode).toBe(404);
  });
});

describe('HU08 – Productos relacionados', () => {
  it('sugiere productos con stock de la misma categoría o complementarios', async () => {
    const res = await request(app).get(`/api/v1/medicamentos/${ids.Buscapina}/relacionados`);
    expect(res.statusCode).toBe(200);
    expect(res.body.relacionados.length).toBeGreaterThan(0);
    for (const r of res.body.relacionados) {
      expect(String(r.id)).not.toBe(String(ids.Buscapina));
      expect(['relacionado', 'complementario']).toContain(r.tipo);
      expect(r.requiere_receta).toBe(false);
    }
  });

  it('responde 404 si el medicamento no existe', async () => {
    expect((await request(app).get('/api/v1/medicamentos/999999/relacionados')).statusCode).toBe(404);
  });
});
