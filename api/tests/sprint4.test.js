const request = require('supertest');
const app = require('../src/app');
const pool = require('../src/db');
const { avisarPorVencer, liberarVencidas } = require('../src/services/reservas.service');

// Sprint 4 – criterios de aceptación de la sección 3.4.1.1:
// HU12 (seguimiento), HU21 (historial), HU08 (sugerencias), HU18 (aviso), HU27 (stock desactualizado)
const sufijo = Date.now();
const password = 'clave12345';
const TARJETA_OK = { metodo: 'tarjeta', numero_tarjeta: '4111 1111 1111 1111', vencimiento: '12/99', cvv: '123' };

let tokenA;
let tokenB;
let tokenVacio;
let tokenElna;
let tokenSaludTotal;
let elna;
const ids = {};
const originales = {};

const con = (token) => (req) => req.set('Authorization', 'Bearer ' + token);
const inventario = async (medId) =>
  (
    await pool.query(
      'SELECT stock, stock_reservado, precio::float8 AS precio, actualizado_en, actualizado_por FROM inventario WHERE botica_id = $1 AND medicamento_id = $2',
      [elna, medId]
    )
  ).rows[0];

async function crearCliente(nombre) {
  const email = `sprint4-test-${nombre}-${sufijo}@correo.com`;
  await request(app).post('/api/v1/auth/registro').send({ nombre: `Cliente ${nombre}`, email, password, acepta_terminos: true });
  return (await request(app).post('/api/v1/auth/login').send({ email, password })).body.token;
}

const reservar = (token, medicamento, cantidad = 1) =>
  con(token)(request(app).post('/api/v1/reservas')).send({ botica_id: elna, medicamento_id: ids[medicamento], cantidad });

const silenciar = () => jest.spyOn(console, 'log').mockImplementation(() => {});

beforeAll(async () => {
  tokenA = await crearCliente('a');
  tokenB = await crearCliente('b');
  tokenVacio = await crearCliente('vacio');
  tokenElna = (
    await request(app).post('/api/v1/auth/login-personal').send({ email: 'personal.elna@farmiq.test', password: 'Personal123' })
  ).body.token;
  tokenSaludTotal = (
    await request(app)
      .post('/api/v1/auth/login-personal')
      .send({ email: 'personal.saludtotal@farmiq.test', password: 'Personal123' })
  ).body.token;

  elna = (await pool.query("SELECT id FROM boticas WHERE nombre = 'Botica Elna'")).rows[0].id;
  for (const nombre of ['Simeticona MK', 'Cetirizina MK', 'Vitamina C MK', 'Paracetamol Genfar', 'Povidona Yodada MK', 'Suero Oral MK']) {
    ids[nombre] = (await pool.query('SELECT id FROM medicamentos WHERE nombre = $1', [nombre])).rows[0].id;
    originales[ids[nombre]] = await inventario(ids[nombre]);
  }
});

afterAll(async () => {
  await pool.query("DELETE FROM usuarios WHERE email LIKE 'sprint4-test-%'");
  await pool.query("DELETE FROM medicamentos WHERE nombre LIKE 'TEST Sprint4 %'");
  for (const [medId, o] of Object.entries(originales)) {
    await pool.query(
      `UPDATE inventario SET stock = $1, stock_reservado = $2, precio = $3, actualizado_en = $4, actualizado_por = $5
        WHERE botica_id = $6 AND medicamento_id = $7`,
      [o.stock, o.stock_reservado, o.precio, o.actualizado_en, o.actualizado_por, elna, medId]
    );
  }
  await pool.end();
});

