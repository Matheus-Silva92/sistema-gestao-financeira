const db = require('../config/db');

exports.listarPorCliente = async (req, res) => {
  const [cliente] = await db.query(
    'SELECT id FROM clientes WHERE id = ? AND usuario_id = ?',
    [req.params.clienteId, req.usuario.id]
  );
  if (!cliente.length) return res.status(404).json({ erro: 'Cliente não encontrado' });

  const [rows] = await db.query(
    'SELECT * FROM anotacoes WHERE cliente_id = ? ORDER BY created_at DESC',
    [req.params.clienteId]
  );
  res.json(rows);
};

exports.criar = async (req, res) => {
  // Campos opcionais: "texto" é NOT NULL no banco, então usamos string vazia
  // como padrão em vez de bloquear com erro 400.
  const { cliente_id, tipo = 'geral', texto } = req.body;
  try {
    const [cliente] = await db.query(
      'SELECT id FROM clientes WHERE id = ? AND usuario_id = ?',
      [cliente_id, req.usuario.id]
    );
    if (!cliente.length) return res.status(404).json({ erro: 'Cliente não encontrado' });

    const [result] = await db.query(
      'INSERT INTO anotacoes (cliente_id, tipo, texto) VALUES (?, ?, ?)',
      [cliente_id, tipo, texto || '']
    );
    res.status(201).json({ id: result.insertId });
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};

exports.remover = async (req, res) => {
  await db.query(
    `DELETE a FROM anotacoes a
     JOIN clientes c ON c.id = a.cliente_id
     WHERE a.id = ? AND c.usuario_id = ?`,
    [req.params.id, req.usuario.id]
  );
  res.json({ ok: true });
};
