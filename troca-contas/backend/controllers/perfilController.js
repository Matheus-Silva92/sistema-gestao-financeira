const db = require('../config/db');
const { gerarHashSenha, compararSenha, usuarioPublico } = require('../services/authService');

exports.obter = async (req, res) => {
  res.json({ usuario: usuarioPublico(req.usuario) });
};

exports.atualizar = async (req, res) => {
  const { nome, telefone, foto } = req.body;
  const atual = req.usuario;

  try {
    await db.query(
      'UPDATE usuarios SET nome = ?, telefone = ?, foto = ? WHERE id = ?',
      [nome ?? atual.nome, telefone ?? atual.telefone, foto ?? atual.foto, atual.id]
    );
    const [rows] = await db.query('SELECT * FROM usuarios WHERE id = ?', [atual.id]);
    res.json({ usuario: usuarioPublico(rows[0]) });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.alterarSenha = async (req, res) => {
  const { senha_atual, nova_senha } = req.body;
  const usuario = req.usuario;

  if (!nova_senha || nova_senha.length < 6) {
    return res.status(400).json({ erro: 'A nova senha deve ter pelo menos 6 caracteres.' });
  }

  try {
    if (usuario.senha_hash) {
      const ok = await compararSenha(senha_atual || '', usuario.senha_hash);
      if (!ok) return res.status(401).json({ erro: 'Senha atual incorreta.' });
    }

    const novoHash = await gerarHashSenha(nova_senha);
    await db.query('UPDATE usuarios SET senha_hash = ? WHERE id = ?', [novoHash, usuario.id]);
    res.json({ ok: true, mensagem: 'Senha alterada com sucesso.' });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};
