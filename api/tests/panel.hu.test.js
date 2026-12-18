const request = require('supertest');
const app = require('../src/app');
const pool = require('../src/db');

// HU11 (QR), HU25 (editar catálogo) y HU28 (carga masiva)
const sufijo = Date.now();
let tokenElna;
let tokenCliente;
let elna;
let loperamida;
let imodium;
const originales = {};

const con = (token) => (req) => req.set('Authorization', 'Bearer ' + token);
const panel = (req) => con(tokenElna)(req);
const inventario = async (medId) =>
  (
    await pool.query(
      'SELECT stock, stock_reservado, precio::float8 AS precio, actualizado_en FROM inventario WHERE botica_id = $1 AND medicamento_id = $2',
      [elna, medId]
    )
  ).rows[0];

beforeAll(async () => {
  tokenElna = (
    await request(app).post('/api/v1/auth/login-personal').send({ email: 'personal.elna@farmiq.test', password: 'Personal123' })
  ).body.token;
  const email = `panelhu-test-${sufijo}@correo.com`;
  await request(app)
    .post('/api/v1/auth/registro')
    .send({ nombre: 'Cliente QR', email, password: 'clave12345', acepta_terminos: true });
  tokenCliente = (await request(app).post('/api/v1/auth/login').send({ email, password: 'clave12345' })).body.token;

  elna = (await pool.query("SELECT id FROM boticas WHERE nombre = 'Botica Elna'")).rows[0].id;
  loperamida = (await pool.query("SELECT id FROM medicamentos WHERE nombre = 'Loperamida MK'")).rows[0].id;
  imodium = (await pool.query("SELECT id, imagen_url, descripcion FROM medicamentos WHERE nombre = 'Imodium'")).rows[0];
  originales.loperamida = await inventario(loperamida);
  originales.imodium = await inventario(imodium.id);
});

afterAll(async () => {
  await pool.query("DELETE FROM importaciones WHERE archivo = 'inventario_prueba.xlsx'");
  for (const [id, o] of [
    [loperamida, originales.loperamida],
    [imodium.id, originales.imodium],
  ]) {
    await pool.query(
      'UPDATE inventario SET stock = $1, stock_reservado = $2, precio = $3, actualizado_en = $4 WHERE botica_id = $5 AND medicamento_id = $6',
      [o.stock, o.stock_reservado, o.precio, o.actualizado_en, elna, id]
    );
  }
  await pool.query('UPDATE medicamentos SET imagen_url = $1, descripcion = $2 WHERE id = $3', [
    imodium.imagen_url,
    imodium.descripcion,
    imodium.id,
  ]);
  await pool.query("DELETE FROM medicamentos WHERE nombre LIKE 'TEST Importado%'");
  await pool.query("DELETE FROM usuarios WHERE email LIKE 'panelhu-test-%'");
  await pool.end();
});

describe('HU11 – Validar el QR del cliente', () => {
  let codigos;

  beforeAll(async () => {
    const pedido = await con(tokenCliente)(request(app).post('/api/v1/reservas/carrito')).send({
      items: [
        { botica_id: elna, medicamento_id: loperamida, cantidad: 1 },
        { botica_id: elna, medicamento_id: imodium.id, cantidad: 1 },
      ],
    });
    const pago = await con(tokenCliente)(request(app).post(`/api/v1/reservas/pedidos/${pedido.body.pedido.id}/pagar`)).send({
      metodo: 'yape',
      celular: '987654321',
    });
    codigos = pago.body.pedido.reservas.map((r) => r.codigo);
  });

  it('el QR (FARMIQ:código,código) muestra lo que hay que entregar sin cambiar nada', async () => {
    const res = await panel(request(app).post('/api/v1/panel/reservas/validar')).send({ qr: 'FARMIQ:' + codigos.join(',') });
    expect(res.statusCode).toBe(200);
    expect(res.body.reservas).toHaveLength(2);
    expect(res.body.por_entregar).toBe(2);
    expect(res.body.reservas.every((r) => r.estado === 'pagada')).toBe(true);
  });

  it('un QR que no es de FarmiQ se rechaza', async () => {
    const res = await panel(request(app).post('/api/v1/panel/reservas/validar')).send({ qr: 'https://otra-cosa.com' });
    expect(res.statusCode).toBe(400);
  });

  it('entrega todos los productos del QR de una vez', async () => {
    const res = await panel(request(app).post('/api/v1/panel/reservas/entregar')).send({ qr: 'FARMIQ:' + codigos.join(',') });
    expect(res.statusCode).toBe(200);
    expect(res.body.reservas).toHaveLength(2);
    expect(res.body.reservas.every((r) => r.estado === 'entregada')).toBe(true);

    const otraVez = await panel(request(app).post('/api/v1/panel/reservas/entregar')).send({ codigos });
    expect(otraVez.statusCode).toBe(409);
  });

  it('HU12: el cliente ve su reserva como entregada', async () => {
    const res = await con(tokenCliente)(request(app).get('/api/v1/reservas').query({ estado: 'entregada' }));
    expect(res.body.reservas.length).toBe(2);
    expect(res.body.reservas[0].entregada_en).not.toBeNull();
  });
});

