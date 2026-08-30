import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

final _moedaFmt = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
final _dataFmt = DateFormat('dd/MM/yyyy');

/// Formata qualquer data vinda do backend (seja 'YYYY-MM-DD' ou um
/// datetime ISO completo com horário) mostrando SOMENTE dd/MM/yyyy, nunca
/// horário — em nenhuma tela do app.
String formatarDataBr(dynamic raw) {
  if (raw == null) return '—';
  final texto = raw.toString();
  if (texto.isEmpty) return '—';
  try {
    // Pega só a parte "YYYY-MM-DD" antes de qualquer 'T' ou espaço, e monta
    // a data localmente — evita que fusos horários desloquem o dia exibido.
    final soData = texto.length >= 10 ? texto.substring(0, 10) : texto;
    final partes = soData.split('-');
    if (partes.length == 3) {
      final data = DateTime(int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
      return _dataFmt.format(data);
    }
    return _dataFmt.format(DateTime.parse(texto));
  } catch (_) {
    return texto.length >= 10 ? texto.substring(0, 10) : texto;
  }
}

/// Mesmo parser tolerante usado em [formatarDataBr] (aceita 'YYYY-MM-DD'
/// ou um datetime ISO completo, ou já um DateTime pronto), mas devolvendo
/// o DateTime em vez de uma String — usado para CONTAR dias entre datas
/// sem sofrer deslocamento por fuso horário.
DateTime? _paraDataSomenteDia(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return DateTime(raw.year, raw.month, raw.day);
  final texto = raw.toString();
  if (texto.isEmpty) return null;
  try {
    final soData = texto.length >= 10 ? texto.substring(0, 10) : texto;
    final partes = soData.split('-');
    if (partes.length == 3) {
      return DateTime(int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
    }
    final d = DateTime.parse(texto);
    return DateTime(d.year, d.month, d.day);
  } catch (_) {
    return null;
  }
}

/// Quantidade de dias corridos entre duas datas (aceita String vinda do
/// backend ou DateTime), sempre comparando só o dia — nunca o horário —
/// para não variar por fuso do aparelho. Retorna 0 se alguma das datas
/// não puder ser interpretada.
int diasEntreDatas(dynamic inicio, dynamic fim) {
  final di = _paraDataSomenteDia(inicio);
  final df = _paraDataSomenteDia(fim);
  if (di == null || df == null) return 0;
  return df.difference(di).inDays;
}

/// Rótulo pronto para exibir o PRAZO do cheque (da emissão ao
/// vencimento), já no singular/plural certo: "1 dia" / "32 dias".
String prazoChequeLabel(dynamic dataEmissao, dynamic dataVencimento) {
  final dias = diasEntreDatas(dataEmissao, dataVencimento);
  if (dias <= 0) return '—';
  return '$dias ${pluralPalavra(dias, 'dia', 'dias')}';
}

/// "1 operação" / "2 operações" — mesma lógica para qualquer substantivo
/// regular terminado em "ão" -> "ões" (operação, parcela não se aplica,
/// use pluralPalavra para casos gerais).
String pluralOperacoes(int quantidade) {
  return quantidade == 1 ? 'operação' : 'operações';
}

/// Plural genérico simples: "1 parcela" / "2 parcelas".
String pluralPalavra(int quantidade, String singular, String plural) {
  return quantidade == 1 ? singular : plural;
}

// ---------------------------------------------------------------------
// Indicador de prorrogação (Ponto 6): o backend (operacaoController.js,
// updateOperacao) já registra toda prorrogação real como uma nota de
// texto no campo `descricao` da própria operação, no formato:
//   "[Prorrogação em YYYY-MM-DD] Parcela nº N estava atrasada
//   (vencia em ...) e foi reagendada para ...."
// Não existe (e não criamos) nenhum campo novo no banco: apenas
// interpretamos, de forma segura, esse histórico já existente para
// decidir quando mostrar o selo "↻ Prorrogado" — nunca por a data atual
// ser diferente da original, e nunca em quem nunca recebeu essa nota.
final RegExp _regexNotaProrrogacao = RegExp(r'\[Prorrogação em [\d-]+\]\s*Parcela nº\s*(\d+)');

/// true somente se a operação tiver ao menos uma nota real de
/// prorrogação registrada pelo backend na sua descrição.
bool operacaoFoiProrrogada(String? descricao) {
  if (descricao == null || descricao.isEmpty) return false;
  return _regexNotaProrrogacao.hasMatch(descricao);
}

/// Conjunto dos números de parcela que aparecem em alguma nota real de
/// prorrogação dentro da descrição da operação — usado para marcar
/// individualmente, na lista de parcelas de uma operação, somente as
/// parcelas que de fato já foram prorrogadas ao menos uma vez.
Set<int> numerosParcelasProrrogadas(String? descricao) {
  if (descricao == null || descricao.isEmpty) return {};
  return _regexNotaProrrogacao
      .allMatches(descricao)
      .map((m) => int.tryParse(m.group(1) ?? ''))
      .whereType<int>()
      .toSet();
}

/// Mesma regra de cálculo de datas de vencimento que o backend PRECISA
/// aplicar na geração real das parcelas (ver nota abaixo) — usada aqui
/// apenas para pré-visualização antes de salvar.
///
/// Regra:
/// - intervalo de 7 dias: soma real de 7 em 7 dias (comportamento
///   inalterado) — cai sempre no mesmo dia da semana.
/// - intervalo de 15 dias: na prática soma 14 em 14 dias (não 15), para
///   que a cobrança caia SEMPRE no mesmo dia da semana escolhido na
///   primeira parcela (ex: toda quarta-feira). 15 dias corridos
///   deslocaria o dia da semana a cada parcela, o que não é o
///   comportamento desejado.
/// - intervalo de 30 dias: tratado como "cobrança mensal", ou seja, cada
///   parcela cai no MESMO DIA do mês seguinte (08/08 → 08/09 → 08/10...),
///   e não em "+30 dias corridos" (que deslocava o dia, ex: 08/08 →
///   07/09). Quando o mês de destino não tem esse dia (ex: dia 31 num mês
///   de 30 dias, ou 29/30/31 de fevereiro), usa-se o ÚLTIMO dia daquele
///   mês, de forma consistente.
///
/// IMPORTANTE: esta é a MESMA regra que precisa existir no backend (rota
/// de criação de operações/parcelas). O app não gera as parcelas de
/// verdade — quem faz isso é a API (fluxo.unicservicos.online) — então
/// corrigir só aqui resolve a pré-visualização, mas a geração real das
/// parcelas só fica correta se o backend usar exatamente esta mesma
/// lógica (14 dias reais para a opção "15 em 15", e "somar meses
/// preservando o dia, com clamp no fim do mês" para a opção "30 em 30").
List<DateTime> calcularDatasVencimento(
    DateTime dataInicial, int intervaloDias, int numeroParcelas) {
  final base = DateTime.utc(dataInicial.year, dataInicial.month, dataInicial.day);

  if (intervaloDias == 30) {
    return List.generate(numeroParcelas, (i) => _somarMeses(base, i));
  }

  // "15 em 15" na verdade soma 14 dias reais por parcela, para manter
  // sempre o mesmo dia da semana da primeira parcela. "7 em 7" e
  // qualquer outro intervalo continuam somando o valor real em dias.
  final passoReal = intervaloDias == 15 ? 14 : intervaloDias;
  return List.generate(
    numeroParcelas,
    (i) => base.add(Duration(days: passoReal * i)),
  );
}

/// Soma [meses] meses a [data], preservando o dia do mês sempre que o mês
/// de destino tiver esse dia; caso contrário usa o último dia disponível
/// daquele mês (ex: 31/01 + 1 mês -> 28 ou 29/02, nunca 03/03).
DateTime _somarMeses(DateTime data, int meses) {
  final totalMeses = data.month - 1 + meses;
  final ano = data.year + totalMeses ~/ 12;
  final mes = totalMeses % 12 + 1;
  final ultimoDiaDoMes = DateTime.utc(ano, mes + 1, 0).day;
  final dia = data.day > ultimoDiaDoMes ? ultimoDiaDoMes : data.day;
  return DateTime.utc(ano, mes, dia);
}

String _yyyyMMdd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Rótulo amigável para cada opção de "forma de cobrança", usado nos
/// dois dropdowns de intervalo (criação e edição de operação) — evita
/// duplicar o texto e deixa claro que "15 em 15" mantém o dia da semana
/// (14 dias reais) e "30 em 30" mantém o dia do mês.
String rotuloIntervalo(int intervaloDias) {
  switch (intervaloDias) {
    case 7:
      return 'Semanal (a cada 7 dias, mesmo dia da semana)';
    case 15:
      return 'Quinzenal (a cada 14 dias, mesmo dia da semana)';
    case 30:
      return 'Mensal (mesmo dia do mês)';
    default:
      return 'A cada $intervaloDias dias';
  }
}

/// Abre o WhatsApp com a MESMA mensagem gerada por linkWhatsapp() no
/// site: "Olá {nome}, tudo bem? Passando para lembrar sobre a parcela de
/// {valor} com vencimento em {data}. Podemos combinar o pagamento?"
Future<bool> abrirWhatsappCobranca({
  required String? telefone,
  required String? nome,
  required double valor,
  required dynamic dataVencimento,
}) async {
  final digitos = (telefone ?? '').replaceAll(RegExp(r'\D'), '');
  final numero = digitos.length >= 10
      ? (digitos.startsWith('55') ? digitos : '55$digitos')
      : '';
  final dataFmt = formatarDataBr(dataVencimento);
  final mensagem =
      'Olá ${nome ?? ''}, tudo bem? Passando para lembrar sobre a parcela de '
      '${_moedaFmt.format(valor)} com vencimento em $dataFmt. Podemos combinar o pagamento?';
  final uri = Uri.parse('https://wa.me/$numero?text=${Uri.encodeComponent(mensagem)}');
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

// Exposto para reuso (ex: MiniCalendario formatando chaves de mapa).
String chaveData(DateTime d) => _yyyyMMdd(d);

/// Resultado do cálculo de juros: valor total (principal + juros) e o
/// valor de cada parcela (aqui sempre em parcelas iguais, mas o total já
/// vem calculado corretamente considerando os dias reais de cada mês).
class ResultadoJuros {
  final double valorTotal;
  final double jurosTotal;
  final double valorPorParcela;
  const ResultadoJuros({
    required this.valorTotal,
    required this.jurosTotal,
    required this.valorPorParcela,
  });
}

/// Calcula o valor total com juros levando em conta os DIAS REAIS de cada
/// período entre uma data de vencimento e a anterior — em vez de tratar
/// todo período como "30 dias fixos". Isso é o que garante que meses de
/// 28/29/30/31 dias rendam juros proporcionalmente corretos (ex: um
/// período de 28 dias em fevereiro acumula um pouco menos de juro que um
/// período de 31 dias em agosto, e não a mesma coisa).
///
/// - [jurosPercentualMensal]: taxa informada pelo usuário no campo
///   "Juros (%)", tratada como taxa AO MÊS (referência de 30 dias) — é a
///   mesma convenção usada no restante da tela (ex: "2% ao mês").
/// - [tipoJuros] 'simples': o juro de cada período é proporcional aos
///   dias reais daquele período sobre o valor PRINCIPAL (juros simples
///   não capitaliza sobre juros anteriores).
/// - [tipoJuros] 'composto': cada período capitaliza sobre o saldo já
///   acrescido dos juros dos períodos anteriores, também proporcional aos
///   dias reais daquele período (fórmula `saldo * ((1+taxa)^(dias/30) - 1)`).
///
/// IMPORTANTE (mesma observação já existente para as datas): esta é a
/// MESMA regra que precisa existir no backend, que é quem de fato grava
/// os valores de cada parcela. Corrigir só aqui resolve a pré-visualização
/// antes de salvar.
ResultadoJuros calcularValoresComJuros({
  required double valor,
  required double jurosPercentualMensal,
  required String tipoJuros,
  required DateTime dataInicial,
  required List<DateTime> datasVencimento,
}) {
  if (datasVencimento.isEmpty || valor <= 0) {
    return ResultadoJuros(valorTotal: valor, jurosTotal: 0, valorPorParcela: valor);
  }
  final taxaMensal = jurosPercentualMensal / 100;
  double saldo = valor;
  double jurosAcumulado = 0;
  DateTime dataAnterior = DateTime.utc(dataInicial.year, dataInicial.month, dataInicial.day);

  for (final dataBruta in datasVencimento) {
    final data = DateTime.utc(dataBruta.year, dataBruta.month, dataBruta.day);
    final dias = data.difference(dataAnterior).inDays;
    // Fração do "mês de referência" (30 dias) que esse período realmente
    // representa — é isso que faz um período de 31 dias render um pouco
    // mais de juro que um de 28/29/30 dias, em vez de todos renderem o
    // mesmo valor fixo.
    final fracaoMes = dias / 30.0;
    final double jurosPeriodo;
    if (tipoJuros == 'composto') {
      jurosPeriodo = saldo * (math.pow(1 + taxaMensal, fracaoMes) - 1);
      saldo += jurosPeriodo;
    } else {
      // Simples: sempre proporcional ao valor PRINCIPAL original, nunca
      // sobre juros já acumulados.
      jurosPeriodo = valor * taxaMensal * fracaoMes;
    }
    jurosAcumulado += jurosPeriodo;
    dataAnterior = data;
  }

  final total = valor + jurosAcumulado;
  final numeroParcelas = datasVencimento.length;
  return ResultadoJuros(
    valorTotal: total,
    jurosTotal: jurosAcumulado,
    valorPorParcela: numeroParcelas > 0 ? total / numeroParcelas : total,
  );
}
