const { verificarToken } = require('../services/authService');
const db = require('../config/db');

module.exports = async function authMiddleware(req, res, next) {
  const header = req.headers.authorization || '';
  const [, token] = header.split(' ');

  if (!token) {
    return res.status(401).json({ erro: 'Não autenticado. Faça login novamente.' });
  }

  try {
    const payload = verificarToken(token);
    const [rows] = await db.query('SELECT * FROM usuarios WHERE id = ? AND ativo = 1', [payload.id]);
    if (!rows.length) {
      return res.status(401).json({ erro: 'Usuário não encontrado ou inativo.' });
    }
    req.usuario = rows[0];
    next();
  } catch (err) {
    return res.status(401).json({ erro: 'Sessão inválida ou expirada. Faça login novamente.' });
  }
};