describe('HU12 – Seguimiento en tiempo real del estado de la reserva', () => {
  let reserva;

  it('escenario 1: muestra el estado actual con la fecha y hora de su última actualización', async () => {
    const res = await reservar(tokenA, 'Simeticona MK');
    expect(res.statusCode).toBe(201);
    reserva = res.body.reserva;
    expect(reserva.estado).toBe('pendiente_pago');
    expect(reserva.actualizado_en).toBeTruthy();

    const lista = await con(tokenA)(request(app).get('/api/v1/reservas').query({ estado: 'activas' }));
    const enLista = lista.body.reservas.find((r) => String(r.id) === String(reserva.id));
    expect(enLista.estado).toBe('pendiente_pago');
    expect(enLista.actualizado_en).toBeTruthy();
  });

  it('escenario 2: al cambiar el estado en el servidor, la consulta devuelve el nuevo estado y renueva la hora', async () => {
    const antes = new Date(reserva.actualizado_en).getTime();
    await new Promise((r) => setTimeout(r, 20));
    const pago = await con(tokenA)(request(app).post(`/api/v1/reservas/${reserva.id}/pagar`)).send(TARJETA_OK);
    expect(pago.statusCode).toBe(200);

    const res = await con(tokenA)(request(app).get(`/api/v1/reservas/${reserva.id}`));
    expect(res.body.reserva.estado).toBe('pagada');
    expect(new Date(res.body.reserva.actualizado_en).getTime()).toBeGreaterThan(antes);
  });

  it('escenario 3: una reserva pendiente que supera el tiempo límite pasa sola a expirada y libera el stock', async () => {
    const antes = await inventario(ids['Cetirizina MK']);
    const res = await reservar(tokenA, 'Cetirizina MK', 2);
    expect(res.statusCode).toBe(201);
    expect((await inventario(ids['Cetirizina MK'])).stock_reservado).toBe(antes.stock_reservado + 2);

    await pool.query("UPDATE reservas SET expira_en = now() - interval '1 second' WHERE id = $1", [res.body.reserva.id]);
    const consulta = await con(tokenA)(request(app).get(`/api/v1/reservas/${res.body.reserva.id}`));
    expect(consulta.body.reserva.estado).toBe('expirada');
    expect(consulta.body.reserva.expirada_en).toBeTruthy();
    expect((await inventario(ids['Cetirizina MK'])).stock_reservado).toBe(antes.stock_reservado);
  });

  it('escenario 4: otro cliente no puede ver la reserva', async () => {
    const res = await con(tokenB)(request(app).get(`/api/v1/reservas/${reserva.id}`));
    expect(res.statusCode).toBe(404);
    expect(res.body.reserva).toBeUndefined();

    const sinSesion = await request(app).get(`/api/v1/reservas/${reserva.id}`);
    expect(sinSesion.statusCode).toBe(401);
  });
});

describe('HU21 – Historial de compras y reservas', () => {
  it('escenario 1: lista todo de la más reciente a la más antigua', async () => {
    const res = await con(tokenA)(request(app).get('/api/v1/reservas').query({ estado: 'todas' }));
    expect(res.statusCode).toBe(200);
    expect(res.body.reservas.length).toBeGreaterThanOrEqual(2);
    const fechas = res.body.reservas.map((r) => new Date(r.creado_en).getTime());
    expect([...fechas].sort((a, b) => b - a)).toEqual(fechas);
  });

  it('escenario 2: cada registro trae código, botica, fecha, monto, estado y medicamento', async () => {
    const res = await con(tokenA)(request(app).get('/api/v1/reservas').query({ estado: 'todas' }));
    const pagada = res.body.reservas.find((r) => r.estado === 'pagada');
    for (const campo of ['codigo', 'botica_nombre', 'creado_en', 'total', 'estado', 'medicamento_nombre', 'cantidad']) {
      expect(pagada[campo]).toBeDefined();
    }
    expect(pagada.codigo).toMatch(/^[A-Z0-9]{6}$/);
  });

  it('escenario 3: filtra por estado y por rango de fechas', async () => {
    const vencidas = await con(tokenA)(request(app).get('/api/v1/reservas').query({ estado: 'expirada' }));
    expect(vencidas.body.reservas.length).toBeGreaterThanOrEqual(1);
    expect(vencidas.body.reservas.every((r) => r.estado === 'expirada')).toBe(true);

    const hoy = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Lima' }).format(new Date());
    const deHoy = await con(tokenA)(request(app).get('/api/v1/reservas').query({ estado: 'historial', desde: hoy, hasta: hoy }));
    expect(deHoy.statusCode).toBe(200);
    expect(deHoy.body.reservas.length).toBeGreaterThanOrEqual(1);

    const antiguo = await con(tokenA)(
      request(app).get('/api/v1/reservas').query({ estado: 'todas', desde: '2020-01-01', hasta: '2020-01-31' })
    );
    expect(antiguo.body.reservas).toHaveLength(0);
    expect(antiguo.body.mensaje).toMatch(/coincidan/);

    const alReves = await con(tokenA)(request(app).get('/api/v1/reservas').query({ desde: '2026-02-01', hasta: '2026-01-01' }));
    expect(alReves.statusCode).toBe(400);
    const malFormato = await con(tokenA)(request(app).get('/api/v1/reservas').query({ desde: '01/02/2026' }));
    expect(malFormato.statusCode).toBe(400);
  });

  it('escenario 4: sin registros responde con un mensaje y sin error', async () => {
    const res = await con(tokenVacio)(request(app).get('/api/v1/reservas').query({ estado: 'todas' }));
    expect(res.statusCode).toBe(200);
    expect(res.body.reservas).toEqual([]);
    expect(res.body.mensaje).toMatch(/Aún no tienes reservas/);
  });
});

