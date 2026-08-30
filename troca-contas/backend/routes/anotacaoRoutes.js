const router = require('express').Router();
const ctrl = require('../controllers/anotacaoController');

router.get('/cliente/:clienteId', ctrl.listarPorCliente);
router.post('/', ctrl.criar);
router.delete('/:id', ctrl.remover);

module.exports = router;
