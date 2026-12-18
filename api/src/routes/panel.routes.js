const express = require('express');
const c = require('../controllers/panel.controller');
const { requireAuth, requireRol } = require('../middlewares/auth.middleware');
const { cargarBotica } = require('../middlewares/personal.middleware');

const router = express.Router();

// Solo personal de botica: cada quien ve y modifica únicamente su botica
router.use(requireAuth, requireRol('personal'), cargarBotica);

router.get('/resumen', c.resumen);

router.get('/inventario', c.listarInventario);
router.post('/inventario', c.agregarAlInventario);
router.patch('/inventario/:id', c.actualizarInventario);
// HU28: carga masiva desde Excel (simular=true devuelve una vista previa sin guardar)
router.post('/inventario/importar', c.importarInventario);
router.get('/inventario/importaciones', c.listarImportaciones);

router.get('/catalogo', c.buscarCatalogo);
router.post('/medicamentos', c.crearMedicamento);
// HU25: ver y editar un producto (datos, imagen y ficha técnica)
router.get('/medicamentos/:id', c.obtenerMedicamento);
router.patch('/medicamentos/:id', c.actualizarFicha);
router.patch('/medicamentos/:id/ficha', c.actualizarFicha);

router.get('/reservas', c.listarReservas);
// HU11: validar el QR o código del cliente y registrar la entrega
router.post('/reservas/validar', c.validarEntrega);
router.post('/reservas/entregar', c.entregarReserva);

module.exports = router;
