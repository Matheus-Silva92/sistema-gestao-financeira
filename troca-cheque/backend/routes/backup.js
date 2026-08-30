const express = require('express');
const router = express.Router();
const db = require('../config/db');
const autenticar = require('../middleware/auth');

router.use(autenticar);

function logErroSql(origem, err, sql, params) {
  console.error(`\n[ERRO SQL] ${origem}`);
  console.error('  message   :', err.message);
  console.error('  code      :', err.code);
  console.error('  errno     :', err.errno);
  console.error('  sqlMessage:', err.sqlMessage);
  console.error('  sqlState  :', err.sqlState);
  console.error('  SQL       :', sql);
  console.error('  params    :', params);
  console.error('  stack     :', err.stack, '\n');
}

// GET /api/backup/exportar -> baixa um JSON com todos os dados do usuário
router.get('/exportar', async (req, res) => {
  try {
    const uid = req.usuarioId;
    const [clientes] = await db.query('SELECT * FROM clientes WHERE usuario_id = ?', [uid]);
    const [cheques] = await db.query('SELECT * FROM cheques WHERE usuario_id = ?', [uid]);
    const [historico] = await db.query('SELECT * FROM historico WHERE usuario_id = ?', [uid]);

    const backup = {
      gerado_em: new Date().toISOString(),
      versao: 1,
      clientes,
      cheques,
      historico
    };

    res.setHeader('Content-Disposition', 'attachment; filename=backup-troca-cheque-facil.json');
    res.json(backup);
  } catch (err) {
    logErroSql('GET /api/backup/exportar', err, 'SELECT clientes/cheques/historico', [req.usuarioId]);
    res.status(500).json({ erro: 'Erro ao gerar backup.', detalhe: err.sqlMessage || err.message });
  }
});

// POST /api/backup/restaurar  -> recebe o JSON exportado e recria clientes/cheques
// Observação: os IDs de clientes são remapeados para não colidir com dados existentes.
router.post('/restaurar', async (req, res) => {
  const conn = await db.getConnection();
  try {
    const { clientes = [], cheques = [] } = req.body;
    const uid = req.usuarioId;

    await conn.beginTransaction();

    const mapaClientes = {};
    for (const cl of clientes) {
      // Coluna real no banco é `cpf` (não `cpf_cnpj`). String vazia vira
      // null por causa da UNIQUE KEY (usuario_id, cpf).
      const cpfNormalizado = cl.cpf && `${cl.cpf}`.trim() !== '' ? `${cl.cpf}`.trim() : null;
      const [resultado] = await conn.query(
        `INSERT INTO clientes (usuario_id, nome, cpf, telefone, email, observacoes)
         VALUES (?,?,?,?,?,?)`,
        [uid, cl.nome, cpfNormalizado, cl.telefone, cl.email, cl.observacoes]
      );
      mapaClientes[cl.id] = resultado.insertId;
    }

    let importados = 0;
    for (const ch of cheques) {
      const novoClienteId = mapaClientes[ch.cliente_id];
      if (!novoClienteId) continue;
      await conn.query(
        `INSERT INTO cheques (usuario_id, cliente_id, banco, numero_cheque, agencia, conta, valor,
          taxa_juros, data_emissao, data_vencimento, data_pagamento, valor_liquido, status, observacoes)
         VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
        [uid, novoClienteId, ch.banco, ch.numero_cheque, ch.agencia, ch.conta, ch.valor,
         ch.taxa_juros, ch.data_emissao, ch.data_vencimento, ch.data_pagamento, ch.valor_liquido,
         ch.status, ch.observacoes]
      );
      importados++;
    }

    await conn.commit();
    res.json({
      mensagem: 'Backup restaurado com sucesso.',
      clientes_importados: Object.keys(mapaClientes).length,
      cheques_importados: importados
    });
  } catch (err) {
    await conn.rollback();
    logErroSql('POST /api/backup/restaurar', err, 'INSERT clientes/cheques (restauração)', {
      usuarioId: req.usuarioId,
      qtd_clientes: (req.body.clientes || []).length,
      qtd_cheques: (req.body.cheques || []).length,
    });
    res.status(500).json({ erro: 'Erro ao restaurar backup.', detalhe: err.sqlMessage || err.message });
  } finally {
    conn.release();
  }
});

module.exports = router;
