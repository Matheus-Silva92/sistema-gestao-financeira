import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../core/notification_service.dart';
import '../core/token_storage.dart';
import '../modules/cheque/services/cheque_api.dart';
import '../modules/financeiro/services/financeiro_api.dart';

/// Sessão única do app. Espelha frontend/auth.js do Sistema Financeiro:
/// existe UM login para o sistema inteiro (feito sempre contra o backend
/// do Sistema Financeiro), reaproveitado pelo módulo Troca Cheque Fácil.
class AppAuthProvider extends ChangeNotifier {
  final FinanceiroApi api = FinanceiroApi();
  final ChequeApi _chequeApi = ChequeApi();

  bool autenticado = false;
  bool carregando = true;
  Map<String, dynamic>? usuario;

  AppAuthProvider() {
    _restaurarSessao();
  }

  Future<void> _restaurarSessao() async {
    final token = await TokenStorage.getToken();
    final userJson = await TokenStorage.getUserJson();
    autenticado = token != null && token.isNotEmpty;
    if (userJson != null) {
      try {
        usuario = Map<String, dynamic>.from(jsonDecode(userJson));
      } catch (_) {
        usuario = null;
      }
    }
    carregando = false;
    notifyListeners();
    // Só sincroniza parcelas/notificações DEPOIS de saber qual usuário está
    // autenticado (sessão restaurada), nunca antes.
    if (autenticado) await _sincronizarNotificacoes();
  }

  Future<void> _aplicarSessao(Map<String, dynamic> data) async {
    usuario = Map<String, dynamic>.from(data['usuario'] ?? {});
    await TokenStorage.saveUserJson(jsonEncode(usuario));
    autenticado = true;
    notifyListeners();
    await _sincronizarNotificacoes();
  }

  /// Cria/atualiza notificações de parcelas E cheques pendentes/vencidos, e
  /// cancela as de contas já pagas ou que não existem mais. Seguro para
  /// chamar repetidamente (login, restaurar sessão, voltar ao primeiro
  /// plano). As duas sincronizações são independentes: uma falhar (ex:
  /// backend do Troca Cheque fora do ar) nunca impede a outra de rodar.
  Future<void> _sincronizarNotificacoes() async {
    try {
      await NotificationService.instance.solicitarPermissaoSeNecessario();
    } catch (_) {}
    try {
      final parcelas = await api.listarParcelas();
      await NotificationService.instance.sincronizarParcelas(parcelas);
    } catch (_) {
      // Falha de rede/sincronização aqui nunca pode derrubar o app nem
      // apagar dados já carregados na sessão.
    }
    try {
      final cheques = await _chequeApi.listarCheques();
      await NotificationService.instance.sincronizarCheques(cheques);
    } catch (_) {
      // Mesmo raciocínio acima, para o módulo Troca Cheque Fácil.
    }
  }

  /// Chamado quando o app volta para primeiro plano: verifica no backend
  /// se algo mudou (pagamento feito pelo site, parcela excluída, etc.).
  Future<void> ressincronizarNotificacoes() async {
    if (autenticado) await _sincronizarNotificacoes();
  }

  Future<void> login(String email, String senha) async {
    final data = await api.login(email, senha);
    await _aplicarSessao(data);
  }

  Future<void> registrar(String nome, String email, String senha) async {
    final data = await api.registrar(nome, email, senha);
    await _aplicarSessao(data);
  }

  /// [modo] 'login' ou 'cadastro' — mesma semântica do backend
  /// (authController.google).
  Future<void> loginComGoogle(String idToken, {required String modo}) async {
    final data = await api.loginComGoogle(idToken, modo: modo);
    await _aplicarSessao(data);
  }

  Future<void> logout() async {
    await api.logout();
    autenticado = false;
    usuario = null;
    await NotificationService.instance.cancelarTodas();
    notifyListeners();
  }

  String get primeiroNome {
    final nome = usuario?['nome'] as String?;
    if (nome == null || nome.trim().isEmpty) return 'Usuário';
    return nome.trim().split(' ').first;
  }
}
