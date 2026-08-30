class ClienteFin {
  final int id;
  final String nome;
  final String? cpf;
  final String? telefone;
  final String? email;
  final String? endereco;
  final String? observacoes;
  final int totalOperacoes;
  final int operacoesAtivas;
  final int operacoesAtrasadas;
  final String statusFinanceiro;

  ClienteFin({
    required this.id,
    required this.nome,
    this.cpf,
    this.telefone,
    this.email,
    this.endereco,
    this.observacoes,
    this.totalOperacoes = 0,
    this.operacoesAtivas = 0,
    this.operacoesAtrasadas = 0,
    this.statusFinanceiro = 'neutro',
  });

  factory ClienteFin.fromJson(Map<String, dynamic> j) => ClienteFin(
        id: j['id'],
        nome: j['nome'] ?? '',
        cpf: j['cpf'],
        telefone: j['telefone'],
        email: j['email'],
        endereco: j['endereco'],
        observacoes: j['observacoes'],
        totalOperacoes: int.tryParse('${j['total_operacoes'] ?? 0}') ?? 0,
        operacoesAtivas: int.tryParse('${j['operacoes_ativas'] ?? 0}') ?? 0,
        operacoesAtrasadas: int.tryParse('${j['operacoes_atrasadas'] ?? 0}') ?? 0,
        statusFinanceiro: j['status_financeiro'] ?? 'neutro',
      );

  Map<String, dynamic> toJson() => {
        'nome': nome,
        'cpf': cpf,
        'telefone': telefone,
        'email': email,
        'endereco': endereco,
        'observacoes': observacoes,
      };
}

class Operacao {
  final int id;
  final int clienteId;
  final String? clienteNome;
  final String tipo; // emprestimo | venda_parcelada | outro
  final String? descricao;
  final double valor;
  final double juros;
  final String tipoJuros;
  // Modalidade de cobrança:
  //  'parcelado'     -> principal + juros juntos, divididos em parcelas fixas
  //  'somente_juros' -> só o juro do período é cobrado; o principal fica em
  //                     aberto até o usuário registrar um pagamento dele
  final String modalidade;
  final double multa;
  final int numeroParcelas;
  final int intervaloDias; // 7 | 15 | 30
  final String dataInicial;
  final double valorTotal;
  final double principalPago;
  final double jurosRecebidos;
  final String status; // ativo | quitado

  Operacao({
    required this.id,
    required this.clienteId,
    this.clienteNome,
    required this.tipo,
    this.descricao,
    required this.valor,
    required this.juros,
    this.tipoJuros = 'simples',
    this.modalidade = 'parcelado',
    this.multa = 0,
    required this.numeroParcelas,
    this.intervaloDias = 30,
    required this.dataInicial,
    required this.valorTotal,
    this.principalPago = 0,
    this.jurosRecebidos = 0,
    this.status = 'ativo',
  });

  bool get isSomenteJuros => modalidade == 'somente_juros';

  /// Saldo devedor ATUALIZADO da operação — o `valorTotal` que vem do
  /// backend é o total FIXO combinado na criação e nunca muda, então
  /// mostrá-lo sozinho depois que o cliente já pagou parte (ou parcelas
  /// inteiras) da operação fazia o app continuar exibindo o valor cheio,
  /// como se nada tivesse sido pago ainda.
  ///
  /// Só se aplica à modalidade "parcelado" (que tem uma quantidade exata
  /// de parcelas e, portanto, um total fixo). Na modalidade
  /// "somente_juros" o total não é fixo (é recorrente), então mantemos o
  /// valor cru vindo do backend — essa modalidade já tem seu próprio
  /// card de "Principal em aberto" na tela de detalhes.
  double get saldoDevedor {
    if (modalidade == 'somente_juros') return valorTotal;
    final saldo = valorTotal - principalPago - jurosRecebidos;
    return saldo < 0 ? 0 : saldo;
  }

