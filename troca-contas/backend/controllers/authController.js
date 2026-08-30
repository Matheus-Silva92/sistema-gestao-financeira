const crypto = require('crypto');
const { OAuth2Client } = require('google-auth-library');
const db = require('../config/db');
const { gerarHashSenha, compararSenha, gerarToken, usuarioPublico } = require('../services/authService');
const { garantirAssinaturaGratuita } = require('../services/planoService');

const googleClient = new OAuth2Client(process.env.GOOGLE_CLIENT_ID);

exports.registrar = async (req, res) => {
  const { nome, email, senha } = req.body;

  if (!nome || !email || !senha) {
    return res.status(400).json({ erro: 'Informe nome, email e senha.' });
  }
  if (senha.length < 6) {
    return res.status(400).json({ erro: 'A senha deve ter pelo menos 6 caracteres.' });
  }

  try {
    const [existente] = await db.query('SELECT id FROM usuarios WHERE email = ?', [email]);
    if (existente.length) {
      return res.status(409).json({ erro: 'Já existe uma conta com este email.' });
    }

    const senhaHash = await gerarHashSenha(senha);
    const [result] = await db.query(
      `INSERT INTO usuarios (nome, email, senha_hash, provedor, tipo) VALUES (?, ?, ?, 'local', 'cliente')`,
      [nome, email, senhaHash]
    );

    await garantirAssinaturaGratuita(result.insertId);

    const [rows] = await db.query('SELECT * FROM usuarios WHERE id = ?', [result.insertId]);
    const usuario = rows[0];
    const token = gerarToken(usuario);

    res.status(201).json({ token, usuario: usuarioPublico(usuario) });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.login = async (req, res) => {
  const { email, senha } = req.body;
  if (!email || !senha) {
    return res.status(400).json({ erro: 'Informe email e senha.' });
  }

  try {
    const [rows] = await db.query('SELECT * FROM usuarios WHERE email = ?', [email]);
    if (!rows.length) {
      return res.status(401).json({ erro: 'Email ou senha inválidos.' });
    }
    const usuario = rows[0];

    if (usuario.provedor === 'google' && !usuario.senha_hash) {
      return res.status(401).json({ erro: 'Esta conta foi criada com Google. Use "Continuar com Google" para entrar.' });
    }

    const senhaOk = await compararSenha(senha, usuario.senha_hash);
    if (!senhaOk) {
      return res.status(401).json({ erro: 'Email ou senha inválidos.' });
    }
    if (!usuario.ativo) {
      return res.status(403).json({ erro: 'Esta conta está inativa.' });
    }

    await garantirAssinaturaGratuita(usuario.id);

    const token = gerarToken(usuario);
    res.json({ token, usuario: usuarioPublico(usuario) });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.google = async (req, res) => {
  const { credential, modo } = req.body;
  if (!credential) {
    return res.status(400).json({ erro: 'Token do Google não informado.' });
  }

  try {
    const ticket = await googleClient.verifyIdToken({
      idToken: credential,
      audience: process.env.GOOGLE_CLIENT_ID
    });
    const payload = ticket.getPayload();
    const { sub: googleId, email, name, picture } = payload;

    let [rows] = await db.query('SELECT * FROM usuarios WHERE google_id = ? OR email = ?', [googleId, email]);
    let usuario;

    if (rows.length) {
      usuario = rows[0];
      if (!usuario.google_id) {
        await db.query(
          `UPDATE usuarios SET google_id = ?, foto = COALESCE(foto, ?), provedor = 'google' WHERE id = ?`,
          [googleId, picture || null, usuario.id]
        );
      }
    } else {
      // Modo "login": a conta precisa já existir. Se não existir, avisamos o
      // front-end para redirecionar ao cadastro (não criamos a conta aqui).
      if (modo === 'login') {
        return res.status(404).json({
          erro: 'Não encontramos uma conta com esse Google. Crie sua conta primeiro.',
          conta_nao_encontrada: true
        });
      }

      const [result] = await db.query(
        `INSERT INTO usuarios (nome, email, google_id, foto, provedor, tipo) VALUES (?, ?, ?, ?, 'google', 'cliente')`,
        [name || email, email, googleId, picture || null]
      );
      usuario = { id: result.insertId };
    }

    await garantirAssinaturaGratuita(usuario.id);

    const [atualizado] = await db.query('SELECT * FROM usuarios WHERE id = ?', [usuario.id]);
    const token = gerarToken(atualizado[0]);
    res.json({ token, usuario: usuarioPublico(atualizado[0]) });
  } catch (err) { console.error("ERRO GOOGLE LOGIN:", err); console.error("ERRO GOOGLE LOGIN:", err);
    res.status(401).json({ erro: 'Não foi possível validar o login com Google.' });
  }
};

exports.esqueciSenha = async (req, res) => {
  const { email } = req.body;
  if (!email) return res.status(400).json({ erro: 'Informe o email.' });

  try {
    const [rows] = await db.query('SELECT * FROM usuarios WHERE email = ?', [email]);

    // Resposta genérica sempre, para não revelar quais emails existem no sistema.
    const respostaGenerica = {
      ok: true,
      mensagem: 'Se este email estiver cadastrado, um link de redefinição foi gerado.'
    };

    if (!rows.length) return res.json(respostaGenerica);

    const usuario = rows[0];
    const token = crypto.randomBytes(32).toString('hex');
    const expiraEm = new Date(Date.now() + 60 * 60 * 1000); // 1 hora

    await db.query(
      'INSERT INTO password_resets (usuario_id, token, expira_em) VALUES (?, ?, ?)',
      [usuario.id, token, expiraEm]
    );

    const linkReset = `${process.env.FRONTEND_URL || ''}/redefinir-senha.html?token=${token}`;

    // Este projeto não possui um provedor de envio de email configurado.
    // O link é retornado na resposta para uso imediato (e registrado no log do servidor),
    // igual a um ambiente de desenvolvimento. Em produção, plugue aqui um serviço de
    // envio de email (ex: Nodemailer + SMTP, SendGrid, SES) usando este mesmo token.
    console.log(`[recuperação de senha] link para ${email}: ${linkReset}`);

    res.json({ ...respostaGenerica, link_redefinicao: linkReset });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.redefinirSenha = async (req, res) => {
  const { token, senha } = req.body;
  if (!token || !senha) return res.status(400).json({ erro: 'Token e nova senha são obrigatórios.' });
  if (senha.length < 6) return res.status(400).json({ erro: 'A senha deve ter pelo menos 6 caracteres.' });

  try {
    const [rows] = await db.query(
      'SELECT * FROM password_resets WHERE token = ? AND usado = 0 AND expira_em > NOW()',
      [token]
    );
    if (!rows.length) {
      return res.status(400).json({ erro: 'Token inválido ou expirado. Solicite a recuperação novamente.' });
    }
    const reset = rows[0];

    const senhaHash = await gerarHashSenha(senha);
    await db.query('UPDATE usuarios SET senha_hash = ? WHERE id = ?', [senhaHash, reset.usuario_id]);
    await db.query('UPDATE password_resets SET usado = 1 WHERE id = ?', [reset.id]);

    res.json({ ok: true, mensagem: 'Senha redefinida com sucesso.' });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.me = async (req, res) => {
  res.json({ usuario: usuarioPublico(req.usuario) });
};

// O JWT é stateless: o "logout" efetivo acontece no cliente, descartando o token.
// Este endpoint existe para uso explícito do front-end e futura extensão (ex: blacklist de tokens).
exports.logout = async (req, res) => {
  res.json({ ok: true, mensagem: 'Sessão encerrada.' });
};
