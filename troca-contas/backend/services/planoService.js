const db = require('../config/db');

// Retorna a assinatura ativa (ou mais recente) do usuário, já com dados do plano.
// Se a data de expiração já passou, marca automaticamente como 'expirado'.
async function obterAssinaturaAtual(usuarioId) {
  const [rows] = await db.query(
    `SELECT a.*, p.codigo AS plano_codigo, p.nome AS plano_nome, p.preco AS plano_preco,
            p.duracao_dias AS plano_duracao_dias, p.limite_operacoes AS plano_limite_operacoes,
            p.limite_clientes AS plano_limite_clientes
     FROM assinaturas a
     JOIN planos p ON p.id = a.plano_id
     WHERE a.usuario_id = ?
     ORDER BY a.id DESC
     LIMIT 1`,
    [usuarioId]
  );

  if (!rows.length) return null;
  const assinatura = rows[0];

  if (
    assinatura.status === 'ativo' &&
    assinatura.data_expiracao &&
    new Date(assinatura.data_expiracao) < new Date(new Date().toDateString())
  ) {
    await db.query(`UPDATE assinaturas SET status = 'expirado' WHERE id = ?`, [assinatura.id]);
    assinatura.status = 'expirado';
  }

  return assinatura;
}

// Garante que todo usuário tenha uma assinatura. Se não tiver nenhuma, cria o plano gratuito.
async function garantirAssinaturaGratuita(usuarioId) {
  const atual = await obterAssinaturaAtual(usuarioId);
  if (atual) return atual;

  const [[planoGratuito]] = await db.query(`SELECT * FROM planos WHERE codigo = 'gratuito' LIMIT 1`);
  await db.query(
    `INSERT INTO assinaturas (usuario_id, plano_id, data_inicio, data_expiracao, status)
     VALUES (?, ?, CURDATE(), NULL, 'ativo')`,
    [usuarioId, planoGratuito.id]
  );
  return obterAssinaturaAtual(usuarioId);
}

// Verifica se o usuário pode criar mais uma operação, considerando o limite do plano.
// Plano vencido: só bloqueia novos cadastros, nunca a consulta dos dados existentes.
async function podeCriarOperacao(usuarioId) {
  const assinatura = await garantirAssinaturaGratuita(usuarioId);

  const planoAtivo = assinatura.status === 'ativo';
  const limite = assinatura.plano_limite_operacoes;

  if (!planoAtivo) {
    return { permitido: false, motivo: 'plano_vencido', assinatura };
  }

  if (limite === null || limite === undefined) {
    return { permitido: true, assinatura };
  }

  const [[{ total }]] = await db.query(
    `SELECT COUNT(*) AS total FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?`,
    [usuarioId]
  );

  if (total >= limite) {
    return { permitido: false, motivo: 'limite_plano_gratuito', assinatura, total, limite };
  }

  return { permitido: true, assinatura, total, limite };
}

// Verifica se o usuário pode cadastrar mais um cliente, considerando o limite do plano.
async function podeCriarCliente(usuarioId) {
  const assinatura = await garantirAssinaturaGratuita(usuarioId);

  const planoAtivo = assinatura.status === 'ativo';
  const limite = assinatura.plano_limite_clientes;

  if (!planoAtivo) {
    return { permitido: false, motivo: 'plano_vencido', assinatura };
  }

  if (limite === null || limite === undefined) {
    return { permitido: true, assinatura };
  }

  const [[{ total }]] = await db.query(
    `SELECT COUNT(*) AS total FROM clientes WHERE usuario_id = ?`,
    [usuarioId]
  );

  if (total >= limite) {
    return { permitido: false, motivo: 'limite_plano_gratuito', assinatura, total, limite };
  }

  return { permitido: true, assinatura, total, limite };
}

module.exports = {
  obterAssinaturaAtual,
  garantirAssinaturaGratuita,
  podeCriarOperacao,
  podeCriarCliente
};
