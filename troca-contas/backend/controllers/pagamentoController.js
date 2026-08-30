const db = require('../config/db');

// Simulação de pagamento: não integra nenhum gateway real.
// Ao "confirmar", o plano é liberado imediatamente com data de expiração calculada.
exports.comprarPlano = async (req, res) => {
  const { plano_id } = req.body;
  if (!plano_id) return res.status(400).json({ erro: 'Informe o plano desejado.' });

  const conn = await db.getConnection();
  try {
    const [[plano]] = await db.query('SELECT * FROM planos WHERE id = ? AND ativo = 1', [plano_id]);
    if (!plano) return res.status(404).json({ erro: 'Plano não encontrado.' });

    await conn.beginTransaction();

    // Cancela qualquer assinatura ativa anterior antes de criar a nova.
    await conn.query(
      `UPDATE assinaturas SET status = 'cancelado' WHERE usuario_id = ? AND status = 'ativo'`,
      [req.usuario.id]
    );

    const dataInicio = new Date().toISOString().slice(0, 10);
    let dataExpiracao = null;
    if (plano.duracao_dias > 0) {
      const exp = new Date();
      exp.setDate(exp.getDate() + plano.duracao_dias);
      dataExpiracao = exp.toISOString().slice(0, 10);
    }

    const [resultAssinatura] = await conn.query(
      `INSERT INTO assinaturas (usuario_id, plano_id, data_inicio, data_expiracao, status)
       VALUES (?, ?, ?, ?, 'ativo')`,
      [req.usuario.id, plano.id, dataInicio, dataExpiracao]
    );

    const [resultPagamento] = await conn.query(
      `INSERT INTO pagamentos_planos (usuario_id, plano_id, assinatura_id, valor, status, data_expiracao)
       VALUES (?, ?, ?, ?, 'aprovado', ?)`,
      [req.usuario.id, plano.id, resultAssinatura.insertId, plano.preco, dataExpiracao]
    );

    await conn.commit();

    res.status(201).json({
      ok: true,
      pagamento_id: resultPagamento.insertId,
      assinatura_id: resultAssinatura.insertId,
      plano: plano.nome,
      data_inicio: dataInicio,
      data_expiracao: dataExpiracao,
      status: 'aprovado'
    });
  } catch (err) {
    await conn.rollback();
    res.status(500).json({ erro: err.message });
  } finally {
    conn.release();
  }
};

exports.historico = async (req, res) => {
  const [rows] = await db.query(
    `SELECT pp.*, p.nome AS plano_nome, p.codigo AS plano_codigo
     FROM pagamentos_planos pp
     JOIN planos p ON p.id = pp.plano_id
     WHERE pp.usuario_id = ?
     ORDER BY pp.data_pagamento DESC`,
    [req.usuario.id]
  );
  res.json(rows);
};
