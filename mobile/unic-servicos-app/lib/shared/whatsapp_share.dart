import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'formatters.dart';
import 'theme.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

/// Linha divisória usada para separar visualmente os blocos de
/// informação dentro das mensagens de WhatsApp (cabeçalho / dados
/// principais / dados complementares) — sem isso, tudo virava um único
/// parágrafo compacto e difícil de escanear rapidamente pelo cliente.
const _divisor = '▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬';

/// Saudação padrão usada no topo de quase toda mensagem — sempre com o
/// nome do cliente em uma linha própria (nunca grudado no texto
/// seguinte), o que facilita a leitura em telas pequenas de celular.
String _saudacao(String? clienteNome) {
  final nome = (clienteNome != null && clienteNome.trim().isNotEmpty) ? clienteNome.trim() : null;
  return nome != null ? 'Olá, $nome! 👋' : 'Olá! 👋';
}

/// Abre o WhatsApp já com [mensagem] pronta para [telefone]. Quando o
/// telefone não existe/está incompleto, abre o seletor de conversa do
/// próprio WhatsApp (`https://wa.me/?text=...`) — o usuário escolhe pra
/// quem mandar — em vez de simplesmente falhar.
Future<bool> abrirWhatsappMensagem({
  required String? telefone,
  required String mensagem,
}) async {
  final digitos = (telefone ?? '').replaceAll(RegExp(r'\D'), '');
  final numero =
      digitos.length >= 10 ? (digitos.startsWith('55') ? digitos : '55$digitos') : '';
  final uri = Uri.parse(
    numero.isEmpty
        ? 'https://wa.me/?text=${Uri.encodeComponent(mensagem)}'
        : 'https://wa.me/$numero?text=${Uri.encodeComponent(mensagem)}',
  );
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Mostra o modal "Enviar comprovante?" logo após qualquer baixa de
/// pagamento (parcela, operação ou cheque) e, se o usuário confirmar,
/// já abre o WhatsApp com [mensagem] pronta para [telefone].
Future<void> confirmarEnviarComprovante({
  required BuildContext context,
  required String? telefone,
  required String mensagem,
}) async {
  if (!context.mounted) return;
  final enviar = await showAppAlertDialog<bool>(
    context: context,
    icon: Icons.chat_bubble_outline_rounded,
    accentColor: AppColors.mint,
    title: 'Enviar comprovante?',
    message: 'Pagamento registrado. Deseja enviar o comprovante com o valor pago e o saldo restante pelo WhatsApp?',
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context, false),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: const Text('Agora não'),
      ),
      FilledButton.icon(
        onPressed: () => Navigator.pop(context, true),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.mint,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        icon: const Icon(Icons.chat, size: 18),
        label: const Text('WhatsApp'),
      ),
    ],
  );
  if (enviar == true) {
    await abrirWhatsappMensagem(telefone: telefone, mensagem: mensagem);
  }
}