  factory Operacao.fromJson(Map<String, dynamic> j) => Operacao(
        id: j['id'],
        clienteId: j['cliente_id'],
        clienteNome: j['cliente_nome'],
        tipo: j['tipo'] ?? 'outro',
        descricao: j['descricao'],
        valor: double.tryParse('${j['valor']}') ?? 0,
        juros: double.tryParse('${j['juros']}') ?? 0,
        tipoJuros: j['tipo_juros'] ?? 'simples',
        modalidade: j['modalidade'] == 'somente_juros' ? 'somente_juros' : 'parcelado',
        multa: double.tryParse('${j['multa'] ?? 0}') ?? 0,
        numeroParcelas: int.tryParse('${j['numero_parcelas'] ?? 1}') ?? 1,
        intervaloDias: int.tryParse('${j['intervalo_dias'] ?? 30}') ?? 30,
        dataInicial: j['data_inicial'] ?? '',
        valorTotal: double.tryParse('${j['valor_total'] ?? 0}') ?? 0,
        principalPago: double.tryParse('${j['principal_pago'] ?? 0}') ?? 0,
        jurosRecebidos: double.tryParse('${j['juros_recebidos'] ?? 0}') ?? 0,
        status: j['status'] ?? 'ativo',
      );

  Map<String, dynamic> toJson() => {
        'cliente_id': clienteId,
        'tipo': tipo,
        'descricao': descricao,
        'valor': valor,
        'juros': juros,
        'tipo_juros': tipoJuros,
        'modalidade': modalidade,
        'multa': multa,
        'numero_parcelas': numeroParcelas,
        'intervalo_dias': intervaloDias,
        'data_inicial': dataInicial,
      };
}

/// Resumo financeiro que o backend calcula e devolve dentro de
/// `resumo` na resposta de GET /operacoes/:id — já separa de verdade
/// PRINCIPAL, JUROS, PAGO e A RECEBER (nunca mistura os conceitos).
class ResumoOperacao {
  final double principal;
  final double principalPago;
  final double principalEmAberto;
  final double jurosPercentual;
  final double? jurosTotal; // null na modalidade "somente juros" (é recorrente, sem total fixo)
  final double? proximoJuros; // só preenchido na modalidade "somente juros"
  final double jurosRecebidos;
  final double? jurosAReceber; // null na modalidade "somente juros"
  final double? valorTotal; // null na modalidade "somente juros"
  final double totalRecebido;
  final double totalAReceber;

  ResumoOperacao({
    required this.principal,
    required this.principalPago,
    required this.principalEmAberto,
    required this.jurosPercentual,
    this.jurosTotal,
    this.proximoJuros,
    required this.jurosRecebidos,
    this.jurosAReceber,
    this.valorTotal,
    required this.totalRecebido,
    required this.totalAReceber,
  });

  factory ResumoOperacao.fromJson(Map<String, dynamic> j) => ResumoOperacao(
        principal: double.tryParse('${j['principal'] ?? 0}') ?? 0,
        principalPago: double.tryParse('${j['principal_pago'] ?? 0}') ?? 0,
        principalEmAberto: double.tryParse('${j['principal_em_aberto'] ?? 0}') ?? 0,
        jurosPercentual: double.tryParse('${j['juros_percentual'] ?? 0}') ?? 0,
        jurosTotal: j['juros_total'] != null ? double.tryParse('${j['juros_total']}') : null,
        proximoJuros: j['proximo_juros'] != null ? double.tryParse('${j['proximo_juros']}') : null,
        jurosRecebidos: double.tryParse('${j['juros_recebidos'] ?? 0}') ?? 0,
        jurosAReceber: j['juros_a_receber'] != null ? double.tryParse('${j['juros_a_receber']}') : null,
        valorTotal: j['valor_total'] != null ? double.tryParse('${j['valor_total']}') : null,
        totalRecebido: double.tryParse('${j['total_recebido'] ?? 0}') ?? 0,
        totalAReceber: double.tryParse('${j['total_a_receber'] ?? 0}') ?? 0,
      );
}

class Parcela {
  final int id;
  final int operacaoId;
  final String? clienteNome;
  final String? clienteTelefone;
  final int numero;
  final double valor;
  final String dataVencimento;
  final String? dataPagamento;
  final double? valorPago;
  final String status; // pendente | pago | atrasado

  Parcela({
    required this.id,
    required this.operacaoId,
    this.clienteNome,
    this.clienteTelefone,
    required this.numero,
    required this.valor,
    required this.dataVencimento,
    this.dataPagamento,
    this.valorPago,
    required this.status,
  });