describe('HU08 – Productos recomendados o relacionados', () => {
  it('escenario 1: en el detalle muestra nombre, presentación, precio y botica de cada sugerencia', async () => {
    const res = await request(app).get(`/api/v1/medicamentos/${ids['Paracetamol Genfar']}/relacionados`);
    expect(res.statusCode).toBe(200);
    expect(res.body.relacionados.length).toBeGreaterThan(0);
    for (const s of res.body.relacionados) {
      expect(s.nombre).toBeTruthy();
      expect(s).toHaveProperty('presentacion');
      expect(s.precio).toBeGreaterThan(0);
      expect(s.botica_id).toBeTruthy();
      expect(s.botica_nombre).toBeTruthy();
      expect(s.stock_disponible).toBeGreaterThan(0);
    }
  });

  it('escenario 1: también sugiere productos para el carrito, prefiriendo la botica del carrito', async () => {
    const res = await request(app)
      .get('/api/v1/medicamentos/sugerencias')
      .query({ ids: `${ids['Paracetamol Genfar']},${ids['Simeticona MK']}`, botica_id: String(elna) });
    expect(res.statusCode).toBe(200);
    expect(res.body.relacionados.length).toBeGreaterThan(0);
    const enCarrito = [String(ids['Paracetamol Genfar']), String(ids['Simeticona MK'])];
    expect(res.body.relacionados.some((s) => enCarrito.includes(String(s.id)))).toBe(false);

    const mal = await request(app).get('/api/v1/medicamentos/sugerencias').query({ ids: 'abc' });
    expect(mal.statusCode).toBe(400);
  });

  it('escenario 2: omite productos agotados', async () => {
    const res = await request(app).get(`/api/v1/medicamentos/${ids['Paracetamol Genfar']}/relacionados`);
    const elegido = res.body.relacionados[0];
    const guardado = await pool.query('SELECT botica_id, stock, stock_reservado FROM inventario WHERE medicamento_id = $1', [
      elegido.id,
    ]);
    try {
      await pool.query('UPDATE inventario SET stock_reservado = stock WHERE medicamento_id = $1', [elegido.id]);
      const otra = await request(app).get(`/api/v1/medicamentos/${ids['Paracetamol Genfar']}/relacionados`);
      expect(otra.body.relacionados.map((s) => String(s.id))).not.toContain(String(elegido.id));
    } finally {
      for (const g of guardado.rows) {
        await pool.query('UPDATE inventario SET stock_reservado = $1 WHERE medicamento_id = $2 AND botica_id = $3', [
          g.stock_reservado,
          elegido.id,
          g.botica_id,
        ]);
      }
    }
  });

  it('escenario 3: una sugerencia se puede agregar a la reserva respetando el stock disponible', async () => {
    const res = await request(app)
      .get('/api/v1/medicamentos/sugerencias')
      .query({ ids: String(ids['Paracetamol Genfar']), botica_id: String(elna) });
    const s = res.body.relacionados[0];
    const demasiado = await con(tokenB)(request(app).post('/api/v1/reservas/carrito')).send({
      items: [{ botica_id: s.botica_id, medicamento_id: s.id, cantidad: s.stock_disponible + 1 }],
    });
    expect([400, 409]).toContain(demasiado.statusCode);

    const ok = await con(tokenB)(request(app).post('/api/v1/reservas/carrito')).send({
      items: [{ botica_id: s.botica_id, medicamento_id: s.id, cantidad: 1 }],
    });
    expect(ok.statusCode).toBe(201);
    await con(tokenB)(request(app).post(`/api/v1/reservas/pedidos/${ok.body.pedido.id}/cancelar`));
  });

  it('escenario 4: sin productos relacionados la lista viene vacía (la app oculta la sección)', async () => {
    const nuevo = await pool.query(
      `INSERT INTO medicamentos (nombre, principio_activo, concentracion, presentacion, categoria)
       VALUES ($1, 'Principio único de prueba', '1 mg', 'Caja x 1', 'Categoría sin relación') RETURNING id`,
      [`TEST Sprint4 ${sufijo}`]
    );
    const res = await request(app).get(`/api/v1/medicamentos/${nuevo.rows[0].id}/relacionados`);
    expect(res.statusCode).toBe(200);
    expect(res.body.relacionados).toEqual([]);
  });
});

