const express = require('express');
const router = express.Router();
const db = require('../config/db');
const autenticar = require('../middleware/auth');

router.use(autenticar);

// GET /api/relatorios/por-cliente
router.get('/por-cliente', async (req, res) => {
  try {
    const [linhas] = await db.query(
      `SELECT cl.nome AS cliente, COUNT(c.id) AS qtd_cheques,
              COALESCE(SUM(c.valor),0) AS valor_total,
              COALESCE(SUM(CASE WHEN c.status='pago' THEN c.valor - c.valor_liquido END),0) AS lucro
       FROM clientes cl
       LEFT JOIN cheques c ON c.cliente_id = cl.id
       WHERE cl.usuario_id = ?
       GROUP BY cl.id, cl.nome
       ORDER BY valor_total DESC`,
      [req.usuarioId]
    );
    res.json(linhas);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao gerar relatório por cliente.' });
  }
});

// GET /api/relatorios/por-banco
router.get('/por-banco', async (req, res) => {
  try {
    const [linhas] = await db.query(
      `SELECT banco, COUNT(*) AS qtd_cheques, COALESCE(SUM(valor),0) AS valor_total
       FROM cheques WHERE usuario_id = ? GROUP BY banco ORDER BY valor_total DESC`,
      [req.usuarioId]
    );
    res.json(linhas);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao gerar relatório por banco.' });
  }
});

// GET /api/relatorios/periodo?inicio=YYYY-MM-DD&fim=YYYY-MM-DD
router.get('/periodo', async (req, res) => {
  try {
    const { inicio, fim } = req.query;
    if (!inicio || !fim) return res.status(400).json({ erro: 'Informe inicio e fim.' });

    const [linhas] = await db.query(
      `SELECT c.*, cl.nome AS cliente_nome
       FROM cheques c JOIN clientes cl ON cl.id = c.cliente_id
       WHERE c.usuario_id = ? AND c.data_vencimento BETWEEN ? AND ?
       ORDER BY c.data_vencimento ASC`,
      [req.usuarioId, inicio, fim]
    );

    const resumo = linhas.reduce((acc, ch) => {
      acc.valor_total += Number(ch.valor);
      acc.valor_liquido_total += Number(ch.valor_liquido);
      acc.lucro_total += Number(ch.valor) - Number(ch.valor_liquido);
      return acc;
    }, { valor_total: 0, valor_liquido_total: 0, lucro_total: 0 });

    res.json({ cheques: linhas, resumo });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao gerar relatório por período.' });
  }
});

module.exports = router;
