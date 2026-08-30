const router = require('express').Router();
const ctrl = require('../controllers/planoController');

router.get('/', ctrl.listar);
router.get('/minha-assinatura', ctrl.minhaAssinatura);

module.exports = router;
