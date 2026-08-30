/// Configuração central do app.
///
/// Os dois módulos são servidos pelos MESMOS backends Node/Express já
/// publicados na VPS (aaPanel). Estas URLs foram extraídas literalmente
/// do código-fonte enviado:
///   - frontend/auth.js  → const AUTH_API = 'https://fluxo.unicservicos.online/api'
///   - public/js/api.js  → const API_BASE = 'https://unicservicos.online/tcf-api/api'
///
/// IMPORTANTE (arquitetura real do sistema, confirmada em index.html do
/// módulo Troca Cheque Fácil e em auth.js do Sistema Financeiro):
/// Existe UM ÚNICO login para o sistema inteiro — feito pelo backend do
/// Sistema Financeiro (fluxo.unicservicos.online). O módulo Troca Cheque
/// Fácil NÃO tem tela de login própria: ele recebe o MESMO token JWT (via
/// `?token=` na URL, no site web) e usa esse token para chamar sua própria
/// API. Por isso o app usa um único AuthProvider/token compartilhado pelos
/// dois módulos.
class AppConfig {
  AppConfig._();

  /// Sistema Financeiro (TrocaContas) — dono da autenticação de todo o sistema.
  /// Rotas: /api/auth/*, /api/clientes, /api/operacoes, /api/parcelas,
  ///        /api/dashboard, /api/anotacoes, /api/relatorios, /api/perfil,
  ///        /api/planos, /api/pagamentos
  static const String financeiroBaseUrl = 'https://fluxo.unicservicos.online/api';

  /// Troca Cheque Fácil — usa o MESMO token JWT emitido pelo login acima.
  /// Rotas: /api/clientes, /api/cheques, /api/dashboard, /api/relatorios,
  ///        /api/backup
  static const String chequeBaseUrl = 'https://unicservicos.online/tcf-api/api';

  /// Client ID OAuth do Google usado no botão "Continuar com Google"
  /// (extraído de frontend/auth.js — é um Client ID de OAuth do Google,
  /// que é público por natureza, não um segredo).
  /// Este é o WEB client ID; o backend valida o idToken usando este mesmo
  /// audience, então o app Flutter precisa usá-lo como `serverClientId`
  /// no google_sign_in para que o idToken gerado seja aceito pelo backend.
  static const String googleClientId =
      '978312502398-llllo7jqk2efpe65hl0uucf4m1cq3qgu.apps.googleusercontent.com';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);
}

enum AppModule { cheque, financeiro }
