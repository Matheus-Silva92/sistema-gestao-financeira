const db = require('../config/db');
const calc = require('../services/calculoService');

exports.resumo = async (req, res) => {
  const uid = req.usuario.id;

  const [[aReceber]] = await db.query(
    `SELECT COALESCE(SUM(p.valor),0) AS total FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.status != 'pago' AND c.usuario_id = ?`,
    [uid]
  );
  const [[recebidoMes]] = await db.query(
    // LEFT JOIN em parcelas + COALESCE: inclui também pagamentos lançados
    // direto na operação (juros periódicos avulsos / abatimento de principal
    // sem parcela associada) — um INNER JOIN aqui excluía esses pagamentos.
    `SELECT COALESCE(SUM(pg.valor_pago),0) AS total FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE MONTH(pg.data_pagamento) = MONTH(CURDATE()) AND YEAR(pg.data_pagamento) = YEAR(CURDATE())
       AND c.usuario_id = ?`,
    [uid]
  );
  const [[atraso]] = await db.query(
    `SELECT COALESCE(SUM(p.valor),0) AS total FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE (p.status = 'atrasado' OR (p.status = 'pendente' AND p.data_vencimento < CURDATE()))
       AND c.usuario_id = ?`,
    [uid]
  );
  const [[vencendoHoje]] = await db.query(
    `SELECT COALESCE(SUM(p.valor),0) AS total, COUNT(*) AS qtd FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento = CURDATE() AND p.status != 'pago' AND c.usuario_id = ?`,
    [uid]
  );
  const [[proximos7]] = await db.query(
    `SELECT COALESCE(SUM(p.valor),0) AS total, COUNT(*) AS qtd FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 7 DAY) AND p.status != 'pago'
       AND c.usuario_id = ?`,
    [uid]
  );
  const [[totalEmprestado]] = await db.query(
    `SELECT COALESCE(SUM(o.valor),0) AS total FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE o.tipo = 'emprestimo' AND c.usuario_id = ?`,
    [uid]
  );
  const [[totalVendido]] = await db.query(
    `SELECT COALESCE(SUM(o.valor),0) AS total FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE o.tipo = 'venda_parcelada' AND c.usuario_id = ?`,
    [uid]
  );
  const [[principalPagoMes]] = await db.query(
    // Antes usava a aproximação `valor/numero_parcelas` (assumia toda parcela
    // com o mesmo pedaço de principal). Agora usamos o valor real de principal
    // de cada pagamento (`pg.valor_principal`), que já vem corretamente
    // preenchido tanto para pagamento de parcela quanto para pagamento avulso.
    `SELECT COALESCE(SUM(pg.valor_principal),0) AS total
     FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE MONTH(pg.data_pagamento) = MONTH(CURDATE()) AND YEAR(pg.data_pagamento) = YEAR(CURDATE())
       AND c.usuario_id = ?`,
    [uid]
  );
  const lucroMensal = Number(recebidoMes.total) - Number(principalPagoMes.total);

  const [[totalParcelas]] = await db.query(
    `SELECT COUNT(*) AS total FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?`,
    [uid]
  );
  const [[parcelasAtrasadas]] = await db.query(
    `SELECT COUNT(*) AS total FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE (p.status = 'atrasado' OR (p.status='pendente' AND p.data_vencimento < CURDATE()))
       AND c.usuario_id = ?`,
    [uid]
  );
  const inadimplencia = totalParcelas.total > 0
    ? Number(((parcelasAtrasadas.total / totalParcelas.total) * 100).toFixed(2))
    : 0;

  res.json({
    total_a_receber: Number(aReceber.total),
    recebido_mes: Number(recebidoMes.total),
    em_atraso: Number(atraso.total),
    vencendo_hoje: { total: Number(vencendoHoje.total), quantidade: vencendoHoje.qtd },
    proximos_7_dias: { total: Number(proximos7.total), quantidade: proximos7.qtd },
    lucro_mensal: Number(lucroMensal.toFixed(2)),
    inadimplencia_percentual: inadimplencia,
    total_emprestado: Number(totalEmprestado.total),
    total_vendido: Number(totalVendido.total)
  });
};

exports.graficoReceita = async (req, res) => {
  const [rows] = await db.query(
    `SELECT DATE_FORMAT(pg.data_pagamento, '%Y-%m') AS mes, SUM(pg.valor_pago) AS total
     FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE pg.data_pagamento >= DATE_SUB(CURDATE(), INTERVAL 6 MONTH) AND c.usuario_id = ?
     GROUP BY mes ORDER BY mes`,
    [req.usuario.id]
  );
  res.json(rows);
};

exports.graficoTipo = async (req, res) => {
  const [rows] = await db.query(
    `SELECT o.tipo, COUNT(*) AS quantidade, SUM(o.valor) AS total FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?
     GROUP BY o.tipo`,
    [req.usuario.id]
  );
  res.json(rows);
};

// ---------- NOVOS ENDPOINTS (aditivos — não alteram os existentes) ----------

// Quantidade total de clientes cadastrados
exports.totalClientes = async (req, res) => {
  const [[r]] = await db.query('SELECT COUNT(*) AS total FROM clientes WHERE usuario_id = ?', [req.usuario.id]);
  res.json({ total: r.total });
};

