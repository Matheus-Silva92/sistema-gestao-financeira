const express = require('express');
const router = express.Router();
const db = require('../config/db');
const autenticar = require('../middleware/auth');
const { calcularValorLiquido, calcularStatus } = require('../config/calculos');

router.use(autenticar);

async function registrarHistorico(usuarioId, chequeId, acao, descricao) {
  await db.query(
    'INSERT INTO historico (usuario_id, cheque_id, acao, descricao) VALUES (?, ?, ?, ?)',
    [usuarioId, chequeId, acao, descricao]
  );
}

// Atualiza cheques pendentes cujo vencimento já passou para "atrasado"
async function atualizarAtrasados(usuarioId) {
  await db.query(
    `UPDATE cheques SET status = 'atrasado'
     WHERE usuario_id = ? AND status = 'pendente' AND data_vencimento < CURDATE()`,
    [usuarioId]
  );
}

// POST /api/cheques/simular  (não grava nada, só calcula)
router.post('/simular', (req, res) => {
  const { valor, taxa_juros, data_emissao, data_vencimento } = req.body;
  if (!valor || taxa_juros === undefined || !data_emissao || !data_vencimento) {
    return res.status(400).json({ erro: 'Informe valor, taxa_juros, data_emissao e data_vencimento.' });
  }
  const resultado = calcularValorLiquido(Number(valor), Number(taxa_juros), data_emissao, data_vencimento);
  res.json(resultado);
});

// GET /api/cheques  (com filtros: status, cliente_id, banco, busca, data_inicio, data_fim)
router.get('/', async (req, res) => {
  try {
    await atualizarAtrasados(req.usuarioId);

    const { status, cliente_id, banco, busca, data_inicio, data_fim } = req.query;
    let sql = `
      SELECT c.*, cl.nome AS cliente_nome, cl.telefone AS cliente_telefone
      FROM cheques c
      JOIN clientes cl ON cl.id = c.cliente_id
      WHERE c.usuario_id = ?`;
    const params = [req.usuarioId];

    if (status) { sql += ' AND c.status = ?'; params.push(status); }
    if (cliente_id) { sql += ' AND c.cliente_id = ?'; params.push(cliente_id); }
    if (banco) { sql += ' AND c.banco LIKE ?'; params.push(`%${banco}%`); }
    if (data_inicio) { sql += ' AND c.data_vencimento >= ?'; params.push(data_inicio); }
    if (data_fim) { sql += ' AND c.data_vencimento <= ?'; params.push(data_fim); }
    if (busca) {
      sql += ' AND (cl.nome LIKE ? OR c.numero_cheque LIKE ? OR c.banco LIKE ?)';
      const termo = `%${busca}%`;
      params.push(termo, termo, termo);
    }

    sql += ' ORDER BY c.data_vencimento ASC';

    const [cheques] = await db.query(sql, params);
    res.json(cheques);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao buscar cheques.' });
  }
});

// GET /api/cheques/alertas/vencimento?dias=5
router.get('/alertas/vencimento', async (req, res) => {
  try {
    await atualizarAtrasados(req.usuarioId);
    const dias = Number(req.query.dias || 5);
    const [cheques] = await db.query(
      `SELECT c.*, cl.nome AS cliente_nome, cl.telefone AS cliente_telefone
       FROM cheques c
       JOIN clientes cl ON cl.id = c.cliente_id
       WHERE c.usuario_id = ? AND c.status IN ('pendente','atrasado')
         AND c.data_vencimento <= DATE_ADD(CURDATE(), INTERVAL ? DAY)
       ORDER BY c.data_vencimento ASC`,
      [req.usuarioId, dias]
    );
    res.json(cheques);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao buscar alertas.' });
  }
});

// GET /api/cheques/:id
router.get('/:id', async (req, res) => {
  try {
    const [linhas] = await db.query(
      `SELECT c.*, cl.nome AS cliente_nome, cl.telefone AS cliente_telefone
       FROM cheques c JOIN clientes cl ON cl.id = c.cliente_id
       WHERE c.id = ? AND c.usuario_id = ?`,
      [req.params.id, req.usuarioId]
    );
    if (linhas.length === 0) return res.status(404).json({ erro: 'Cheque não encontrado.' });

    const [historico] = await db.query(
      'SELECT * FROM historico WHERE cheque_id = ? ORDER BY created_at DESC',
      [req.params.id]
    );

    res.json({ ...linhas[0], historico });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao buscar cheque.' });
  }
});

