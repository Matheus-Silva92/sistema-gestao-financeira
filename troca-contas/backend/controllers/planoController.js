const db = require('../config/db');
const { garantirAssinaturaGratuita } = require('../services/planoService');

exports.listar = async (req, res) => {
  const [rows] = await db.query('SELECT * FROM planos WHERE ativo = 1 ORDER BY preco ASC');
  res.json(rows);
};

exports.minhaAssinatura = async (req, res) => {
  const assinatura = await garantirAssinaturaGratuita(req.usuario.id);

  let diasRestantes = null;
  if (assinatura.data_expiracao) {
    const hoje = new Date(new Date().toDateString());
    const expira = new Date(assinatura.data_expiracao);
    diasRestantes = Math.max(0, Math.ceil((expira - hoje) / (1000 * 60 * 60 * 24)));
  }

  const [[{ total_operacoes }]] = await db.query(
    `SELECT COUNT(*) AS total_operacoes FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?`,
    [req.usuario.id]
  );

  const [[{ total_clientes }]] = await db.query(
    `SELECT COUNT(*) AS total_clientes FROM clientes WHERE usuario_id = ?`,
    [req.usuario.id]
  );

  res.json({
    ...assinatura,
    dias_restantes: diasRestantes,
    total_operacoes,
    total_clientes,
    plano_vencido: assinatura.status !== 'ativo'
  });
};
