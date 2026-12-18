const { z } = require('zod');

const textoOpcional = (max) =>
  z.string().trim().max(max, `No puede superar ${max} caracteres`).optional().or(z.literal(''));

const stock = z.coerce
  .number({ error: 'El stock debe ser un número' })
  .int('El stock debe ser un número entero')
  .min(0, 'El stock no puede ser negativo')
  .max(100000, 'El stock es demasiado alto');

const precio = z.coerce
  .number({ error: 'El precio debe ser un número' })
  .min(0, 'El precio no puede ser negativo')
  .max(9999.99, 'El precio es demasiado alto');

const idNumerico = (mensaje) => z.string().regex(/^\d{1,15}$/, mensaje);

const filtroInventarioSchema = z.object({
  q: z.string().trim().max(100).optional(),
  filtro: z.enum(['todos', 'sin_stock', 'bajo', 'desactualizados']).default('todos'),
});

const idMedicamentoSchema = z.object({ id: idNumerico('El identificador del medicamento no es válido') });

const actualizarInventarioSchema = z
  .object({ stock: stock.optional(), precio: precio.optional() })
  .refine((d) => d.stock !== undefined || d.precio !== undefined, 'Envía el stock, el precio o ambos');

const agregarInventarioSchema = z.object({
  medicamento_id: z.coerce.number({ error: 'El medicamento no es válido' }).int().positive(),
  stock,
  precio,
});

const fichaCampos = {
  dosis_referencial: textoOpcional(500),
  descripcion: textoOpcional(500),
  indicaciones: textoOpcional(600),
  contraindicaciones: textoOpcional(600),
  efectos_adversos: textoOpcional(600),
  conservacion: textoOpcional(300),
  laboratorio: textoOpcional(100),
  prospecto_url: z.string().trim().url('El enlace del prospecto no es válido').max(500).optional().or(z.literal('')),
};

const nuevoMedicamentoSchema = z.object({
  nombre: z.string().trim().min(2, 'El nombre es obligatorio').max(120),
  principio_activo: z.string().trim().min(2, 'El principio activo es obligatorio').max(150),
  concentracion: z.string().trim().min(1, 'La concentración es obligatoria').max(60),
  presentacion: z.string().trim().min(2, 'La presentación es obligatoria').max(80),
  categoria: z.string().trim().min(2, 'La categoría es obligatoria').max(60),
  es_generico: z.boolean().default(false),
  requiere_receta: z.boolean().default(false),
  ...fichaCampos,
  stock,
  precio,
});

const imagenUrl = z
  .string()
  .trim()
  .url('El enlace de la imagen no es válido')
  .max(500)
  .refine((u) => /^https?:\/\//i.test(u), 'La imagen debe ser un enlace http o https')
  .optional()
  .or(z.literal(''));

// HU25: el personal edita los datos del catálogo (nombre, principio activo, presentación, genérico,
// imagen y ficha técnica). Todos los campos son opcionales; se cambia solo lo que se envía.
const fichaSchema = z
  .object({
    nombre: z.string().trim().min(2, 'El nombre es obligatorio').max(120).optional(),
    principio_activo: z.string().trim().min(2, 'El principio activo es obligatorio').max(150).optional(),
    concentracion: z.string().trim().min(1, 'La concentración es obligatoria').max(60).optional(),
    presentacion: z.string().trim().min(2, 'La presentación es obligatoria').max(80).optional(),
    categoria: z.string().trim().min(2, 'La categoría es obligatoria').max(60).optional(),
    es_generico: z.boolean().optional(),
    requiere_receta: z.boolean().optional(),
    imagen_url: imagenUrl,
    ...fichaCampos,
  })
  .refine((d) => Object.keys(d).length > 0, 'Envía al menos un campo para actualizar');

// HU28: carga masiva desde Excel. La app lee el archivo y envía las filas ya convertidas.
const textoCelda = (max) =>
  z.preprocess((v) => (v === null || v === undefined ? undefined : String(v).trim()), z.string().max(max).optional());

const booleanoCelda = z.preprocess((v) => {
  if (v === null || v === undefined || v === '') return undefined;
  if (typeof v === 'boolean') return v;
  return ['si', 'sí', 'true', '1', 'x', 'yes'].includes(String(v).trim().toLowerCase());
}, z.boolean().optional());

const filaImportacion = z.object({
  medicamento_id: z.preprocess(
    (v) => (v === null || v === undefined || v === '' ? undefined : v),
    z.coerce.number().int().positive().optional()
  ),
  nombre: textoCelda(120),
  principio_activo: textoCelda(150),
  concentracion: textoCelda(60),
  presentacion: textoCelda(80),
  categoria: textoCelda(60),
  es_generico: booleanoCelda,
  requiere_receta: booleanoCelda,
  stock: z.preprocess((v) => (typeof v === 'string' ? v.trim() : v), stock),
  precio: z.preprocess((v) => (typeof v === 'string' ? v.trim().replace(',', '.').replace(/^s\/\s*/i, '') : v), precio),
});

const importarSchema = z.object({
  filas: z.array(z.any()).min(1, 'El archivo no tiene filas con datos').max(1000, 'Carga como máximo 1000 filas a la vez'),
  simular: z.boolean().default(false),
  archivo: z.string().trim().max(200).optional(),
});

const catalogoSchema = z.object({ q: z.string().trim().min(2, 'Escribe al menos 2 caracteres').max(100) });

const estadoReservasSchema = z.object({
  estado: z.enum(['activas', 'pendiente_pago', 'pagada', 'entregada', 'todas']).default('activas'),
});


module.exports = {
  filtroInventarioSchema,
  idMedicamentoSchema,
  actualizarInventarioSchema,
  agregarInventarioSchema,
  nuevoMedicamentoSchema,
  fichaSchema,
  catalogoSchema,
  estadoReservasSchema,
  filaImportacion,
  importarSchema,
};