// POST /api/cheques
router.post('/', async (req, res) => {
  try {
const {
      cliente_id, numero_cheque,
      valor, taxa_juros, data_emissao, data_vencimento, observacoes
    } = req.body;

    if (!cliente_id || !valor || taxa_juros === undefined || !data_emissao || !data_vencimento) {
      return res.status(400).json({ erro: 'Preencha cliente, valor, taxa, data de emissão e vencimento.' });
    }

    const { valorLiquido } = calcularValorLiquido(Number(valor), Number(taxa_juros), data_emissao, data_vencimento);
    const status = calcularStatus('pendente', data_vencimento);

    const [resultado] = await db.query(
      `INSERT INTO cheques
       (usuario_id, cliente_id, numero_cheque, valor, taxa_juros,
        data_emissao, data_vencimento, valor_liquido, status, observacoes)
       VALUES (?,?,?,?,?,?,?,?,?,?)`,
      [req.usuarioId, cliente_id, numero_cheque || null,
       valor, taxa_juros, data_emissao, data_vencimento, valorLiquido, status, observacoes || null]
    );

    await registrarHistorico(req.usuarioId, resultado.insertId, 'criado', `Cheque cadastrado no valor de R$ ${valor}`);

    res.status(201).json({ id: resultado.insertId, valor_liquido: valorLiquido, status, mensagem: 'Cheque cadastrado com sucesso.' });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao cadastrar cheque.' });
  }
});

// PUT /api/cheques/:id
router.put('/:id', async (req, res) => {
  try {
const {
      cliente_id, numero_cheque,
      valor, taxa_juros, data_emissao, data_vencimento, observacoes
    } = req.body;

    const [existentes] = await db.query(
      'SELECT * FROM cheques WHERE id=? AND usuario_id=?', [req.params.id, req.usuarioId]
    );
    if (existentes.length === 0) return res.status(404).json({ erro: 'Cheque não encontrado.' });

    const { valorLiquido } = calcularValorLiquido(Number(valor), Number(taxa_juros), data_emissao, data_vencimento);
    const status = calcularStatus(existentes[0].status, data_vencimento);

    await db.query(
      `UPDATE cheques SET cliente_id=?, numero_cheque=?, valor=?,
       taxa_juros=?, data_emissao=?, data_vencimento=?, valor_liquido=?, status=?, observacoes=?
       WHERE id=? AND usuario_id=?`,
      [cliente_id, numero_cheque || null, valor, taxa_juros,
       data_emissao, data_vencimento, valorLiquido, status, observacoes || null, req.params.id, req.usuarioId]
    );

    // Se o cheque estava atrasado e o vencimento mudou, registra no
    // histórico que ele foi prorrogado (mesmo padrão usado no Sistema
    // Financeiro): preserva a informação de que já esteve atrasado, sem
    // apagar nada e sem precisar de campo novo no banco.
    const vencimentoAntigo = existentes[0].data_vencimento instanceof Date
      ? existentes[0].data_vencimento.toISOString().slice(0, 10)
      : String(existentes[0].data_vencimento).slice(0, 10);
    const vencimentoNovo = String(data_vencimento).slice(0, 10);

    if (existentes[0].status === 'atrasado' && vencimentoAntigo !== vencimentoNovo) {
      await registrarHistorico(
        req.usuarioId, req.params.id, 'prorrogado',
        `Cheque estava atrasado (vencia em ${vencimentoAntigo}) e foi reagendado para ${vencimentoNovo}.`
      );
    } else {
      await registrarHistorico(req.usuarioId, req.params.id, 'editado', 'Dados do cheque atualizados.');
    }

    res.json({ mensagem: 'Cheque atualizado com sucesso.', valor_liquido: valorLiquido, status });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao atualizar cheque.' });
  }
});

// PATCH /api/cheques/:id/status  { status: 'pago' | 'pendente' | 'atrasado' | 'cancelado' }
router.patch('/:id/status', async (req, res) => {
  try {
    const { status } = req.body;
    const validos = ['pendente', 'pago', 'atrasado', 'cancelado'];
    if (!validos.includes(status)) return res.status(400).json({ erro: 'Status inválido.' });

    const dataPagamento = status === 'pago' ? new Date().toISOString().slice(0, 10) : null;

    const [resultado] = await db.query(
      'UPDATE cheques SET status=?, data_pagamento=? WHERE id=? AND usuario_id=?',
      [status, dataPagamento, req.params.id, req.usuarioId]
    );
    if (resultado.affectedRows === 0) return res.status(404).json({ erro: 'Cheque não encontrado.' });

    await registrarHistorico(req.usuarioId, req.params.id, status, `Status alterado para "${status}".`);
    res.json({ mensagem: 'Status atualizado com sucesso.' });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao atualizar status.' });
  }
});

// DELETE /api/cheques/:id
router.delete('/:id', async (req, res) => {
  try {
    const [resultado] = await db.query(
      'DELETE FROM cheques WHERE id=? AND usuario_id=?', [req.params.id, req.usuarioId]
    );
    if (resultado.affectedRows === 0) return res.status(404).json({ erro: 'Cheque não encontrado.' });
    res.json({ mensagem: 'Cheque removido com sucesso.' });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao remover cheque.' });
  }
});

module.exports = router;
