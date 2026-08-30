import '../../../core/api_client.dart';
import '../../../core/app_config.dart';
import '../../../core/notification_service.dart';
import '../../../core/token_storage.dart';
import '../../../shared/refresh_bus.dart';
import '../models/financeiro_models.dart';

/// Espelha 1:1 as rotas de sistema-financeiro/backend/routes/*.js
class FinanceiroApi {
  final ApiClient _api = ApiClient(AppModule.financeiro);

  // ---- authRoutes.js ----
  // Esta é a ÚNICA autenticação do sistema inteiro (dono do login,
  // cadastro e login com Google). O módulo Troca Cheque Fácil não tem
  // rotas de auth próprias usadas pelo app — ele reaproveita este mesmo
  // token, exatamente como no site (ver AppConfig e index.html do módulo
  // Troca Cheque Fácil, que só decodifica o token recebido por URL).
  Future<Map<String, dynamic>> login(String email, String senha) async {
    final data =
        await _api.post('/auth/login', data: {'email': email, 'senha': senha});
    await TokenStorage.saveToken(data['token']);
    return data;
  }

  Future<Map<String, dynamic>> registrar(
      String nome, String email, String senha) async {
    final data = await _api.post('/auth/registrar',
        data: {'nome': nome, 'email': email, 'senha': senha});
    await TokenStorage.saveToken(data['token']);
    return data;
  }

  /// Login/cadastro com Google. [modo] é 'login' ou 'cadastro', exatamente
  /// como em authController.google no backend:
  /// - modo 'login': só entra se a conta já existir (senão erro 404 com
  ///   `conta_nao_encontrada: true`).
  /// - modo 'cadastro': cria a conta se não existir, ou loga se já existir.
  Future<Map<String, dynamic>> loginComGoogle(String idToken,
      {required String modo}) async {
    final data = await _api
        .post('/auth/google', data: {'credential': idToken, 'modo': modo});
    await TokenStorage.saveToken(data['token']);
    return data;
  }

