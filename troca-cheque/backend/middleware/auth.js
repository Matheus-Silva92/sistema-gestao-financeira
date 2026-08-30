const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
require('dotenv').config();
const db = require('../config/db');

// O login de todo o sistema é feito pelo Sistema Financeiro
// (troca-contas-api / fluxo.unicservicos.online, banco troca_contas2).
// Este módulo (Troca Cheque Fácil) usa o MESMO token JWT, mas tem seu
// próprio banco (`troca_cheque`) com sua própria tabela `usuarios` —
// e a tabela `clientes` tem uma FOREIGN KEY em usuario_id que aponta
// pra essa tabela local. Se o usuário nunca tiver usado este módulo
// antes, não existe linha correspondente aqui e QUALQUER INSERT
// (cadastrar cliente, cheque, etc.) quebra com
// ER_NO_REFERENCED_ROW_2 ("Cannot add or update a child row").
// Por isso, a cada requisição autenticada, garantimos que existe uma
// linha "espelho" em usuarios com o mesmo id do token — criando na
// hora se ainda não existir. Login/senha reais continuam só no
// Sistema Financeiro; aqui é só para a FK não quebrar.
async function garantirUsuarioEspelho(id, nome) {
  const [linhas] = await db.query('SELECT id FROM usuarios WHERE id = ?', [id]);
  if (linhas.length > 0) return;

  const emailPlaceholder = `usuario${id}@sync.unicservicos.online`;
  const senhaPlaceholder = await bcrypt.hash(`shadow-${id}-${Date.now()}`, 10);

  try {
    await db.query(
      'INSERT INTO usuarios (id, nome, email, senha_hash) VALUES (?, ?, ?, ?)',
      [id, nome || `Usuário ${id}`, emailPlaceholder, senhaPlaceholder]
    );
  } catch (err) {
    // Corrida entre duas requisições simultâneas do mesmo usuário novo:
    // a segunda pode tentar inserir o mesmo id já criado pela primeira.
    // Se foi isso, ignora — a linha já existe, que é o que importa.
    if (err.code !== 'ER_DUP_ENTRY') throw err;
  }
}

function autenticar(req, res, next) {
  const authHeader = req.headers['authorization'];
  const token = authHeader && authHeader.split(' ')[1];

  if (!token) {
    return res.status(401).json({ erro: 'Token de acesso não fornecido.' });
  }

  jwt.verify(token, process.env.JWT_SECRET, async (err, payload) => {
    if (err) {
      return res.status(403).json({ erro: 'Token inválido ou expirado.' });
    }
    req.usuarioId = payload.id;
    req.usuarioNome = payload.nome;

    try {
      await garantirUsuarioEspelho(payload.id, payload.nome);
      next();
    } catch (dbErr) {
      console.error('[AUTH] Erro ao sincronizar usuário espelho:', dbErr);
      res.status(500).json({ erro: 'Erro ao validar usuário.' });
    }
  });
}

module.exports = autenticar;
