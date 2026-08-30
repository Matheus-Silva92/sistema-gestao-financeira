const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

const JWT_SECRET = process.env.JWT_SECRET;
const JWT_EXPIRES_IN = process.env.JWT_EXPIRES_IN || '7d';

function gerarHashSenha(senha) {
  return bcrypt.hash(senha, 10);
}

function compararSenha(senha, hash) {
  if (!hash) return Promise.resolve(false);
  return bcrypt.compare(senha, hash);
}

function gerarToken(usuario) {
  return jwt.sign(
    { id: usuario.id, email: usuario.email, tipo: usuario.tipo, nome: usuario.nome },
    JWT_SECRET,
    { expiresIn: JWT_EXPIRES_IN }
  );
}

function verificarToken(token) {
  return jwt.verify(token, JWT_SECRET);
}

function usuarioPublico(usuario) {
  if (!usuario) return null;
  const { senha_hash, ...resto } = usuario;
  return resto;
}

module.exports = {
  gerarHashSenha,
  compararSenha,
  gerarToken,
  verificarToken,
  usuarioPublico
};
