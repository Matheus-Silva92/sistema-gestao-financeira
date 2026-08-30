const { podeCriarOperacao } = require('../services/planoService');

// Aplica-se apenas em rotas de CRIAÇÃO de operação (POST /api/operacoes).
// Consultas, edições de status e listagens continuam liberadas mesmo com o plano vencido.
module.exports = async function limiteOperacoesMiddleware(req, res, next) {
  try {
    const resultado = await podeCriarOperacao(req.usuario.id);

    if (!resultado.permitido) {
      return res.status(403).json({
        erro:
          resultado.motivo === 'plano_vencido'
            ? 'Sua assinatura venceu. Renove um plano para cadastrar novas operações.'
            : 'Limite do plano gratuito atingido (5 operações). Contrate um plano para continuar cadastrando.',
        motivo: resultado.motivo,
        upgrade_necessario: true
      });
    }

    next();
  } catch (err) {
    res.status(500).json({ erro: err.message });
  }
};