describe('HU25 – Editar el catálogo', () => {
  it('muestra los datos completos de un producto del inventario', async () => {
    const res = await panel(request(app).get(`/api/v1/panel/medicamentos/${imodium.id}`));
    expect(res.statusCode).toBe(200);
    expect(res.body.medicamento.nombre).toBe('Imodium');
    expect(res.body.medicamento).toHaveProperty('imagen_url');
  });

  it('actualiza la imagen y la descripción; el cliente las ve en el detalle', async () => {
    const res = await panel(request(app).patch(`/api/v1/panel/medicamentos/${imodium.id}`)).send({
      imagen_url: 'https://ejemplo.com/imodium.png',
      descripcion: 'Antidiarreico de prueba',
    });
    expect(res.statusCode).toBe(200);
    const detalle = await request(app).get(`/api/v1/medicamentos/${imodium.id}`);
    expect(detalle.body.medicamento.imagen_url).toBe('https://ejemplo.com/imodium.png');
    expect(detalle.body.medicamento.descripcion).toBe('Antidiarreico de prueba');
  });

  it('rechaza una imagen que no es un enlace http(s)', async () => {
    const res = await panel(request(app).patch(`/api/v1/panel/medicamentos/${imodium.id}`)).send({ imagen_url: 'ftp://x.com/a.png' });
    expect(res.statusCode).toBe(400);
  });
});

describe('HU28 – Carga masiva desde Excel', () => {
  const filas = () => [
    { nombre: 'loperamida mk', stock: 21, precio: '2,50' },
    { medicamento_id: imodium.id, stock: '17', precio: 'S/ 9.90' },
    {
      nombre: `TEST Importado ${sufijo}`,
      principio_activo: 'Prueba',
      concentracion: '10 mg',
      presentacion: 'Tabletas x 10',
      categoria: 'Otros',
      es_generico: 'sí',
      stock: 5,
      precio: 1.2,
    },
    { nombre: 'Producto que no existe', stock: 1, precio: 1 },
    { nombre: 'Loperamida MK', stock: -3, precio: 1 },
  ];

  it('la vista previa (simular) informa lo que haría sin guardar', async () => {
    const antes = await inventario(loperamida);
    const res = await panel(request(app).post('/api/v1/panel/inventario/importar')).send({ filas: filas(), simular: true });
    expect(res.statusCode).toBe(200);
    expect(res.body.simulado).toBe(true);
    expect(res.body.actualizados).toBe(2);
    expect(res.body.creados).toBe(1);
    expect(res.body.errores.map((e) => e.fila)).toEqual([5, 6]);
    expect((await inventario(loperamida)).stock).toBe(antes.stock);
  });

  it('no permite confirmar mientras haya filas con errores (escenario 2)', async () => {
    const antes = await inventario(loperamida);
    const res = await panel(request(app).post('/api/v1/panel/inventario/importar')).send({ filas: filas() });
    expect(res.statusCode).toBe(422);
    expect(res.body.error).toMatch(/Corrígelas o descártalas/);
    expect(res.body.errores).toHaveLength(2);
    expect(res.body.errores[0].mensaje).toMatch(/no está en el catálogo/);
    expect((await inventario(loperamida)).stock).toBe(antes.stock);
  });

  it('al descartar las filas inválidas guarda las válidas y registra quién cargó (escenarios 3 y 4)', async () => {
    const validas = filas().slice(0, 3);
    const res = await panel(request(app).post('/api/v1/panel/inventario/importar')).send({
      filas: validas,
      archivo: 'inventario_prueba.xlsx',
    });
    expect(res.statusCode).toBe(200);
    expect(res.body.actualizados + res.body.sin_cambios).toBe(2);
    expect(res.body.creados).toBe(1);
    expect(res.body.errores).toHaveLength(0);
    expect(res.body.importacion.id).toBeDefined();

    const lop = await inventario(loperamida);
    expect(lop.stock).toBe(21);
    expect(lop.precio).toBeCloseTo(2.5, 2);
    expect(Date.now() - new Date(lop.actualizado_en).getTime()).toBeLessThan(60 * 1000);
    expect((await inventario(imodium.id)).precio).toBeCloseTo(9.9, 2);

    const quien = await pool.query(
      'SELECT u.email FROM inventario i JOIN usuarios u ON u.id = i.actualizado_por WHERE i.botica_id = $1 AND i.medicamento_id = $2',
      [elna, loperamida]
    );
    expect(quien.rows[0].email).toBe('personal.elna@farmiq.test');

    const historial = await panel(request(app).get('/api/v1/panel/inventario/importaciones'));
    expect(historial.statusCode).toBe(200);
    expect(historial.body.importaciones[0].archivo).toBe('inventario_prueba.xlsx');
    expect(historial.body.importaciones[0].usuario_email).toBe('personal.elna@farmiq.test');
    expect(historial.body.importaciones[0].filas).toBe(3);
  });

  it('rechaza un archivo vacío', async () => {
    const res = await panel(request(app).post('/api/v1/panel/inventario/importar')).send({ filas: [] });
    expect(res.statusCode).toBe(400);
  });

  it('un cliente no puede importar', async () => {
    const res = await con(tokenCliente)(request(app).post('/api/v1/panel/inventario/importar')).send({ filas: filas() });
    expect(res.statusCode).toBe(403);
  });
});
