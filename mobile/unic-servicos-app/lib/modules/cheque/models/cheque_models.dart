import '../../../shared/formatters.dart' show diasEntreDatas;

class ClienteCheque {
  final int id;
  final String nome;
  final String? cpfCnpj;
  final String? telefone;
  final String? email;
  final String? observacoes;
  final int totalCheques;
  final int chequesAtivos;
  final int chequesAtrasados;
  final String statusFinanceiro; // em_dia | atrasado | neutro

  ClienteCheque({
    required this.id,
    required this.nome,
    this.cpfCnpj,
    this.telefone,
    this.email,
    this.observacoes,
    this.totalCheques = 0,
    this.chequesAtivos = 0,
    this.chequesAtrasados = 0,
    this.statusFinanceiro = 'neutro',
  });

  factory ClienteCheque.fromJson(Map<String, dynamic> j) => ClienteCheque(
        // `int.tryParse('${...}')` em vez de cast direto: o backend pode
        // devolver o id como número ou como String (dependendo da
        // configuração do driver do banco para colunas BIGINT/AUTO_INCREMENT).
        // Um cast direto (`j['id'] as int`) quebra com erro de tipo assim
        // que o backend muda esse comportamento — foi exatamente essa a
        // causa raiz do cadastro de clientes parando de funcionar.
        id: int.tryParse('${j['id']}') ?? 0,
        nome: j['nome'] ?? '',
        // Coluna real no banco é `cpf` (não `cpf_cnpj`).
        cpfCnpj: j['cpf'],
        telefone: j['telefone'],
        email: j['email'],
        observacoes: j['observacoes'],
        totalCheques: int.tryParse('${j['total_cheques'] ?? 0}') ?? 0,
        chequesAtivos: int.tryParse('${j['cheques_ativos'] ?? 0}') ?? 0,
        chequesAtrasados: int.tryParse('${j['cheques_atrasados'] ?? 0}') ?? 0,
        statusFinanceiro: j['status_financeiro'] ?? 'neutro',
      );

  Map<String, dynamic> toJson() => {
        'nome': nome,
        // Coluna real no banco é `cpf` (não `cpf_cnpj`).
        'cpf': cpfCnpj,
        'telefone': telefone,
        'email': email,
        'observacoes': observacoes,
      };
}

class Cheque {
  final int id;
  final int clienteId;
  final String? clienteNome;
  final String? clienteTelefone;
  final String? numeroCheque;
  final String? banco;
  final String? agencia;
  final String? conta;
  final double valor;
  final double taxaJuros;
  final String dataEmissao;
  final String dataVencimento;
  final String? dataPagamento;
  final double valorLiquido;
  final String status; // pendente | pago | atrasado | cancelado
  final String? observacoes;

  Cheque({
    required this.id,
    required this.clienteId,
    this.clienteNome,
    this.clienteTelefone,
    this.numeroCheque,
    this.banco,
    this.agencia,
    this.conta,
    required this.valor,
    required this.taxaJuros,
    required this.dataEmissao,
    required this.dataVencimento,
    this.dataPagamento,
    required this.valorLiquido,
    required this.status,
    this.observacoes,
  });

  factory Cheque.fromJson(Map<String, dynamic> j) => Cheque(
        // Mesmo motivo do ClienteCheque.fromJson acima: nunca fazer cast
        // direto de id vindo do backend, sempre `int.tryParse`.
        id: int.tryParse('${j['id']}') ?? 0,
        clienteId: int.tryParse('${j['cliente_id']}') ?? 0,
        clienteNome: j['cliente_nome'],
        clienteTelefone: j['cliente_telefone'],
        numeroCheque: j['numero_cheque'],
        banco: j['banco'],
        agencia: j['agencia'],
        conta: j['conta'],
        valor: double.tryParse('${j['valor']}') ?? 0,
        taxaJuros: double.tryParse('${j['taxa_juros']}') ?? 0,
        dataEmissao: j['data_emissao'] ?? '',
        dataVencimento: j['data_vencimento'] ?? '',
        dataPagamento: j['data_pagamento'],
        valorLiquido: double.tryParse('${j['valor_liquido']}') ?? 0,
        status: j['status'] ?? 'pendente',
        observacoes: j['observacoes'],
      );

  Map<String, dynamic> toJson() => {
        'cliente_id': clienteId,
        'numero_cheque': numeroCheque,
        'valor': valor,
        'taxa_juros': taxaJuros,
        'data_emissao': dataEmissao,
        'data_vencimento': dataVencimento,
        'observacoes': observacoes,
      };

  /// Indica, em tempo real (comparando com a data de hoje no aparelho do
  /// usuário), se o cheque está atrasado — mesmo raciocínio usado em
  /// `Parcela.estaAtrasada` no módulo financeiro: não depende só do `status`
  /// vindo do backend (que só é recalculado lá quando a lista é buscada).
  bool get estaAtrasada {
    if (status == 'pago' || status == 'cancelado') return false;
    try {
      final soData = dataVencimento.length >= 10
          ? dataVencimento.substring(0, 10)
          : dataVencimento;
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

  /// Status "de verdade", já considerando a checagem de atraso em tempo real.
  String get statusReal {
    if (status == 'pago' || status == 'cancelado') return status;
    return estaAtrasada ? 'atrasado' : 'pendente';
  }

  /// Quantos dias vão da EMISSÃO até o VENCIMENTO do cheque — o "prazo"
  /// do cheque, exibido no card da listagem.
  int get diasAteVencimento => diasEntreDatas(dataEmissao, dataVencimento);
}

class ResumoDashboardCheque {
  final double aReceber;
  final double totalRecebido;
  final double lucroRealizado;
  final double lucroProjetado;
  final double totalAtrasado;
  final int qtdPendente;
  final int qtdPago;
  final int qtdAtrasado;
  final int qtdTotal;
  final int totalClientes;

  ResumoDashboardCheque({
    this.aReceber = 0,
    this.totalRecebido = 0,
    this.lucroRealizado = 0,
    this.lucroProjetado = 0,
    this.totalAtrasado = 0,
    this.qtdPendente = 0,
    this.qtdPago = 0,
    this.qtdAtrasado = 0,
    this.qtdTotal = 0,
    this.totalClientes = 0,
  });

  factory ResumoDashboardCheque.fromJson(Map<String, dynamic> j) =>
      ResumoDashboardCheque(
        aReceber: double.tryParse('${j['a_receber'] ?? 0}') ?? 0,
        totalRecebido: double.tryParse('${j['total_recebido'] ?? 0}') ?? 0,
        lucroRealizado: double.tryParse('${j['lucro_realizado'] ?? 0}') ?? 0,
        lucroProjetado: double.tryParse('${j['lucro_projetado'] ?? 0}') ?? 0,
        totalAtrasado: double.tryParse('${j['total_atrasado'] ?? 0}') ?? 0,
        qtdPendente: int.tryParse('${j['qtd_pendente'] ?? 0}') ?? 0,
        qtdPago: int.tryParse('${j['qtd_pago'] ?? 0}') ?? 0,
        qtdAtrasado: int.tryParse('${j['qtd_atrasado'] ?? 0}') ?? 0,
        qtdTotal: int.tryParse('${j['qtd_total'] ?? 0}') ?? 0,
        totalClientes: int.tryParse('${j['total_clientes'] ?? 0}') ?? 0,
      );
}