describe('HU18 – Notificación antes de que expire la reserva', () => {
  let reserva;

  it('escenario 1: avisa con el código de reserva, el tiempo restante y el acceso al pago', async () => {
    reserva = (await reservar(tokenB, 'Vitamina C MK')).body.reserva;
    await pool.query("UPDATE reservas SET expira_en = now() + interval '2 minutes' WHERE id = $1", [reserva.id]);
    const log = silenciar();
    expect(await avisarPorVencer()).toBeGreaterThanOrEqual(1);
    log.mockRestore();

    const res = await con(tokenB)(request(app).get('/api/v1/notificaciones'));
    expect(res.statusCode).toBe(200);
    const aviso = res.body.notificaciones.find((n) => String(n.reserva_id) === String(reserva.id));
    expect(aviso.tipo).toBe('por_vencer');
    expect(aviso.mensaje).toContain(`#${reserva.id}`);
    expect(aviso.mensaje).toMatch(/minutos/);
    expect(aviso.reserva_estado).toBe('pendiente_pago');
    expect(aviso.segundos_restantes).toBeGreaterThan(0);
    expect(res.body.no_leidas).toBeGreaterThanOrEqual(1);
  });

  it('escenario 2: no repite el aviso para la misma reserva', async () => {
    const log = silenciar();
    await avisarPorVencer();
    await avisarPorVencer();
    log.mockRestore();
    const { rows } = await pool.query("SELECT count(*)::int AS n FROM notificaciones WHERE reserva_id = $1 AND tipo = 'por_vencer'", [
      reserva.id,
    ]);
    expect(rows[0].n).toBe(1);
  });

  it('escenario 3: si se paga o cancela antes del umbral, no se envía aviso', async () => {
    const pagada = (await reservar(tokenB, 'Povidona Yodada MK')).body.reserva;
    await con(tokenB)(request(app).post(`/api/v1/reservas/${pagada.id}/pagar`)).send(TARJETA_OK);
    const cancelada = (await reservar(tokenB, 'Simeticona MK')).body.reserva;
    await con(tokenB)(request(app).post(`/api/v1/reservas/${cancelada.id}/cancelar`));
    await pool.query("UPDATE reservas SET expira_en = now() + interval '1 minute' WHERE id = ANY($1::bigint[])", [
      [pagada.id, cancelada.id],
    ]);

    const log = silenciar();
    await avisarPorVencer();
    log.mockRestore();
    const { rows } = await pool.query('SELECT count(*)::int AS n FROM notificaciones WHERE reserva_id = ANY($1::bigint[])', [
      [pagada.id, cancelada.id],
    ]);
    expect(rows[0].n).toBe(0);
  });

  it('escenario 4: una reserva ya vencida no recibe aviso preventivo, solo el de vencimiento', async () => {
    const vencida = (await reservar(tokenB, 'Cetirizina MK')).body.reserva;
    await pool.query("UPDATE reservas SET expira_en = now() - interval '1 second' WHERE id = $1", [vencida.id]);
    await liberarVencidas();
    const log = silenciar();
    await avisarPorVencer();
    log.mockRestore();

    const { rows } = await pool.query('SELECT tipo FROM notificaciones WHERE reserva_id = $1', [vencida.id]);
    expect(rows.map((r) => r.tipo)).toEqual(['vencida']);
  });

  it('las notificaciones se marcan como leídas y son privadas', async () => {
    const lista = await con(tokenB)(request(app).get('/api/v1/notificaciones'));
    const id = lista.body.notificaciones[0].id;

    const ajena = await con(tokenA)(request(app).post(`/api/v1/notificaciones/${id}/leer`));
    expect(ajena.statusCode).toBe(404);

    const leer = await con(tokenB)(request(app).post(`/api/v1/notificaciones/${id}/leer`));
    expect(leer.statusCode).toBe(200);
    await con(tokenB)(request(app).post('/api/v1/notificaciones/leer-todas'));
    const despues = await con(tokenB)(request(app).get('/api/v1/notificaciones'));
    expect(despues.body.no_leidas).toBe(0);

    const personal = await con(tokenElna)(request(app).get('/api/v1/notificaciones'));
    expect(personal.statusCode).toBe(403);
  });
});

