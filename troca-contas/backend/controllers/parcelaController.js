const db = require('../config/db');
const calc = require('../services/calculoService');

async function atualizarStatusAtrasados(usuarioId) {
  await db.query(
    `UPDATE parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     SET p.status = 'atrasado'
     WHERE p.status = 'pendente' AND p.data_vencimento < CURDATE() AND c.usuario_id = ?`,
    [usuarioId]
  );
}

exports.listar = async (req, res) => {
  await atualizarStatusAtrasados(req.usuario.id);
  const [rows] = await db.query(
    `SELECT p.*, o.tipo, o.multa, o.cliente_id, c.nome AS cliente_nome
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?
     ORDER BY p.data_vencimento`,
    [req.usuario.id]
  );
  const comCalculo = rows.map(p => {
    const calculo = calc.calcularValorAtualizado(p, p.multa);
    return { ...p, ...calculo };
  });
  res.json(comCalculo);
};

exports.atrasadas = async (req, res) => {
  await atualizarStatusAtrasados(req.usuario.id);
  const [rows] = await db.query(
    `SELECT p.*, o.multa, c.nome AS cliente_nome FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.status = 'atrasado' AND c.usuario_id = ? ORDER BY p.data_vencimento`,
    [req.usuario.id]
  );
  const comCalculo = rows.map(p => ({ ...p, ...calc.calcularValorAtualizado(p, p.multa) }));
  res.json(comCalculo);
};

exports.hoje = async (req, res) => {
  const [rows] = await db.query(
    `SELECT p.*, c.nome AS cliente_nome FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento = CURDATE() AND p.status != 'pago' AND c.usuario_id = ?`,
    [req.usuario.id]
  );
  res.json(rows);
};

exports.proximos7 = async (req, res) => {
  const [rows] = await db.query(
    `SELECT p.*, c.nome AS cliente_nome FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 7 DAY)
     AND p.status != 'pago' AND c.usuario_id = ? ORDER BY p.data_vencimento`,
    [req.usuario.id]
  );
  res.json(rows);
};

exports.pagar = async (req, res) => {
  // valor_principal_extra: só usado na modalidade "somente juros" — é
  // quanto, ALÉM do juro da cobrança, o cliente também está abatendo do
  // valor principal nesse mesmo pagamento (pagamento "misto" numa única
  // ação de dar baixa).
  const { valor_pago, forma_pagamento = 'dinheiro', observacao, valor_principal_extra } = req.body;
  const parcelaId = req.params.id;
  const principalExtra = Number(valor_principal_extra) || 0;

  const [rows] = await db.query(
    `SELECT p.*, o.modalidade, o.valor AS operacao_valor, o.principal_pago, o.intervalo_dias
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.id = ? AND c.usuario_id = ?`,
    [parcelaId, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Parcela não encontrada' });
  const parcela = rows[0];

  if (principalExtra < 0) {
    return res.status(400).json({ erro: 'O valor de abatimento do principal não pode ser negativo.' });
  }
  const principalAbertoAtual = Number(parcela.operacao_valor) - Number(parcela.principal_pago);
  if (principalExtra > principalAbertoAtual + 0.01) {
    return res.status(400).json({
      erro: `O valor de principal informado (${principalExtra.toFixed(2)}) é maior que o principal ainda em aberto (${principalAbertoAtual.toFixed(2)}).`
    });
  }

  const hoje = new Date().toISOString().slice(0, 10);
  const conn = await db.getConnection();
  try {
    await conn.beginTransaction();
    await conn.query(
      'UPDATE parcelas SET status = ?, data_pagamento = ?, valor_pago = ? WHERE id = ?',
      ['pago', hoje, valor_pago, parcelaId]
    );
    // A parcela já sabe, desde que foi criada, quanto dela é principal e
    // quanto é juro (`valor_principal`/`valor_juros` — ver calculoService).
    // Pagar a parcela inteira soma esse tanto no total já pago da operação,
    // + o abatimento extra de principal, quando informado (só faz sentido
    // na modalidade "somente juros" — em 'parcelado' vem sempre 0).
    const totalPago = Number((Number(valor_pago) + principalExtra).toFixed(2));
    const [result] = await conn.query(
      `INSERT INTO pagamentos (parcela_id, operacao_id, valor_pago, valor_juros, valor_principal, data_pagamento, forma_pagamento, observacao)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [parcelaId, parcela.operacao_id, totalPago, parcela.valor_juros, Number(parcela.valor_principal) + principalExtra, hoje, forma_pagamento, observacao || null]
    );
    await conn.query(
      'UPDATE operacoes SET principal_pago = principal_pago + ?, juros_recebidos = juros_recebidos + ? WHERE id = ?',
      [Number(parcela.valor_principal) + principalExtra, parcela.valor_juros, parcela.operacao_id]
    );

    if (parcela.modalidade === 'somente_juros') {
      // "Somente juros": nunca deixa uma lista de parcelas futuras parada —
      // gera a PRÓXIMA cobrança só agora, já com o juro recalculado sobre o
      // principal que sobrou depois desse pagamento (é o que faz o valor
      // cair quando o cliente abate parte da dívida).
      const novoPrincipalAberto = Number(
        (Number(parcela.operacao_valor) - Number(parcela.principal_pago) - principalExtra).toFixed(2)
      );
      if (novoPrincipalAberto <= 0.01) {
        await conn.query("UPDATE operacoes SET status = 'quitado' WHERE id = ?", [parcela.operacao_id]);
      } else {
        const [[operacaoRow]] = await conn.query('SELECT juros FROM operacoes WHERE id = ?', [parcela.operacao_id]);
        const proximaData = calc.proximaDataCobranca(parcela.data_vencimento, parcela.intervalo_dias);
        const novoJuros = calc.calcularJurosPeriodico(novoPrincipalAberto, operacaoRow.juros);
        await conn.query(
          `INSERT INTO parcelas (operacao_id, numero, valor, valor_principal, valor_juros, data_vencimento, status)
           VALUES (?, ?, ?, 0, ?, ?, 'pendente')`,
          [parcela.operacao_id, Number(parcela.numero) + 1, novoJuros, novoJuros, proximaData]
        );
      }
    } else {
      const [restantes] = await conn.query(
        `SELECT COUNT(*) AS pendentes FROM parcelas
         WHERE operacao_id = ? AND status != 'pago'`,
        [parcela.operacao_id]
      );
      if (restantes[0].pendentes === 0) {
        await conn.query(`UPDATE operacoes SET status = 'quitado' WHERE id = ?`, [parcela.operacao_id]);
      }
    }

    await conn.commit();
    res.json({ ok: true, pagamento_id: result.insertId });
  } catch (err) {
    await conn.rollback();
    res.status(500).json({ erro: err.message });
  } finally {
    conn.release();
  }
};
