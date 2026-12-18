const express = require('express');
const {
  crearReserva,
  confirmarCarrito,
  listarReservas,
  obtenerReserva,
  obtenerPedido,
  pagarReserva,
  pagarPedido,
  cancelarReserva,
  cancelarPedido,
} = require('../controllers/reservas.controller');
const { requireAuth, requireRol } = require('../middlewares/auth.middleware');

const router = express.Router();

// Solo clientes con sesión iniciada
router.use(requireAuth, requireRol('cliente'));

router.post('/', crearReserva);
router.get('/', listarReservas);

// HU06: carrito -> un pedido con varias reservas que se pagan juntas
router.post('/carrito', confirmarCarrito);
router.get('/pedidos/:pedido', obtenerPedido);
router.post('/pedidos/:pedido/pagar', pagarPedido);
router.post('/pedidos/:pedido/cancelar', cancelarPedido);

router.get('/:id', obtenerReserva);
router.post('/:id/pagar', pagarReserva);
router.post('/:id/cancelar', cancelarReserva);

module.exports = router;
