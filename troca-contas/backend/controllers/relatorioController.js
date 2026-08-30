const db = require('../config/db');

exports.porCliente = async (req, res) => {
  const clienteId = req.params.id;
  const [cliente] = await db.query('SELECT * FROM clientes WHERE id = ? AND usuario_id = ?', [clienteId, req.usuario.id]);
  if (!cliente.length) return res.status(404).json({ erro: 'Cliente não encontrado' });
  const [operacoes] = await db.query('SELECT * FROM operacoes WHERE cliente_id = ?', [clienteId]);
  const [pagamentos] = await db.query(
    // LEFT JOIN em parcelas + COALESCE: pagamentos "de parcela" (fluxo antigo,
    // sempre têm parcela_id) e pagamentos lançados direto na operação (novo
    // fluxo de juros/principal avulso, só têm operacao_id) aparecem os dois
    // no relatório — antes, um INNER JOIN aqui escondia os pagamentos novos.
    `SELECT pg.* FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     WHERE o.cliente_id = ? ORDER BY pg.data_pagamento DESC`,
    [clienteId]
  );
  res.json({ cliente: cliente[0], operacoes, pagamentos });
};

exports.porPeriodo = async (req, res) => {
  const { inicio, fim } = req.query;
  if (!inicio || !fim) return res.status(400).json({ erro: 'Informe início e fim' });
  const [operacoes] = await db.query(
    `SELECT o.* FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE o.data_inicial BETWEEN ? AND ? AND c.usuario_id = ?`,
    [inicio, fim, req.usuario.id]
  );
  const [pagamentos] = await db.query(
    `SELECT pg.* FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE pg.data_pagamento BETWEEN ? AND ? AND c.usuario_id = ?`,
    [inicio, fim, req.usuario.id]
  );
  res.json({ operacoes, pagamentos });
};

exports.lucro = async (req, res) => {
  const [rows] = await db.query(
    // Lucro = juros já recebidos + juros ainda "presos" em parcelas fixas
    // (parcelado) que ainda não venceram. Antes usava só (valor_total - valor),
    // o que ficava incorreto/zerado para operações "somente juros" (onde
    // valor_total = principal, sem juros embutido num total fixo).
    `SELECT o.id, o.tipo, o.modalidade, o.valor, o.valor_total, o.juros_recebidos,
       CASE WHEN o.modalidade = 'parcelado'
            THEN (o.valor_total - o.valor)
            ELSE o.juros_recebidos
       END AS lucro
     FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?
     ORDER BY o.data_inicial DESC`,
    [req.usuario.id]
  );
  const totalLucro = rows.reduce((acc, r) => acc + Number(r.lucro), 0);
  res.json({ operacoes: rows, lucro_total: Number(totalLucro.toFixed(2)) });
};

exports.inadimplencia = async (req, res) => {
  const [rows] = await db.query(
    `SELECT c.id, c.nome,
       SUM(CASE WHEN p.status = 'atrasado' THEN 1 ELSE 0 END) AS parcelas_atrasadas,
       SUM(CASE WHEN p.status = 'atrasado' THEN p.valor ELSE 0 END) AS valor_atrasado
     FROM clientes c
     JOIN operacoes o ON o.cliente_id = c.id
     JOIN parcelas p ON p.operacao_id = o.id
     WHERE c.usuario_id = ?
     GROUP BY c.id, c.nome
     HAVING parcelas_atrasadas > 0`,
    [req.usuario.id]
  );
  res.json(rows);
};

exports.exportarJson = async (req, res) => {
  const uid = req.usuario.id;
  const [clientes] = await db.query('SELECT * FROM clientes WHERE usuario_id = ?', [uid]);
  const [operacoes] = await db.query(
    `SELECT o.* FROM operacoes o JOIN clientes c ON c.id = o.cliente_id WHERE c.usuario_id = ?`, [uid]
  );
  const [parcelas] = await db.query(
    `SELECT p.* FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?`,
    [uid]
  );
  const [pagamentos] = await db.query(
    `SELECT pg.* FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?`,
    [uid]
  );
  res.setHeader('Content-Disposition', 'attachment; filename=backup_troca_contas.json');
  res.json({ clientes, operacoes, parcelas, pagamentos, exportado_em: new Date() });
};

exports.recibo = async (req, res) => {
  const [rows] = await db.query(
    `SELECT pg.*, c.nome AS cliente_nome, o.tipo, o.descricao
     FROM pagamentos pg
     LEFT JOIN parcelas p ON p.id = pg.parcela_id
     JOIN operacoes o ON o.id = COALESCE(p.operacao_id, pg.operacao_id)
     JOIN clientes c ON c.id = o.cliente_id
     WHERE pg.id = ? AND c.usuario_id = ?`,
    [req.params.id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Pagamento não encontrado' });
  res.json(rows[0]);
};
