const router = require('express').Router();
const ctrl = require('../controllers/relatorioController');

router.get('/cliente/:id', ctrl.porCliente);
router.get('/periodo', ctrl.porPeriodo);
router.get('/lucro', ctrl.lucro);
router.get('/inadimplencia', ctrl.inadimplencia);
router.get('/exportar/json', ctrl.exportarJson);
router.get('/recibo/:id', ctrl.recibo);

module.exports = router;
