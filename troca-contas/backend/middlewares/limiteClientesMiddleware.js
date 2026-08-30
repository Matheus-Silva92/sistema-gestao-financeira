const { podeCriarCliente } = require('../services/planoService');

// Aplica-se apenas em rotas de CRIAÇÃO de cliente (POST /api/clientes).
// Consultas, edições e listagens continuam liberadas mesmo com o plano vencido.
module.exports = async function limiteClientesMiddleware(req, res, next) {
  try {
    const resultado = await podeCriarCliente(req.usuario.id);

    if (!resultado.permitido) {
      return res.status(403).json({
        erro:
          resultado.motivo === 'plano_vencido'
            ? 'Sua assinatura venceu. Renove um plano para cadastrar novos clientes.'
            : 'Limite do plano gratuito atingido (5 clientes). Contrate um plano para continuar cadastrando.',
        motivo: resultado.motivo,
        upgrade_necessario: true
      });
    }

    next();
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};
