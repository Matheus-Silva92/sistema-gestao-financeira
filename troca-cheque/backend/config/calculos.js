/**
 * Funções de cálculo financeiro usadas para simular e cadastrar cheques.
 *
 * A taxa é aplicada em regime simples, proporcional aos dias entre a data de
 * emissão (ou hoje, na simulação) e a data de vencimento, com base em meses
 * de 30 dias.
 */

function diasEntre(dataInicial, dataFinal) {
  const d1 = new Date(dataInicial);
  const d2 = new Date(dataFinal);
  const diffMs = d2.getTime() - d1.getTime();
  return Math.max(0, Math.round(diffMs / (1000 * 60 * 60 * 24)));
}

/**
 * Calcula o valor líquido (valor a ser pago ao cliente) e o valor do
 * desconto (lucro da operação) dado o valor de face do cheque, a taxa de
 * juros mensal (%) e o prazo em dias até o vencimento.
 */
function calcularValorLiquido(valor, taxaJurosMensal, dataEmissao, dataVencimento) {
  const dias = diasEntre(dataEmissao, dataVencimento);
  const meses = dias / 30;
  const desconto = valor * (taxaJurosMensal / 100) * meses;
  const valorLiquido = Math.max(0, valor - desconto);

  return {
    dias,
    meses: Number(meses.toFixed(2)),
    desconto: Number(desconto.toFixed(2)),
    valorLiquido: Number(valorLiquido.toFixed(2))
  };
}

/**
 * Recalcula o status de um cheque com base na data de vencimento e se já
 * foi pago.
 */
function calcularStatus(status, dataVencimento) {
  if (status === 'pago' || status === 'cancelado') return status;
  const hoje = new Date();
  hoje.setHours(0, 0, 0, 0);
  const venc = new Date(dataVencimento);
  return venc < hoje ? 'atrasado' : 'pendente';
}

module.exports = { diasEntre, calcularValorLiquido, calcularStatus };
