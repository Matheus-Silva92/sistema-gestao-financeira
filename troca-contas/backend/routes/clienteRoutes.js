const router = require('express').Router();
const ctrl = require('../controllers/clienteController');
const limiteClientes = require('../middlewares/limiteClientesMiddleware');

router.get('/', ctrl.listar);
router.get('/:id', ctrl.buscar);
router.get('/:id/historico', ctrl.historico);
router.post('/', limiteClientes, ctrl.criar);
router.put('/:id', ctrl.atualizar);
router.delete('/:id', ctrl.remover);

module.exports = router;
