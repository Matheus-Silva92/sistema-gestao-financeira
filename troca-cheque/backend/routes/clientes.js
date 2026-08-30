const express = require('express');
const router = express.Router();
const db = require('../config/db');
const autenticar = require('../middleware/auth');

router.use(autenticar);

// Log completo de qualquer erro de banco de dados, sem esconder nada.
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

// GET /api/clientes?busca=texto
router.get('/', async (req, res) => {
  const sqlBase = 'SELECT * FROM clientes WHERE usuario_id = ?';
  let sql = sqlBase;
  const params = [req.usuarioId];
  try {
    const { busca } = req.query;

    if (busca) {
      // Coluna real no banco é `cpf` (não `cpf_cnpj`).
      sql += ' AND (nome LIKE ? OR cpf LIKE ? OR telefone LIKE ?)';
      const termo = `%${busca}%`;
      params.push(termo, termo, termo);
    }
    sql += ' ORDER BY nome ASC';

    const [clientes] = await db.query(sql, params);
    res.json(clientes);
  } catch (err) {
    logErroSql('GET /api/clientes', err, sql, params);
    res.status(500).json({ erro: 'Erro ao buscar clientes.', detalhe: err.sqlMessage || err.message });
  }
});

// GET /api/clientes/:id
router.get('/:id', async (req, res) => {
  const sql = 'SELECT * FROM clientes WHERE id = ? AND usuario_id = ?';
  const params = [req.params.id, req.usuarioId];
  try {
    const [linhas] = await db.query(sql, params);
    if (linhas.length === 0) return res.status(404).json({ erro: 'Cliente não encontrado.' });
    res.json(linhas[0]);
  } catch (err) {
    logErroSql('GET /api/clientes/:id', err, sql, params);
    res.status(500).json({ erro: 'Erro ao buscar cliente.', detalhe: err.sqlMessage || err.message });
  }
});

// POST /api/clientes
router.post('/', async (req, res) => {
  // Payload do Flutter (ClienteCheque.toJson) manda: nome, cpf, telefone, email, observacoes.
  const { nome, cpf, telefone, email, observacoes } = req.body;

  console.log('[POST /api/clientes] usuarioId:', req.usuarioId, '| body recebido:', req.body);

  if (!nome || !nome.trim()) {
    return res.status(400).json({ erro: 'O nome do cliente é obrigatório.' });
  }

  // A coluna `cpf` tem UNIQUE KEY (usuario_id, cpf) no banco real e é
  // VARCHAR(14). O campo no app é texto livre (aceita CPF ou CNPJ com
  // máscara: pontos, barra e traço), e um CNPJ formatado como
  // "12.345.678/0001-95" tem 18 caracteres — estoura a coluna e o MySQL
  // recusa o INSERT com ER_DATA_TOO_LONG, o que fazia o cadastro falhar.
  // Solução: remover toda formatação e guardar só os dígitos (CPF = 11,
  // CNPJ = 14 dígitos, sempre cabe). String vazia '' também NÃO é a
  // mesma coisa que NULL para essa UNIQUE KEY, então convertemos
  // '' -> null para não colidir entre clientes sem CPF cadastrado.
  const cpfNormalizado = cpf && cpf.replace(/\D/g, '') !== ''
    ? cpf.replace(/\D/g, '')
    : null;

  const sql = `INSERT INTO clientes (usuario_id, nome, cpf, telefone, email, observacoes)
       VALUES (?, ?, ?, ?, ?, ?)`;
  const params = [
    req.usuarioId,
    nome.trim(),
    cpfNormalizado,
    telefone || null,
    email || null,
    observacoes || null,
  ];

  try {
    const [resultado] = await db.query(sql, params);
    console.log('[POST /api/clientes] cliente criado com id:', resultado.insertId);
    res.status(201).json({ id: resultado.insertId, mensagem: 'Cliente cadastrado com sucesso.' });
  } catch (err) {
    logErroSql('POST /api/clientes', err, sql, params);

    // ER_DUP_ENTRY (código 1062) = esse usuário já tem outro cliente com o mesmo CPF.
    if (err.code === 'ER_DUP_ENTRY') {
      return res.status(409).json({ erro: 'Já existe um cliente com esse CPF/CNPJ cadastrado.' });
    }

    res.status(500).json({
      erro: 'Erro ao cadastrar cliente.',
      detalhe: err.sqlMessage || err.message,
      code: err.code,
    });
  }
});

// PUT /api/clientes/:id
router.put('/:id', async (req, res) => {
  const { nome, cpf, telefone, email, observacoes } = req.body;
  // Mesma normalização do POST: só dígitos, senão CNPJ formatado estoura a
  // coluna VARCHAR(14) e o UPDATE falha com ER_DATA_TOO_LONG.
  const cpfNormalizado = cpf && cpf.replace(/\D/g, '') !== ''
    ? cpf.replace(/\D/g, '')
    : null;

  const sql = `UPDATE clientes SET nome=?, cpf=?, telefone=?, email=?, observacoes=?
       WHERE id=? AND usuario_id=?`;
  const params = [
    nome ? nome.trim() : nome,
    cpfNormalizado,
    telefone || null,
    email || null,
    observacoes || null,
    req.params.id,
    req.usuarioId,
  ];

  try {
    const [resultado] = await db.query(sql, params);
    if (resultado.affectedRows === 0) return res.status(404).json({ erro: 'Cliente não encontrado.' });
    res.json({ mensagem: 'Cliente atualizado com sucesso.' });
  } catch (err) {
    logErroSql('PUT /api/clientes/:id', err, sql, params);

    if (err.code === 'ER_DUP_ENTRY') {
      return res.status(409).json({ erro: 'Já existe um cliente com esse CPF/CNPJ cadastrado.' });
    }

    res.status(500).json({
      erro: 'Erro ao atualizar cliente.',
      detalhe: err.sqlMessage || err.message,
      code: err.code,
    });
  }
});

// DELETE /api/clientes/:id
router.delete('/:id', async (req, res) => {
  const sql = 'DELETE FROM clientes WHERE id=? AND usuario_id=?';
  const params = [req.params.id, req.usuarioId];
  try {
    const [resultado] = await db.query(sql, params);
    if (resultado.affectedRows === 0) return res.status(404).json({ erro: 'Cliente não encontrado.' });
    res.json({ mensagem: 'Cliente removido com sucesso.' });
  } catch (err) {
    logErroSql('DELETE /api/clientes/:id', err, sql, params);
    res.status(500).json({
      erro: 'Não é possível remover: existem cheques vinculados a este cliente.',
      detalhe: err.sqlMessage || err.message,
      code: err.code,
    });
  }
});

module.exports = router;
