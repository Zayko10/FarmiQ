const express = require('express');
const c = require('../controllers/notificaciones.controller');
const { requireAuth, requireRol } = require('../middlewares/auth.middleware');

const router = express.Router();

// HU18: solo el cliente dueño ve sus notificaciones
router.use(requireAuth, requireRol('cliente'));

router.get('/', c.listarNotificaciones);
router.post('/leer-todas', c.marcarTodasLeidas);
router.post('/:id/leer', c.marcarLeida);

module.exports = router;
