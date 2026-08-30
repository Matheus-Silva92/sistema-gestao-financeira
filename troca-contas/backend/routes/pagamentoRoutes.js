const router = require('express').Router();
const ctrl = require('../controllers/pagamentoController');

router.post('/comprar', ctrl.comprarPlano);
router.get('/historico', ctrl.historico);

module.exports = router;
