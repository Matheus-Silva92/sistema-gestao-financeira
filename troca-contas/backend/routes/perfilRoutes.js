const router = require('express').Router();
const ctrl = require('../controllers/perfilController');

router.get('/', ctrl.obter);
router.put('/', ctrl.atualizar);
router.put('/senha', ctrl.alterarSenha);

module.exports = router;