describe('HU27 – Indicador de última actualización y alerta de stock desactualizado', () => {
  const med = () => ids['Vitamina C MK'];

  it('escenario 1: muestra la fecha de actualización y marca lo que supera 24 horas', async () => {
    await pool.query("UPDATE inventario SET actualizado_en = now() - interval '30 hours' WHERE botica_id = $1 AND medicamento_id = $2", [
      elna,
      med(),
    ]);
    const res = await con(tokenElna)(request(app).get('/api/v1/panel/inventario'));
    const p = res.body.productos.find((x) => String(x.medicamento_id) === String(med()));
    expect(p.actualizado_en).toBeTruthy();
    expect(p.desactualizado).toBe(true);
    expect(res.body.productos.every((x) => typeof x.desactualizado === 'boolean')).toBe(true);
  });

  it('escenario 2: filtra solo los productos con alerta', async () => {
    const res = await con(tokenElna)(request(app).get('/api/v1/panel/inventario').query({ filtro: 'desactualizados' }));
    expect(res.body.productos.length).toBeGreaterThan(0);
    expect(res.body.productos.every((x) => x.desactualizado)).toBe(true);
  });

  it('escenario 3: al guardar stock o precio se renueva la fecha, se retira la alerta y queda quién lo hizo', async () => {
    const res = await con(tokenElna)(request(app).patch(`/api/v1/panel/inventario/${med()}`)).send({ stock: 13 });
    expect(res.statusCode).toBe(200);
    expect(res.body.producto.desactualizado).toBe(false);
    expect(res.body.producto.actualizado_por).toBeTruthy();
    const filtrado = await con(tokenElna)(request(app).get('/api/v1/panel/inventario').query({ filtro: 'desactualizados' }));
    expect(filtrado.body.productos.map((x) => String(x.medicamento_id))).not.toContain(String(med()));
  });

  it('escenario 4: cada personal solo ve las alertas de su botica', async () => {
    await pool.query("UPDATE inventario SET actualizado_en = now() - interval '30 hours' WHERE botica_id = $1 AND medicamento_id = $2", [
      elna,
      med(),
    ]);
    const otra = await con(tokenSaludTotal)(request(app).get('/api/v1/panel/inventario').query({ filtro: 'desactualizados' }));
    expect(otra.statusCode).toBe(200);
    const deOtra = await pool.query(
      `SELECT i.medicamento_id FROM inventario i JOIN usuarios u ON u.botica_id = i.botica_id
        WHERE u.email = 'personal.saludtotal@farmiq.test'`
    );
    const permitidos = new Set(deOtra.rows.map((r) => String(r.medicamento_id)));
    expect(otra.body.productos.every((x) => permitidos.has(String(x.medicamento_id)))).toBe(true);

    const resumen = await con(tokenElna)(request(app).get('/api/v1/panel/resumen'));
    expect(resumen.statusCode).toBe(200);
  });
});

describe('R09 – Concurrencia en el bloqueo temporal de stock', () => {
  it('con reservas simultáneas nunca se separa más de lo disponible', async () => {
    const disponible = (await inventario(ids['Suero Oral MK'])).stock - (await inventario(ids['Suero Oral MK'])).stock_reservado;
    const clientes = [];
    for (let i = 0; i < 4; i++) clientes.push(await crearCliente(`conc${i}`));
    const intentos = clientes.flatMap((t) => [reservar(t, 'Suero Oral MK'), reservar(t, 'Suero Oral MK')]);
    const respuestas = await Promise.all(intentos);
    const exitosas = respuestas.filter((r) => r.statusCode === 201);
    expect(exitosas.length).toBe(Math.min(disponible, intentos.length));
    expect(respuestas.every((r) => [201, 409].includes(r.statusCode))).toBe(true);
    const inv = await inventario(ids['Suero Oral MK']);
    expect(inv.stock_reservado).toBeLessThanOrEqual(inv.stock);
  });
});
