function calcularValorTotal(valor, juros, tipoJuros, numeroParcelas) {
  valor = Number(valor);
  juros = Number(juros);
  numeroParcelas = Number(numeroParcelas);
  // JUROS FIXO (APLICADO UMA VEZ) — só vale para a modalidade "parcelado"
  // (principal + juros divididos nas parcelas). Para "somente_juros", quem
  // calcula o valor de cada cobrança é `calcularJurosPeriodico`, não esta função.
return Number((valor * (1 + juros / 100)).toFixed(2));
}

// Juros de UM período da modalidade "somente juros periódicos", sempre
// calculado sobre o principal AINDA EM ABERTO (não sobre o principal
// original) — é isso que faz o próximo juros cair quando o cliente abate
// parte do principal (ex.: principal 8.000 x 5% = 400, não mais 500).
function calcularJurosPeriodico(principalAberto, juros) {
  principalAberto = Number(principalAberto);
  juros = Number(juros);
  return Number((principalAberto * (juros / 100)).toFixed(2));
}

// Soma "dias" dias a uma data usando aritmética de calendário exata (UTC, sem
// depender de fuso horário do servidor), respeitando corretamente virada de
// mês/ano/anos bissextos.
function adicionarDias(ano, mes, dia, dias) {
  const base = new Date(Date.UTC(ano, mes - 1, dia));
  base.setUTCDate(base.getUTCDate() + dias);
  return { ano: base.getUTCFullYear(), mes: base.getUTCMonth() + 1, dia: base.getUTCDate() };
}

// Soma "meses" meses a uma data preservando o DIA DO MÊS original sempre que
// o mês de destino tiver esse dia; quando não tiver (ex: 31 num mês de 30,
// ou 29/30/31 de fevereiro), usa o ÚLTIMO dia válido daquele mês — mas sem
// nunca perder a referência ao dia original (ex: 31/01 -> 28/02 -> 31/03,
// nunca 31/01 -> 28/02 -> 28/03).
function somarMeses(ano, mes, dia, meses) {
  const totalMeses = (mes - 1) + meses;
  const anoDestino = ano + Math.floor(totalMeses / 12);
  const mesDestino = (((totalMeses % 12) + 12) % 12) + 1;
  // dia 0 do mês seguinte = último dia do mês de destino
  const ultimoDiaDoMes = new Date(Date.UTC(anoDestino, mesDestino, 0)).getUTCDate();
  const diaFinal = dia > ultimoDiaDoMes ? ultimoDiaDoMes : dia;
  return { ano: anoDestino, mes: mesDestino, dia: diaFinal };
}

function formatarData(ano, mes, dia) {
  return `${String(ano).padStart(4, '0')}-${String(mes).padStart(2, '0')}-${String(dia).padStart(2, '0')}`;
}

// dataPrimeiraParcela: string "YYYY-MM-DD" com a data exata escolhida pelo usuário
// para o vencimento da 1ª parcela. Forma de cobrança (intervaloDias, código
// vindo do frontend):
//   7  -> SEMANAL:   soma real de 7 em 7 dias.
//   15 -> QUINZENAL: soma real de 14 em 14 dias (NÃO 15) — mantém sempre o
//                     mesmo dia da semana da 1ª parcela.
//   30 -> MENSAL:    mesmo dia do mês a cada parcela (preserva o dia
//                     escolhido, com clamp no fim do mês quando necessário),
//                     NUNCA "+30 dias corridos".
// Gera só as DATAS (sem valor) — usado tanto por `gerarParcelas` quanto por
// `gerarParcelasSomenteJuros`, e pelo reagendamento de datas em operacaoController.
function gerarDatasParcelas(dataPrimeiraParcela, numeroParcelas, intervaloDias = 30) {
  intervaloDias = [7, 15, 30].includes(Number(intervaloDias)) ? Number(intervaloDias) : 30;
  // Aceita tanto string "YYYY-MM-DD" quanto objeto Date (o driver do banco
  // pode devolver qualquer um dos dois, dependendo da configuração) — nunca
  // deixa uma data virar "NaN-NaN-NaN" silenciosamente.
  const dataTexto = dataPrimeiraParcela instanceof Date
    ? dataPrimeiraParcela.toISOString().slice(0, 10)
    : String(dataPrimeiraParcela).slice(0, 10);
  const [anoBase, mesBase, diaBase] = dataTexto.split('-').map(Number);
  // "15 em 15" na verdade soma 14 dias reais por parcela (ver nota acima).
  const passoDiasReal = intervaloDias === 15 ? 14 : intervaloDias;
  const datas = [];
  for (let i = 0; i < numeroParcelas; i++) {
    const { ano, mes, dia } = intervaloDias === 30
      ? somarMeses(anoBase, mesBase, diaBase, i)
      : adicionarDias(anoBase, mesBase, diaBase, passoDiasReal * i);
    datas.push(formatarData(ano, mes, dia));
  }
  return datas;
}

// Divide um valor em N pedaços de 2 casas decimais que somam EXATAMENTE o
// valor original (a última parcela absorve a diferença de arredondamento).
function dividirEmParcelas(valorTotal, numeroParcelas) {
  const valorBase = Math.floor((valorTotal / numeroParcelas) * 100) / 100;
  const valores = [];
  let soma = 0;
  for (let i = 0; i < numeroParcelas; i++) {
    if (i === numeroParcelas - 1) {
      valores.push(Number((valorTotal - soma).toFixed(2)));
    } else {
      valores.push(valorBase);
      soma += valorBase;
    }
  }
  return valores;
}