  factory Parcela.fromJson(Map<String, dynamic> j) => Parcela(
        id: j['id'],
        operacaoId: j['operacao_id'],
        clienteNome: j['cliente_nome'],
        clienteTelefone: j['cliente_telefone'] ?? j['telefone'],
        numero: j['numero'] ?? 0,
        valor: double.tryParse('${j['valor']}') ?? 0,
        dataVencimento: j['data_vencimento'] ?? '',
        dataPagamento: j['data_pagamento'],
        valorPago: j['valor_pago'] != null ? double.tryParse('${j['valor_pago']}') : null,
        status: j['status'] ?? 'pendente',
      );

  /// Indica, em tempo real (comparando com a data de hoje no aparelho do
  /// usuário), se a parcela está atrasada — não depende só do campo
  /// `status` vindo do backend, que normalmente só é recalculado lá
  /// quando alguma operação é salva/editada. Assim uma parcela vencida
  /// aparece como atrasada assim que a tela é aberta, sem precisar de
  /// nenhuma edição/salvamento antes.
  bool get estaAtrasada {
    if (status == 'pago') return false;
    try {
      final soData =
          dataVencimento.length >= 10 ? dataVencimento.substring(0, 10) : dataVencimento;
      final partes = soData.split('-');
      if (partes.length != 3) return status == 'atrasado';
      final data = DateTime(int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
      final hoje = DateTime.now();
      final hojeSoData = DateTime(hoje.year, hoje.month, hoje.day);
      return data.isBefore(hojeSoData);
    } catch (_) {
      return status == 'atrasado';
    }
  }

  /// Status "de verdade", já considerando a checagem de atraso em tempo
  /// real acima (pago/atrasado/pendente).
  String get statusReal {
    if (status == 'pago') return 'pago';
    return estaAtrasada ? 'atrasado' : 'pendente';
  }
}

class ResumoDashboardFin {
  final double totalAReceber;
  final double recebidoMes;
  final double emAtraso;
  final double vencendoHojeTotal;
  final int vencendoHojeQtd;
  final double proximos7Total;
  final int proximos7Qtd;
  final double lucroMensal;
  final double inadimplenciaPercentual;
  final double totalEmprestado;
  final double totalVendido;

  ResumoDashboardFin({
    this.totalAReceber = 0,
    this.recebidoMes = 0,
    this.emAtraso = 0,
    this.vencendoHojeTotal = 0,
    this.vencendoHojeQtd = 0,
    this.proximos7Total = 0,
    this.proximos7Qtd = 0,
    this.lucroMensal = 0,
    this.inadimplenciaPercentual = 0,
    this.totalEmprestado = 0,
    this.totalVendido = 0,
  });

  factory ResumoDashboardFin.fromJson(Map<String, dynamic> j) => ResumoDashboardFin(
        totalAReceber: double.tryParse('${j['total_a_receber'] ?? 0}') ?? 0,
        recebidoMes: double.tryParse('${j['recebido_mes'] ?? 0}') ?? 0,
        emAtraso: double.tryParse('${j['em_atraso'] ?? 0}') ?? 0,
        vencendoHojeTotal:
            double.tryParse('${j['vencendo_hoje']?['total'] ?? 0}') ?? 0,
        vencendoHojeQtd: int.tryParse('${j['vencendo_hoje']?['quantidade'] ?? 0}') ?? 0,
        proximos7Total:
            double.tryParse('${j['proximos_7_dias']?['total'] ?? 0}') ?? 0,
        proximos7Qtd: int.tryParse('${j['proximos_7_dias']?['quantidade'] ?? 0}') ?? 0,
        lucroMensal: double.tryParse('${j['lucro_mensal'] ?? 0}') ?? 0,
        inadimplenciaPercentual:
            double.tryParse('${j['inadimplencia_percentual'] ?? 0}') ?? 0,
        totalEmprestado: double.tryParse('${j['total_emprestado'] ?? 0}') ?? 0,
        totalVendido: double.tryParse('${j['total_vendido'] ?? 0}') ?? 0,
      );
}