  Future<Map<String, dynamic>> esqueciSenha(String email) async {
    final data = await _api.post('/auth/esqueci-senha', data: {'email': email});
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> redefinirSenha(String token, String senha) async {
    final data =
        await _api.post('/auth/redefinir-senha', data: {'token': token, 'senha': senha});
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> me() async {
    final data = await _api.get('/auth/me');
    return Map<String, dynamic>.from(data);
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout');
    } catch (_) {
      // logout é stateless no backend; ignora falha de rede aqui
    }
    await TokenStorage.clear();
  }

  // ---- clienteRoutes.js ----
  Future<List<ClienteFin>> listarClientes() async {
    final data = await _api.get('/clientes');
    return (data as List).map((e) => ClienteFin.fromJson(e)).toList();
  }

  Future<ClienteFin> buscarCliente(int id) async {
    final data = await _api.get('/clientes/$id');
    return ClienteFin.fromJson(data);
  }

  Future<Map<String, dynamic>> historicoCliente(int id) async {
    final data = await _api.get('/clientes/$id/historico');
    return Map<String, dynamic>.from(data);
  }

  Future<int> criarCliente(ClienteFin c) async {
    final data = await _api.post('/clientes', data: c.toJson());
    DataRefreshBus.instance.notify();
    return data['id'];
  }

  Future<void> atualizarCliente(int id, ClienteFin c) async {
    await _api.put('/clientes/$id', data: c.toJson());
    DataRefreshBus.instance.notify();
  }

  Future<void> removerCliente(int id) async {
    await _api.delete('/clientes/$id');
    DataRefreshBus.instance.notify();
  }

  // ---- operacaoRoutes.js ----
  Future<List<Operacao>> listarOperacoes() async {
    final data = await _api.get('/operacoes');
    return (data as List).map((e) => Operacao.fromJson(e)).toList();
  }

  Future<Map<String, dynamic>> buscarOperacao(int id) async {
    final data = await _api.get('/operacoes/$id');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> criarOperacao(Operacao o) async {
    final data = await _api.post('/operacoes', data: o.toJson());
    DataRefreshBus.instance.notify();
    return Map<String, dynamic>.from(data);
  }

  Future<void> atualizarOperacao(int id, Map<String, dynamic> body) async {
    await _api.put('/operacoes/$id', data: body);
    DataRefreshBus.instance.notify();
  }

  Future<void> atualizarStatusOperacao(int id, String status) async {
    await _api.put('/operacoes/$id/status', data: {'status': status});
    DataRefreshBus.instance.notify();
  }

  Future<void> removerOperacao(int id) async {
    await _api.delete('/operacoes/$id');
    DataRefreshBus.instance.notify();
  }

  /// Registra um pagamento direto na OPERAÇÃO (sem precisar de uma parcela
  /// específica): só juros, só principal, ou os dois juntos (misto). Usa o
  /// endpoint novo POST /operacoes/:id/pagamentos.
  Future<Map<String, dynamic>> registrarPagamentoOperacao(
    int operacaoId, {
    required double valorJuros,
    required double valorPrincipal,
    String? dataPagamento,
    String formaPagamento = 'dinheiro',
    String? observacao,
  }) async {
    final data = await _api.post('/operacoes/$operacaoId/pagamentos', data: {
      'valor_juros': valorJuros,
      'valor_principal': valorPrincipal,
      'data_pagamento': dataPagamento,
      'forma_pagamento': formaPagamento,
      'observacao': observacao,
    });
    DataRefreshBus.instance.notify();
    return Map<String, dynamic>.from(data);
  }

  /// Histórico de pagamentos (de parcela + avulsos) de uma operação.
  Future<List<Map<String, dynamic>>> historicoPagamentosOperacao(int operacaoId) async {
    final data = await _api.get('/operacoes/$operacaoId/pagamentos');
    return (data as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // ---- parcelaRoutes.js ----
  Future<List<Parcela>> listarParcelas() async {
    final data = await _api.get('/parcelas');
    return (data as List).map((e) => Parcela.fromJson(e)).toList();
  }

  Future<List<Parcela>> parcelasAtrasadas() async {
    final data = await _api.get('/parcelas/atrasadas');
    return (data as List).map((e) => Parcela.fromJson(e)).toList();
  }

  Future<List<Parcela>> parcelasHoje() async {
    final data = await _api.get('/parcelas/hoje');
    return (data as List).map((e) => Parcela.fromJson(e)).toList();
  }

  Future<List<Parcela>> parcelasProximos7() async {
    final data = await _api.get('/parcelas/proximos7');
    return (data as List).map((e) => Parcela.fromJson(e)).toList();
  }

  Future<void> pagarParcela(int id,
      {required double valorPago,
      String formaPagamento = 'dinheiro',
      String? observacao,
      double valorPrincipalExtra = 0}) async {
    // Se a linha abaixo lançar (API offline, erro, etc.), a execução para
    // aqui e a notificação da parcela NÃO é cancelada — só chegamos a
    // cancelá-la depois que o backend responde com sucesso.
    await _api.put('/parcelas/$id/pagar', data: {
      'valor_pago': valorPago,
      'forma_pagamento': formaPagamento,
      'observacao': observacao,
      'valor_principal_extra': valorPrincipalExtra,
    });
    await NotificationService.instance.cancelarParcela(id);
    DataRefreshBus.instance.notify();
  }

  // ---- dashboardRoutes.js ----
  Future<ResumoDashboardFin> resumoDashboard() async {
    final data = await _api.get('/dashboard/resumo');
    return ResumoDashboardFin.fromJson(data);
  }

  Future<List<dynamic>> graficoReceita() async =>
      await _api.get('/dashboard/grafico-receita') as List<dynamic>;

  Future<List<dynamic>> graficoTipo() async =>
      await _api.get('/dashboard/grafico-tipo') as List<dynamic>;

  Future<int> totalClientes() async {
    final data = await _api.get('/dashboard/total-clientes');
    return data['total'] ?? 0;
  }

  Future<List<dynamic>> topDevedores() async =>
      await _api.get('/dashboard/top-devedores') as List<dynamic>;

  Future<List<dynamic>> topAtrasados() async =>
      await _api.get('/dashboard/top-atrasados') as List<dynamic>;

  Future<List<dynamic>> contasVencidas() async =>
      await _api.get('/dashboard/contas-vencidas') as List<dynamic>;

  Future<List<dynamic>> contasAVencer() async =>
      await _api.get('/dashboard/contas-a-vencer') as List<dynamic>;

  Future<List<dynamic>> contasHoje() async =>
      await _api.get('/dashboard/contas-hoje') as List<dynamic>;

  // ---- anotacaoRoutes.js ----
  Future<List<dynamic>> anotacoesPorCliente(int clienteId) async =>
      await _api.get('/anotacoes/cliente/$clienteId') as List<dynamic>;

  Future<void> criarAnotacao(int clienteId, String texto) async {
    await _api.post('/anotacoes', data: {'cliente_id': clienteId, 'texto': texto});
    DataRefreshBus.instance.notify();
  }

  Future<void> removerAnotacao(int id) async {
    await _api.delete('/anotacoes/$id');
    DataRefreshBus.instance.notify();
  }

  // ---- relatorioRoutes.js ----
  Future<Map<String, dynamic>> relatorioPorCliente(int id) async {
    final data = await _api.get('/relatorios/cliente/$id');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> relatorioPorPeriodo(String inicio, String fim) async {
    final data = await _api
        .get('/relatorios/periodo', query: {'inicio': inicio, 'fim': fim});
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> relatorioLucro() async {
    final data = await _api.get('/relatorios/lucro');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> relatorioInadimplencia() async {
    final data = await _api.get('/relatorios/inadimplencia');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> exportarJson() async {
    final data = await _api.get('/relatorios/exportar/json');
    return Map<String, dynamic>.from(data);
  }

  // ---- perfilRoutes.js ----
  Future<Map<String, dynamic>> obterPerfil() async {
    final data = await _api.get('/perfil');
    return Map<String, dynamic>.from(data);
  }

  Future<void> atualizarPerfil(Map<String, dynamic> body) =>
      _api.put('/perfil', data: body);

  Future<void> alterarSenha(String senhaAtual, String novaSenha) => _api.put(
      '/perfil/senha',
      data: {'senha_atual': senhaAtual, 'nova_senha': novaSenha});
}
