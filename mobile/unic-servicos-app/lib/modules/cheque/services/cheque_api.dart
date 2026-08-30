import '../../../core/api_client.dart';
import '../../../core/app_config.dart';
import '../../../core/notification_service.dart';
import '../../../shared/refresh_bus.dart';
import '../models/cheque_models.dart';

/// Espelha 1:1 as rotas de unicservicos.online/backend/routes/*.js
///
/// Este módulo NÃO tem autenticação própria: no sistema real, o backend
/// expõe /api/auth/login e /api/auth/registrar (routes/auth.js), mas o
/// front-end deste módulo nunca os chama — a página de entrada
/// (public/index.html) só decodifica o token JWT recebido por URL do
/// Sistema Financeiro e usa esse mesmo token aqui. Por isso o app usa o
/// token compartilhado (ver TokenStorage) e nem chega a expor
/// login/registrar deste módulo.
class ChequeApi {
  final ApiClient _api = ApiClient(AppModule.cheque);

  // ---- clientes.js ----
  Future<List<ClienteCheque>> listarClientes({String? busca}) async {
    final data = await _api
        .get('/clientes', query: busca != null ? {'busca': busca} : null);
    return (data as List).map((e) => ClienteCheque.fromJson(e)).toList();
  }

  Future<ClienteCheque> buscarCliente(int id) async {
    final data = await _api.get('/clientes/$id');
    return ClienteCheque.fromJson(data);
  }

  Future<int> criarCliente(ClienteCheque c) async {
    final data = await _api.post('/clientes', data: c.toJson());
    DataRefreshBus.instance.notify();
    // Nunca deixe uma falha ao INTERPRETAR a resposta derrubar um cadastro
    // que JÁ FOI SALVO no banco — o POST já teve sucesso (linha inserida)
    // antes mesmo de chegarmos aqui. `int.parse('${data['id']}')` quebra
    // se o id vier como "57.0" em vez de "57" (num com casas decimais,
    // dependendo de como a resposta é serializada) e essa exceção derrubava
    // o cadastro inteiro na tela, mesmo com o cliente já criado no banco.
    // `num.tryParse` aceita os dois formatos, com um fallback seguro que
    // NUNCA lança exceção depois que o POST já teve sucesso.
    try {
      final idBruto = data is Map ? data['id'] : null;
      return num.tryParse('$idBruto')?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> atualizarCliente(int id, ClienteCheque c) async {
    await _api.put('/clientes/$id', data: c.toJson());
    DataRefreshBus.instance.notify();
  }

  Future<void> removerCliente(int id) async {
    await _api.delete('/clientes/$id');
    DataRefreshBus.instance.notify();
  }

  // ---- cheques.js ----
  Future<Map<String, dynamic>> simularCheque({
    required double valor,
    required double taxaJuros,
    required String dataEmissao,
    required String dataVencimento,
  }) {
    return _api.post('/cheques/simular', data: {
      'valor': valor,
      'taxa_juros': taxaJuros,
      'data_emissao': dataEmissao,
      'data_vencimento': dataVencimento,
    }).then((d) => Map<String, dynamic>.from(d));
  }

  Future<List<Cheque>> listarCheques({
    String? status,
    int? clienteId,
    String? banco,
    String? busca,
    String? dataInicio,
    String? dataFim,
  }) async {
    final query = <String, dynamic>{};
    if (status != null) query['status'] = status;
    if (clienteId != null) query['cliente_id'] = clienteId;
    if (banco != null) query['banco'] = banco;
    if (busca != null) query['busca'] = busca;
    if (dataInicio != null) query['data_inicio'] = dataInicio;
    if (dataFim != null) query['data_fim'] = dataFim;
    final data = await _api.get('/cheques', query: query);
    return (data as List).map((e) => Cheque.fromJson(e)).toList();
  }

  Future<List<Cheque>> alertasVencimento({int dias = 5}) async {
    final data = await _api.get('/cheques/alertas/vencimento', query: {'dias': dias});
    return (data as List).map((e) => Cheque.fromJson(e)).toList();
  }

  Future<Map<String, dynamic>> buscarCheque(int id) async {
    final data = await _api.get('/cheques/$id');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> criarCheque(Cheque c) async {
    final data = await _api.post('/cheques', data: c.toJson());
    DataRefreshBus.instance.notify();
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> atualizarCheque(int id, Cheque c) async {
    final data = await _api.put('/cheques/$id', data: c.toJson());
    DataRefreshBus.instance.notify();
    return Map<String, dynamic>.from(data);
  }

  Future<void> atualizarStatusCheque(int id, String status) async {
    await _api.patch('/cheques/$id/status', data: {'status': status});
    // Igual ao FinanceiroApi.pagarParcela: só cancela a notificação depois
    // que o backend confirmar a mudança de status (pago/cancelado). Se o
    // cheque voltar a ficar pendente/atrasado, a próxima sincronização
    // (tela de Perfil, login, retomada do app) recria o aviso sozinha.
    if (status == 'pago' || status == 'cancelado') {
      await NotificationService.instance.cancelarCheque(id);
    }
    DataRefreshBus.instance.notify();
  }

  Future<void> removerCheque(int id) async {
    await _api.delete('/cheques/$id');
    DataRefreshBus.instance.notify();
  }

  // ---- dashboard.js ----
  Future<ResumoDashboardCheque> resumoDashboard() async {
    final data = await _api.get('/dashboard/resumo');
    return ResumoDashboardCheque.fromJson(data);
  }

  Future<List<dynamic>> graficoStatus() async =>
      await _api.get('/dashboard/grafico-status') as List<dynamic>;

  Future<List<dynamic>> graficoMensal() async =>
      await _api.get('/dashboard/grafico-mensal') as List<dynamic>;

  // ---- relatorios.js ----
  Future<List<dynamic>> relatorioPorCliente() async =>
      await _api.get('/relatorios/por-cliente') as List<dynamic>;

  Future<List<dynamic>> relatorioPorBanco() async =>
      await _api.get('/relatorios/por-banco') as List<dynamic>;

  Future<Map<String, dynamic>> relatorioPorPeriodo(
      String inicio, String fim) async {
    final data = await _api
        .get('/relatorios/periodo', query: {'inicio': inicio, 'fim': fim});
    return Map<String, dynamic>.from(data);
  }

  // ---- backup.js ----
  Future<Map<String, dynamic>> exportarBackup() async {
    final data = await _api.get('/backup/exportar');
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> restaurarBackup(
      List<dynamic> clientes, List<dynamic> cheques) async {
    final data = await _api.post('/backup/restaurar',
        data: {'clientes': clientes, 'cheques': cheques});
    DataRefreshBus.instance.notify();
    return Map<String, dynamic>.from(data);
  }
}