// Top clientes por valor de dívida (parcelas ainda não pagas)
exports.topDevedores = async (req, res) => {
  const limite = Number(req.query.limite) || 5;
  const [rows] = await db.query(
    `SELECT c.id AS cliente_id, c.nome, c.telefone,
       COALESCE(SUM(p.valor),0) AS valor_devido,
       COUNT(p.id) AS parcelas_pendentes,
       COUNT(DISTINCT o.id) AS total_operacoes
     FROM clientes c
     JOIN operacoes o ON o.cliente_id = c.id
     JOIN parcelas p ON p.operacao_id = o.id AND p.status != 'pago'
     WHERE c.usuario_id = ?
     GROUP BY c.id, c.nome, c.telefone
     HAVING valor_devido > 0
     ORDER BY valor_devido DESC
     LIMIT ?`,
    [req.usuario.id, limite]
  );
  res.json(rows);
};

// Top clientes com parcelas atrasadas (valor + operação + juros de mora)
exports.topAtrasados = async (req, res) => {
  const limite = Number(req.query.limite) || 5;
  await db.query(
    `UPDATE parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     SET p.status = 'atrasado'
     WHERE p.status = 'pendente' AND p.data_vencimento < CURDATE() AND c.usuario_id = ?`,
    [req.usuario.id]
  );
  const [parcelas] = await db.query(
    `SELECT p.*, o.id AS operacao_id, o.tipo, o.descricao, o.multa,
       c.id AS cliente_id, c.nome, c.telefone
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.status = 'atrasado' AND c.usuario_id = ?`,
    [req.usuario.id]
  );

  const grupos = {};
  parcelas.forEach(p => {
    const { mora } = calc.calcularValorAtualizado(p, p.multa);
    const chave = `${p.cliente_id}-${p.operacao_id}`;
    if (!grupos[chave]) {
      grupos[chave] = {
        cliente_id: p.cliente_id, nome: p.nome, telefone: p.telefone,
        operacao_id: p.operacao_id, tipo: p.tipo, descricao: p.descricao,
        parcelas_atrasadas: 0, valor_atrasado: 0, juros_atraso: 0
      };
    }
    grupos[chave].parcelas_atrasadas += 1;
    grupos[chave].valor_atrasado += Number(p.valor);
    grupos[chave].juros_atraso += mora;
  });

  const linhas = Object.values(grupos)
    .map(g => ({
      ...g,
      valor_atrasado: Number(g.valor_atrasado.toFixed(2)),
      juros_atraso: Number(g.juros_atraso.toFixed(2)),
      valor_total_atualizado: Number((g.valor_atrasado + g.juros_atraso).toFixed(2))
    }))
    .sort((a, b) => b.valor_total_atualizado - a.valor_total_atualizado)
    .slice(0, limite);

  res.json(linhas);
};

// Contas vencidas (parcelas em atraso) com juros de mora e dados para WhatsApp
exports.contasVencidas = async (req, res) => {
  await db.query(
    `UPDATE parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     SET p.status = 'atrasado'
     WHERE p.status = 'pendente' AND p.data_vencimento < CURDATE() AND c.usuario_id = ?`,
    [req.usuario.id]
  );
  const [rows] = await db.query(
    `SELECT p.*, o.id AS operacao_id, o.tipo, o.multa,
       c.id AS cliente_id, c.nome AS cliente_nome, c.telefone
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.status = 'atrasado' AND c.usuario_id = ?
     ORDER BY p.data_vencimento`,
    [req.usuario.id]
  );
  const comCalculo = rows.map(p => {
    const { valorAtualizado, mora, multa, diasAtraso } = calc.calcularValorAtualizado(p, p.multa);
    return { ...p, valor_atualizado: valorAtualizado, juros_atraso: mora, multa_atraso: multa, dias_atraso: diasAtraso };
  });
  res.json(comCalculo);
};

// Contas vencendo hoje — usado como lembrete diário no dashboard
exports.contasHoje = async (req, res) => {
  const [rows] = await db.query(
    `SELECT p.id AS parcela_id, p.numero, p.valor, p.data_vencimento,
       o.id AS operacao_id, o.tipo,
       c.id AS cliente_id, c.nome AS cliente_nome, c.telefone
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento = CURDATE() AND p.status != 'pago' AND c.usuario_id = ?
     ORDER BY c.nome`,
    [req.usuario.id]
  );
  res.json(rows);
};

// Contas a vencer nos próximos 7 dias, com dados para cobrança via WhatsApp
exports.contasAVencer = async (req, res) => {
  const [rows] = await db.query(
    `SELECT p.id AS parcela_id, p.numero, p.valor, p.data_vencimento,
       o.id AS operacao_id, o.tipo,
       c.id AS cliente_id, c.nome AS cliente_nome, c.telefone
     FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE p.data_vencimento BETWEEN CURDATE() AND DATE_ADD(CURDATE(), INTERVAL 7 DAY)
       AND p.status != 'pago' AND c.usuario_id = ?
     ORDER BY p.data_vencimento`,
    [req.usuario.id]
  );
  res.json(rows);
};
