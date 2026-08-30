const router = require('express').Router();
const ctrl = require('../controllers/parcelaController');

router.get('/', ctrl.listar);
router.get('/atrasadas', ctrl.atrasadas);
router.get('/hoje', ctrl.hoje);
router.get('/proximos7', ctrl.proximos7);
router.put('/:id/pagar', ctrl.pagar);

module.exports = router;