/// Mensagem de COMPROVANTE enviada opcionalmente logo após uma baixa de
/// pagamento (parcela, operação ou cheque): valor pago, data e saldo
/// restante — nunca menciona juros/taxas, só o que o cliente precisa
/// saber sobre o próprio pagamento.
String montarMensagemComprovantePagamento({
  required String? clienteNome,
  required String contexto, // ex: 'Parcela 3/12', 'Operação', 'Cheque nº 123'
  required double valorPago,
  double? saldoRestante,
  dynamic dataPagamento,
}) {
  final b = StringBuffer();
  b.writeln('✅ *Comprovante de pagamento*');
  b.writeln(_saudacao(clienteNome));
  b.writeln('Confirmando o pagamento de *$contexto*:');
  b.writeln('');
  b.writeln(_divisor);
  b.writeln('💰 Valor pago: *${_moeda.format(valorPago)}*');
  b.writeln('📅 Data do pagamento: ${formatarDataBr(dataPagamento ?? DateTime.now())}');
  if (saldoRestante != null) {
    b.writeln(saldoRestante > 0.005
        ? '📊 Saldo restante: *${_moeda.format(saldoRestante)}*'
        : '🎉 Saldo quitado — nada mais a pagar!');
  }
  b.writeln(_divisor);
  b.writeln('');
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

// =======================================================================
// Módulo Financeiro (Troca de Conta) — simulação de operação e parcelas
// =======================================================================

const _tiposOperacaoShare = {
  'emprestimo': 'Empréstimo',
  'venda_parcelada': 'Venda Parcelada',
  'troca_cheque': 'Troca de Cheque',
  'outro': 'Operação',
};

/// Mensagem de SIMULAÇÃO montada logo depois de criar uma operação (ou a
/// qualquer momento, a partir dos detalhes dela): mostra valor principal,
/// taxa de juros, valor do juros, valor total, parcelas e datas — tudo
/// que o cliente precisa pra entender a proposta.
String montarMensagemSimulacaoOperacao({
  required String? clienteNome,
  required String tipo,
  required String modalidade, // 'parcelado' | 'somente_juros'
  required double valorPrincipal,
  required double jurosPercentual,
  required String tipoJuros, // 'simples' | 'composto'
  required double multaPercentual,
  required double jurosValor,
  required double valorTotal,
  required int numeroParcelas,
  required double valorParcela,
  required dynamic dataInicial,
  required List<dynamic> datasVencimento,
  // Quanto já foi pago (parcelas inteiras + pagamentos avulsos) até agora.
  // Opcional e por padrão null/0 para não alterar em nada a mensagem
  // enviada logo na criação da operação (quando nunca há pagamento
  // ainda). Quando informado e maior que zero, a mensagem passa a
  // mostrar também o saldo ATUALIZADO (valor total - já pago), em vez
  // de só o valor total fixo original.
  double? totalJaPago,
  // Valor do PRINCIPAL que ainda está em aberto (principal original menos
  // a parte do principal já amortizada pelos pagamentos). Quando
  // informado, a mensagem sempre mostra as DUAS linhas — o principal
  // completo (valorPrincipal, nunca muda) e o principal atualizado — em
  // vez de só uma delas, pra nunca dar a entender que o valor original
  // baixou.
  double? valorPrincipalAtualizado,
}) {
  final b = StringBuffer();
  b.writeln('📋 *Simulação — ${_tiposOperacaoShare[tipo] ?? tipo}*');
  b.writeln(_saudacao(clienteNome));
  b.writeln('');
  b.writeln(_divisor);
  b.writeln('💰 Valor principal (inicial): *${_moeda.format(valorPrincipal)}*');
  if (valorPrincipalAtualizado != null &&
      (valorPrincipalAtualizado - valorPrincipal).abs() > 0.005) {
    b.writeln('💵 Valor principal atualizado: *${_moeda.format(valorPrincipalAtualizado)}*');
  }
  b.writeln('📈 Juros: ${_fmtPct(jurosPercentual)} (${tipoJuros == 'composto' ? 'composto' : 'simples'})');
  if (modalidade == 'somente_juros') {
    b.writeln('🔁 Modalidade: cobrança periódica');
    b.writeln('💳 Valor de cada cobrança: *${_moeda.format(jurosValor)}*');
    b.writeln('📅 Primeira cobrança: ${formatarDataBr(dataInicial)}');
  } else {
    if (totalJaPago != null && totalJaPago > 0.005) {
      final saldoAtualizado = (valorTotal - totalJaPago).clamp(0, double.infinity);
      b.writeln('💵 Valor total do contrato: ${_moeda.format(valorTotal)}');
      b.writeln('✅ Já pago: *${_moeda.format(totalJaPago)}*');
      b.writeln('💵 Saldo atualizado: *${_moeda.format(saldoAtualizado)}*');
    } else {
      b.writeln('💵 Valor total: *${_moeda.format(valorTotal)}*');
    }
    b.writeln('🔢 Parcelas: ${numeroParcelas}x de ${_moeda.format(valorParcela)}');
    b.writeln('📅 1ª parcela: ${formatarDataBr(dataInicial)}');
    if (datasVencimento.isNotEmpty) {
      b.writeln('📅 Última parcela: ${formatarDataBr(datasVencimento.last)}');
    }
  }
  if (multaPercentual > 0) {
    b.writeln('⚠️ Multa por atraso: ${_fmtPct(multaPercentual)}');
  }
  b.writeln(_divisor);
  if (modalidade == 'somente_juros') {
    b.writeln('');
    b.writeln(
        'ℹ️ O principal (${_moeda.format(valorPrincipal)}) fica em aberto e é quitado à parte, quando combinarmos.');
  }
  b.writeln('');
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

/// Mensagem sobre UMA parcela específica, sempre com o contexto completo
/// da operação (principal, juros, valor total) junto — usada tanto para
/// parcelas atrasadas quanto vencendo, em aberto ou já pagas (o texto se
/// adapta ao status real da parcela).
String montarMensagemParcela({
  required String? clienteNome,
  required int numeroParcela,
  int? totalParcelas,
  required double valorParcela,
  required dynamic dataVencimento,
  required String statusReal, // 'pago' | 'atrasado' | 'pendente'
  double? valorPago,
  dynamic dataPagamento,
  // contexto da operação (opcional — nem sempre está disponível na tela)
  String? tipoOperacao,
  double? valorPrincipal,
  // Principal ainda em aberto (principal original - parte já amortizada).
  // Quando informado e diferente do original, mostra a linha extra.
  double? valorPrincipalAtualizado,
  double? jurosPercentual,
  double? valorTotalOperacao,
  double? totalJaRecebido,
  double? totalAReceber,
}) {
  final b = StringBuffer();
  final numeroTxt = totalParcelas != null ? '$numeroParcela/$totalParcelas' : '$numeroParcela';

  switch (statusReal) {
    case 'pago':
      b.writeln('✅ *Comprovante de pagamento*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Confirmando o pagamento da parcela *$numeroTxt*:');
      b.writeln('');
      b.writeln(_divisor);
      b.writeln('💰 Valor pago: *${_moeda.format(valorPago ?? valorParcela)}*');
      if (dataPagamento != null) b.writeln('📅 Pago em: ${formatarDataBr(dataPagamento)}');
      b.writeln('📅 Vencimento original: ${formatarDataBr(dataVencimento)}');
      b.writeln(_divisor);
      break;
    case 'atrasado':
      b.writeln('⚠️ *Parcela em atraso*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Passando para lembrar sobre a parcela *$numeroTxt*, que está em atraso.');
      b.writeln('');
      b.writeln(_divisor);
      b.writeln('💰 Valor: *${_moeda.format(valorParcela)}*');
      b.writeln('📅 Venceu em: ${formatarDataBr(dataVencimento)}');
      b.writeln(_divisor);
      b.writeln('');
      b.writeln('Podemos combinar o pagamento?');
      break;
    default:
      b.writeln('📌 *Parcela em aberto*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Passando informações sobre a parcela *$numeroTxt*.');
      b.writeln('');
      b.writeln(_divisor);
      b.writeln('💰 Valor: *${_moeda.format(valorParcela)}*');
      b.writeln('📅 Vencimento: ${formatarDataBr(dataVencimento)}');
      b.writeln(_divisor);
  }

  if (tipoOperacao != null ||
      valorPrincipal != null ||
      jurosPercentual != null ||
      valorTotalOperacao != null) {
    b.writeln('');
    b.writeln('📎 *Dados da operação*');
    if (valorPrincipal != null) {
      b.writeln('· Valor principal (inicial): ${_moeda.format(valorPrincipal)}');
    }
    if (valorPrincipalAtualizado != null &&
        valorPrincipal != null &&
        (valorPrincipalAtualizado - valorPrincipal).abs() > 0.005) {
      b.writeln('· Valor principal atualizado: ${_moeda.format(valorPrincipalAtualizado)}');
    }
    if (valorTotalOperacao != null) {
      b.writeln('· Valor total da operação: ${_moeda.format(valorTotalOperacao)}');
    }
    if (totalJaRecebido != null) b.writeln('· Já recebido: ${_moeda.format(totalJaRecebido)}');
    if (totalAReceber != null) b.writeln('· Saldo a receber: *${_moeda.format(totalAReceber)}*');
  }
  b.writeln('');
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

/// Mensagem de EXTRATO COMPLETO de uma operação: valor principal inicial,
/// valor principal atualizado, todas as parcelas já pagas (com data e
/// valor de cada uma) e o saldo devedor atualizado — pensada para o
/// cliente pedir "me manda como está minha conta" a qualquer momento,
/// não só um comprovante de um pagamento isolado.
String montarMensagemExtratoOperacao({
  required String? clienteNome,
  required String tipo,
  required double valorPrincipalInicial,
  required double valorPrincipalAtualizado,
  required double jurosPercentual,
  double? valorTotalContrato,
  required double totalJaPago,
  required double saldoAtualizado,
  // Cada item: {'numero': int, 'valor': double, 'dataPagamento': dynamic}
  required List<Map<String, dynamic>> parcelasPagas,
  int? totalParcelas,
}) {
  final b = StringBuffer();
  b.writeln('🧾 *Extrato completo — ${_tiposOperacaoShare[tipo] ?? tipo}*');
  b.writeln(_saudacao(clienteNome));
  b.writeln('');
  b.writeln(_divisor);
  b.writeln('💰 Valor principal (inicial): *${_moeda.format(valorPrincipalInicial)}*');
  b.writeln('💵 Valor principal atualizado: *${_moeda.format(valorPrincipalAtualizado)}*');
  b.writeln('📈 Juros: ${_fmtPct(jurosPercentual)}');
  if (valorTotalContrato != null) {
    b.writeln('💵 Valor total do contrato: ${_moeda.format(valorTotalContrato)}');
  }
  b.writeln(_divisor);

  if (parcelasPagas.isNotEmpty) {
    b.writeln('');
    final tituloQtd = totalParcelas != null
        ? '${parcelasPagas.length}/$totalParcelas'
        : '${parcelasPagas.length}';
    b.writeln('✅ *Parcelas já pagas ($tituloQtd)*');
    for (final p in parcelasPagas) {
      final numero = p['numero'];
      final valor = (p['valor'] as num?)?.toDouble() ?? 0;
      final dataPagamento = p['dataPagamento'];
      final dataTxt =
          dataPagamento != null ? ' — pago em ${formatarDataBr(dataPagamento)}' : '';
      b.writeln('· Parcela $numero: ${_moeda.format(valor)}$dataTxt');
    }
  }

  b.writeln('');
  b.writeln(_divisor);
  b.writeln('✅ Total já pago: *${_moeda.format(totalJaPago)}*');
  b.writeln(saldoAtualizado > 0.005
      ? '📊 Saldo devedor atualizado: *${_moeda.format(saldoAtualizado)}*'
      : '🎉 Operação quitada — nada mais a pagar!');
  b.writeln(_divisor);
  b.writeln('');
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

// =======================================================================
// Módulo Troca Cheque — simulação e status do cheque
// =======================================================================

/// Mensagem de SIMULAÇÃO montada ao cadastrar um cheque novo (ou a partir
/// dos detalhes dele): valor de face, taxa de juros, desconto (valor dos
/// juros descontado), valor líquido e as duas datas.
String montarMensagemSimulacaoCheque({
  required String? clienteNome,
  String? numeroCheque,
  required double valor,
  required double taxaJuros,
  required double desconto,
  required double valorLiquido,
  required dynamic dataEmissao,
  required dynamic dataVencimento,
}) {
  final b = StringBuffer();
  b.writeln('📋 *Simulação de cheque*');
  b.writeln(_saudacao(clienteNome));
  if (numeroCheque != null && numeroCheque.trim().isNotEmpty) {
    b.writeln('Cheque nº $numeroCheque');
  }
  b.writeln('');
  b.writeln(_divisor);
  b.writeln('💰 Valor do cheque: ${_moeda.format(valor)}');
  b.writeln('📈 Taxa de juros: ${_fmtPct(taxaJuros)}');
  b.writeln('➖ Desconto: ${_moeda.format(desconto)}');
  b.writeln('💵 Valor líquido: *${_moeda.format(valorLiquido)}*');
  b.writeln('');
  b.writeln('📅 Emissão: ${formatarDataBr(dataEmissao)}');
  b.writeln('📅 Vencimento: ${formatarDataBr(dataVencimento)}');
  b.writeln('⏳ Prazo: ${prazoChequeLabel(dataEmissao, dataVencimento)}');
  b.writeln(_divisor);
  b.writeln('');
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

/// Mensagem sobre o STATUS de um cheque já cadastrado (pendente, vencendo,
/// atrasado ou pago), sempre com todos os dados importantes do cheque.
String montarMensagemStatusCheque({
  required String? clienteNome,
  String? numeroCheque,
  String? banco,
  required double valor,
  required double taxaJuros,
  required double valorLiquido,
  required dynamic dataEmissao,
  required dynamic dataVencimento,
  dynamic dataPagamento,
  required String statusReal, // 'pendente' | 'atrasado' | 'pago' | 'cancelado'
}) {
  final b = StringBuffer();
  final numTxt = (numeroCheque != null && numeroCheque.trim().isNotEmpty) ? ' nº $numeroCheque' : '';

  switch (statusReal) {
    case 'pago':
      b.writeln('✅ *Comprovante de pagamento — cheque$numTxt*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Confirmando o pagamento do cheque$numTxt:');
      if (dataPagamento != null) {
        b.writeln('');
        b.writeln('📅 Pago em: ${formatarDataBr(dataPagamento)}');
      }
      break;
    case 'atrasado':
      b.writeln('⚠️ *Cheque$numTxt em atraso*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Passando para lembrar sobre o cheque$numTxt, que está em atraso.');
      break;
    case 'cancelado':
      b.writeln('🚫 *Cheque$numTxt cancelado*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Informando que o cheque$numTxt foi cancelado.');
      break;
    default:
      b.writeln('📌 *Cheque$numTxt em aberto*');
      b.writeln(_saudacao(clienteNome));
      b.writeln('Passando informações sobre o cheque$numTxt.');
  }
  b.writeln('');
  b.writeln(_divisor);
  if (banco != null && banco.trim().isNotEmpty) b.writeln('🏦 Banco: $banco');
  b.writeln('💰 Valor: ${_moeda.format(valor)}');
  b.writeln('📈 Taxa de juros: ${_fmtPct(taxaJuros)}');
  b.writeln('💵 Valor líquido: *${_moeda.format(valorLiquido)}*');
  b.writeln('📅 Emissão: ${formatarDataBr(dataEmissao)}');
  b.writeln('📅 Vencimento: ${formatarDataBr(dataVencimento)}');
  b.writeln(_divisor);
  b.writeln('');
  if (statusReal == 'atrasado') {
    b.writeln('Podemos combinar o pagamento?');
    b.writeln('');
  }
  b.writeln('Qualquer dúvida, estou à disposição.');
  b.writeln('Obrigado! 🙏');
  return b.toString();
}

String _fmtPct(double v) {
  // Evita "2.0%" feio — mostra "2%" quando é inteiro, senão 1 casa decimal.
  if (v == v.roundToDouble()) return '${v.toStringAsFixed(0)}%';
  return '${v.toStringAsFixed(1)}%';
}