// MODALIDADE "PRINCIPAL + JUROS PARCELADOS": gera as N parcelas cobrindo
// principal e juros juntos. `valorPrincipal` (opcional) é o principal
// emprestado — quando informado, cada parcela também é dividida entre
// "pedaço de principal" e "pedaço de juros" (valor_principal/valor_juros),
// na MESMA proporção que o principal tem dentro do valor total. Isso é o
// que permite o sistema saber, parcela a parcela, quanto dali é dívida
// (principal) e quanto é lucro (juros) — sem misturar os dois conceitos.
function gerarParcelas(valorTotal, numeroParcelas, dataPrimeiraParcela, intervaloDias = 30, valorPrincipal = null) {
  valorTotal = Number(valorTotal);
  numeroParcelas = Number(numeroParcelas);
  const datas = gerarDatasParcelas(dataPrimeiraParcela, numeroParcelas, intervaloDias);
  const valores = dividirEmParcelas(valorTotal, numeroParcelas);

  let valoresPrincipal = null;
  if (valorPrincipal !== null && valorPrincipal !== undefined) {
    valoresPrincipal = dividirEmParcelas(Number(valorPrincipal), numeroParcelas);
  }

  return valores.map((valorParcela, i) => {
    const parcela = {
      numero: i + 1,
      valor: valorParcela,
      data_vencimento: datas[i]
    };
    if (valoresPrincipal) {
      parcela.valor_principal = valoresPrincipal[i];
      // resto (nunca negativo em uso normal, já que juros >= 0): o que não é
      // principal, é juros — mantém valor_principal + valor_juros == valor.
      parcela.valor_juros = Number((valorParcela - valoresPrincipal[i]).toFixed(2));
    } else {
      parcela.valor_principal = 0;
      parcela.valor_juros = 0;
    }
    return parcela;
  });
}

// MODALIDADE "SOMENTE JUROS PERIÓDICOS": gera só a PRÓXIMA cobrança de juro
// (nunca uma lista de parcelas futuras pré-calculadas) — porque o valor de
// cada cobrança futura depende de quanto do principal ainda vai estar em
// aberto naquela hora, e isso só se sabe quando o cliente for pagando. O
// principal NUNCA aparece nessa parcela (valor_principal sempre 0): pagá-la
// não reduz a dívida sozinha, só quita o juro daquele período — abater o
// principal é feito à parte, junto com o pagamento (ver parcelaController.pagar).
function gerarParcelasSomenteJuros(principal, juros, dataProximaCobranca, intervaloDias = 30) {
  const valorJuros = calcularJurosPeriodico(principal, juros);
  const dataTexto = dataProximaCobranca instanceof Date
    ? dataProximaCobranca.toISOString().slice(0, 10)
    : String(dataProximaCobranca).slice(0, 10);
  return [{
    numero: 1,
    valor: valorJuros,
    valor_principal: 0,
    valor_juros: valorJuros,
    data_vencimento: dataTexto
  }];
}

// Calcula a data da PRÓXIMA cobrança de juro, a partir da data da cobrança
// anterior — usado toda vez que o cliente paga a cobrança atual, pra já
// deixar agendada a de depois (mesmo "passo" de 7/15/30 dias usado em toda
// a operação).
function proximaDataCobranca(dataAnterior, intervaloDias = 30) {
  return gerarDatasParcelas(dataAnterior, 2, intervaloDias)[1];
}

function calcularDiasAtraso(dataVencimento) {
  const hoje = new Date();
  hoje.setHours(0, 0, 0, 0);
  const venc = new Date(dataVencimento);
  venc.setHours(0, 0, 0, 0);
  const diff = Math.floor((hoje - venc) / (1000 * 60 * 60 * 24));
  return diff > 0 ? diff : 0;
}

function calcularValorAtualizado(parcela, percentualMulta, jurosMoraDia = 0.1) {
  const diasAtraso = calcularDiasAtraso(parcela.data_vencimento);
  const valorOriginal = Number(parcela.valor);
  if (diasAtraso <= 0 || parcela.status === 'pago') {
    return { valorAtualizado: valorOriginal, multa: 0, mora: 0, diasAtraso: 0 };
  }
  const multa = Number((valorOriginal * (percentualMulta / 100)).toFixed(2));
  const mora = Number((valorOriginal * (jurosMoraDia / 100) * diasAtraso).toFixed(2));
  const valorAtualizado = Number((valorOriginal + multa + mora).toFixed(2));
  return { valorAtualizado, multa, mora, diasAtraso };
}

function calcularLucroOperacao(operacao) {
  return Number((operacao.valor_total - operacao.valor).toFixed(2));
}

module.exports = {
  calcularValorTotal,
  calcularJurosPeriodico,
  gerarDatasParcelas,
  gerarParcelas,
  gerarParcelasSomenteJuros,
  proximaDataCobranca,
  calcularDiasAtraso,
  calcularValorAtualizado,
  calcularLucroOperacao
};
