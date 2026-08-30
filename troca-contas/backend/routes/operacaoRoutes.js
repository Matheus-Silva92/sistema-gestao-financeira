const router = require('express').Router();
const ctrl = require('../controllers/operacaoController');
const limiteOperacoes = require('../middlewares/planoMiddleware');

router.get('/', ctrl.listar);
router.get('/:id', ctrl.buscar);
router.post('/', limiteOperacoes, ctrl.criar);

// 👉 ADICIONE ISSO AQUI
router.put('/:id', ctrl.atualizar);

router.put('/:id/status', ctrl.atualizarStatus);
router.delete('/:id', ctrl.remover);

// Registrar pagamento de juros/principal direto na operação (sem estar
// preso a uma parcela específica) + histórico desses pagamentos.
router.post('/:id/pagamentos', ctrl.registrarPagamento);
router.get('/:id/pagamentos', ctrl.historicoPagamentos);

module.exports = router;