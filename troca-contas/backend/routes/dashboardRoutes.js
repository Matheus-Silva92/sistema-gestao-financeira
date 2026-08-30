const router = require('express').Router();
const ctrl = require('../controllers/dashboardController');

router.get('/resumo', ctrl.resumo);
router.get('/grafico-receita', ctrl.graficoReceita);
router.get('/grafico-tipo', ctrl.graficoTipo);

// Novos endpoints (aditivos)
router.get('/total-clientes', ctrl.totalClientes);
router.get('/top-devedores', ctrl.topDevedores);
router.get('/top-atrasados', ctrl.topAtrasados);
router.get('/contas-vencidas', ctrl.contasVencidas);
router.get('/contas-a-vencer', ctrl.contasAVencer);
router.get('/contas-hoje', ctrl.contasHoje);

module.exports = router;
