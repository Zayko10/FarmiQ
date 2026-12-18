const pool = require('../db');
const { z } = require('zod');
const { idSchema } = require('../validators/medicamentos.validator');

// HU08: categorías que suelen comprarse juntas (complementarias)
const COMPLEMENTOS = {
  'Dolor y fiebre': ['Tos y gripe', 'Garganta', 'Vitaminas'],
  'Tos y gripe': ['Dolor y fiebre', 'Garganta', 'Vitaminas'],
  Garganta: ['Tos y gripe', 'Dolor y fiebre'],
  'Dolor muscular': ['Dolor y fiebre', 'Primeros auxilios'],
  'Primeros auxilios': ['Dolor muscular', 'Dolor y fiebre'],
  Alergias: ['Respiratorio', 'Vitaminas'],
  Respiratorio: ['Alergias', 'Tos y gripe'],
  Digestivo: ['Vitaminas'],
  Antibióticos: ['Digestivo', 'Vitaminas'],
  'Presión arterial': ['Colesterol', 'Diabetes'],
  Colesterol: ['Presión arterial', 'Diabetes'],
  Diabetes: ['Presión arterial', 'Colesterol', 'Vitaminas'],
  Vitaminas: ['Digestivo'],
};

const LIMITE = 6;

const sugerenciasSchema = z.object({
  ids: z
    .string()
    .trim()
    .regex(/^\d{1,15}(,\d{1,15}){0,19}$/, 'Envía los ids de los productos separados por comas'),
  botica_id: z
    .string()
    .regex(/^\d{1,15}$/, 'El identificador de la botica no es válido')
    .optional(),
});

const datosInvalidos = (res, error) =>
  res.status(400).json({
    error: 'Datos inválidos',
    detalles: error.issues.map((p) => ({ campo: p.path.join('.'), mensaje: p.message })),
  });

// Busca sugerencias para uno o varios productos de base (detalle o carrito).
// - Relacionado: misma categoría con otro principio activo. Complementario: categoría que se compra junto.
// - Escenario 2: solo productos activos con stock disponible en una botica activa.
// - Escenario 1: cada sugerencia trae nombre, presentación, precio y la botica (la del carrito si lo
//   vende, si no la de menor precio), para poder agregarla directamente a la reserva (escenario 3).
async function sugerir(baseIds, boticaPreferida) {
  const base = await pool.query(
    'SELECT id, categoria, lower(principio_activo) AS principio FROM medicamentos WHERE id = ANY($1::bigint[]) AND activo',
    [baseIds]
  );
  if (base.rows.length === 0) return null;

  const categorias = [...new Set(base.rows.map((m) => m.categoria).filter(Boolean))];
  const complementos = [...new Set(categorias.flatMap((c) => COMPLEMENTOS[c] || []))].filter(
    (c) => !categorias.includes(c)
  );
  const principios = base.rows.map((m) => m.principio);

  const { rows } = await pool.query(
    `WITH ofertas AS (
       SELECT DISTINCT ON (x.id)
              x.id, x.nombre, x.principio_activo, x.concentracion, x.presentacion, x.categoria,
              x.es_generico, x.requiere_receta, x.imagen_url,
              i.precio::float8 AS precio,
              (i.stock - i.stock_reservado)::int AS stock_disponible,
              b.id AS botica_id, b.nombre AS botica_nombre,
              CASE WHEN x.categoria = ANY($2::text[]) THEN 'relacionado' ELSE 'complementario' END AS tipo
         FROM medicamentos x
         JOIN inventario i ON i.medicamento_id = x.id AND (i.stock - i.stock_reservado) > 0
         JOIN boticas b ON b.id = i.botica_id AND b.activa
        WHERE x.activo
          AND NOT (x.id = ANY($1::bigint[]))
          AND NOT (lower(x.principio_activo) = ANY($4::text[]))
          AND (x.categoria = ANY($2::text[]) OR x.categoria = ANY($3::text[]))
          AND NOT x.requiere_receta
        ORDER BY x.id, (b.id = $5::bigint) DESC NULLS LAST, i.precio, b.nombre
     )
     SELECT *, precio AS precio_desde, true AS disponible
       FROM ofertas
      ORDER BY (tipo = 'relacionado') DESC, array_position($3::text[], categoria), precio, nombre
      LIMIT ${LIMITE}`,
    [baseIds, categorias, complementos, principios, boticaPreferida || null]
  );
  return rows.map((r) => ({ ...r, id: String(r.id), botica_id: String(r.botica_id) }));
}

// GET /medicamentos/:id/relacionados  (detalle de un medicamento)
async function obtenerRelacionados(req, res) {
  const id = idSchema.safeParse(req.params);
  if (!id.success) return datosInvalidos(res, id.error);

  try {
    const relacionados = await sugerir([id.data.id]);
    if (relacionados === null) return res.status(404).json({ error: 'Medicamento no encontrado' });
    return res.status(200).json({
      relacionados,
      // Escenario 4: sin sugerencias la app oculta la sección
      ...(relacionados.length === 0 ? { mensaje: 'No hay sugerencias para este producto' } : {}),
    });
  } catch (error) {
    console.error(error);
    return res.status(500).json({ error: 'Error interno del servidor' });
  }
}

// GET /medicamentos/sugerencias?ids=1,2,3&botica_id=4  (carrito de reserva)
async function obtenerSugerenciasCarrito(req, res) {
  const datos = sugerenciasSchema.safeParse(req.query);
  if (!datos.success) return datosInvalidos(res, datos.error);

  try {
    const ids = [...new Set(datos.data.ids.split(','))];
    const relacionados = (await sugerir(ids, datos.data.botica_id)) || [];
    return res.status(200).json({
      relacionados,
      ...(relacionados.length === 0 ? { mensaje: 'No hay sugerencias para tu carrito' } : {}),
    });
  } catch (error) {
    console.error(error);
    return res.status(500).json({ error: 'Error interno del servidor' });
  }
}

module.exports = { obtenerRelacionados, obtenerSugerenciasCarrito, COMPLEMENTOS };
