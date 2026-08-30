const express = require('express');
const router = express.Router();
const db = require('../config/db');
const autenticar = require('../middleware/auth');

router.use(autenticar);

// GET /api/dashboard/resumo
router.get('/resumo', async (req, res) => {
  try {
    const uid = req.usuarioId;

    await db.query(
      `UPDATE cheques SET status = 'atrasado'
       WHERE usuario_id = ? AND status = 'pendente' AND data_vencimento < CURDATE()`,
      [uid]
    );

    const [[totais]] = await db.query(
      `SELECT
        COALESCE(SUM(CASE WHEN status IN ('pendente','atrasado') THEN valor END),0) AS a_receber,
        COALESCE(SUM(CASE WHEN status = 'pago' THEN valor END),0) AS total_recebido,
        COALESCE(SUM(CASE WHEN status = 'pago' THEN (valor - valor_liquido) END),0) AS lucro_realizado,
        COALESCE(SUM(CASE WHEN status IN ('pendente','atrasado') THEN (valor - valor_liquido) END),0) AS lucro_projetado,
        COALESCE(SUM(CASE WHEN status = 'atrasado' THEN valor END),0) AS total_atrasado,
        COUNT(CASE WHEN status = 'pendente' THEN 1 END) AS qtd_pendente,
        COUNT(CASE WHEN status = 'pago' THEN 1 END) AS qtd_pago,
        COUNT(CASE WHEN status = 'atrasado' THEN 1 END) AS qtd_atrasado,
        COUNT(*) AS qtd_total
       FROM cheques WHERE usuario_id = ?`,
      [uid]
    );

    const [[clientesTotal]] = await db.query(
      'SELECT COUNT(*) AS total FROM clientes WHERE usuario_id = ?', [uid]
    );

    res.json({ ...totais, total_clientes: clientesTotal.total });
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao carregar resumo do dashboard.' });
  }
});

// GET /api/dashboard/grafico-status
router.get('/grafico-status', async (req, res) => {
  try {
    const [linhas] = await db.query(
      `SELECT status, COUNT(*) AS quantidade, COALESCE(SUM(valor),0) AS valor_total
       FROM cheques WHERE usuario_id = ? GROUP BY status`,
      [req.usuarioId]
    );
    res.json(linhas);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao carregar gráfico.' });
  }
});

// GET /api/dashboard/grafico-mensal  (últimos 6 meses: recebido x lucro)
router.get('/grafico-mensal', async (req, res) => {
  try {
    const [linhas] = await db.query(
      `SELECT DATE_FORMAT(data_pagamento, '%Y-%m') AS mes,
              COALESCE(SUM(valor),0) AS recebido,
              COALESCE(SUM(valor - valor_liquido),0) AS lucro
       FROM cheques
       WHERE usuario_id = ? AND status = 'pago' AND data_pagamento >= DATE_SUB(CURDATE(), INTERVAL 6 MONTH)
       GROUP BY mes ORDER BY mes ASC`,
      [req.usuarioId]
    );
    res.json(linhas);
  } catch (err) {
    console.error(err);
    res.status(500).json({ erro: 'Erro ao carregar gráfico mensal.' });
  }
});

module.exports = router;
