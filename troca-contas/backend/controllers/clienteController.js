const db = require('../config/db');

exports.listar = async (req, res) => {
  const [rows] = await db.query(
    `SELECT c.*,
       COUNT(DISTINCT o.id) AS total_operacoes,
       COALESCE(SUM(CASE WHEN o.status = 'ativo' THEN 1 ELSE 0 END), 0) AS operacoes_ativas,
       COALESCE(SUM(CASE
         WHEN o.status = 'ativo' AND EXISTS (
           SELECT 1 FROM parcelas p
           WHERE p.operacao_id = o.id AND p.status != 'pago' AND p.data_vencimento < CURDATE()
         ) THEN 1 ELSE 0 END), 0) AS operacoes_atrasadas
     FROM clientes c
     LEFT JOIN operacoes o ON o.cliente_id = c.id
     WHERE c.usuario_id = ?
     GROUP BY c.id
     ORDER BY c.nome`,
    [req.usuario.id]
  );

  const comStatus = rows.map(c => {
    let status_financeiro = 'neutro'; // sem operação ativa -> cor neutra
    if (Number(c.operacoes_ativas) > 0) {
      status_financeiro = Number(c.operacoes_atrasadas) > 0 ? 'atrasado' : 'em_dia';
    }
    return { ...c, status_financeiro };
  });

  res.json(comStatus);
};

exports.buscar = async (req, res) => {
  const [rows] = await db.query(
    'SELECT * FROM clientes WHERE id = ? AND usuario_id = ?',
    [req.params.id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Cliente não encontrado' });
  res.json(rows[0]);
};

exports.criar = async (req, res) => {
  // Todos os campos são opcionais. "nome" é NOT NULL no banco, então
  // usamos um valor padrão quando não informado, sem bloquear o cadastro.
  const { nome, cpf, telefone, email, endereco, observacoes } = req.body;
  try {
    const [result] = await db.query(
      'INSERT INTO clientes (usuario_id, nome, cpf, telefone, email, endereco, observacoes) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [req.usuario.id, nome || 'Sem nome', cpf || null, telefone || null, email || null, endereco || null, observacoes || null]
    );
    res.status(201).json({ id: result.insertId });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.atualizar = async (req, res) => {
  // Campos opcionais: mantém o valor atual quando não enviado.
  const { nome, cpf, telefone, email, endereco, observacoes } = req.body;
  try {
    const [atual] = await db.query('SELECT * FROM clientes WHERE id = ? AND usuario_id = ?', [req.params.id, req.usuario.id]);
    if (!atual.length) return res.status(404).json({ erro: 'Cliente não encontrado' });
    const c = atual[0];
    await db.query(
      'UPDATE clientes SET nome=?, cpf=?, telefone=?, email=?, endereco=?, observacoes=? WHERE id=? AND usuario_id=?',
      [
        nome ?? c.nome,
        cpf ?? c.cpf,
        telefone ?? c.telefone,
        email ?? c.email,
        endereco ?? c.endereco,
        observacoes ?? c.observacoes,
        req.params.id,
        req.usuario.id
      ]
    );
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.remover = async (req, res) => {
  await db.query('DELETE FROM clientes WHERE id = ? AND usuario_id = ?', [req.params.id, req.usuario.id]);
  res.json({ ok: true });
};

exports.historico = async (req, res) => {
  const clienteId = req.params.id;
  const [cliente] = await db.query('SELECT id FROM clientes WHERE id = ? AND usuario_id = ?', [clienteId, req.usuario.id]);
  if (!cliente.length) return res.status(404).json({ erro: 'Cliente não encontrado' });

  const [operacoes] = await db.query(
    'SELECT * FROM operacoes WHERE cliente_id = ? ORDER BY data_inicial DESC',
    [clienteId]
  );
  const [parcelas] = await db.query(
    `SELECT p.* FROM parcelas p
     JOIN operacoes o ON o.id = p.operacao_id
     WHERE o.cliente_id = ? ORDER BY p.data_vencimento`,
    [clienteId]
  );
  const [anotacoes] = await db.query(
    'SELECT * FROM anotacoes WHERE cliente_id = ? ORDER BY created_at DESC',
    [clienteId]
  );
  res.json({ operacoes, parcelas, anotacoes });
};
