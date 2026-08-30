const router = require('express').Router();
const ctrl = require('../controllers/authController');
const auth = require('../middlewares/authMiddleware');

router.post('/registrar', ctrl.registrar);
router.post('/login', ctrl.login);
router.post('/google', ctrl.google);
router.post('/esqueci-senha', ctrl.esqueciSenha);
router.post('/redefinir-senha', ctrl.redefinirSenha);
router.get('/me', auth, ctrl.me);
router.post('/logout', auth, ctrl.logout);

module.exports = router;
