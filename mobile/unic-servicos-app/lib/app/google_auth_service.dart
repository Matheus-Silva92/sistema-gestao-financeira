import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../core/app_config.dart';

/// Erro do login nativo com Google, com o código original do SDK do Google
/// preservado (ex: "sign_in_failed", "network_error") para diagnóstico —
/// em vez de uma mensagem genérica que esconde a causa real.
class GoogleAuthException implements Exception {
  final String codigo;
  final String mensagemAmigavel;
  GoogleAuthException(this.codigo, this.mensagemAmigavel);
  @override
  String toString() => mensagemAmigavel;
}

/// Wrapper fino sobre google_sign_in.
///
/// O backend (authController.google) valida o `credential` com
/// `OAuth2Client.verifyIdToken({ audience: GOOGLE_CLIENT_ID })`, então
/// precisamos que o idToken gerado no app tenha esse MESMO Client ID como
/// audience. No google_sign_in isso é feito passando o Client ID *web*
/// como `serverClientId` — o pacote então retorna, junto do login nativo,
/// um idToken assinado com esse audience.
///
/// PRÉ-REQUISITO OBRIGATÓRIO no Google Cloud Console (não é código, é
/// configuração de infraestrutura — sem isso o login SEMPRE falha com
/// erro nativo "sign_in_failed" / código 10, antes mesmo de chegar no
/// backend):
/// No MESMO projeto OAuth onde já existe o Client ID web usado pelo
/// backend, cadastre um Client ID do tipo "Android" com:
///   - Nome do pacote: online.unicservicos.unic_servicos_app
///   - SHA-1 de assinatura do certificado usado para gerar o APK
/// Veja o README para o passo a passo de como obter o SHA-1.
class GoogleAuthService {
  static final GoogleSignIn _instance = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: AppConfig.googleClientId,
  );

  /// Retorna o idToken do usuário escolhido, ou null se ele cancelou a
  /// seleção de conta. Lança [GoogleAuthException] com o código nativo em
  /// caso de erro (ex: SHA-1/Client ID Android não configurados).
  static Future<String?> obterIdToken() async {
    try {
      await _instance.signOut(); // força a seleção de conta a cada tentativa
    } catch (_) {
      // signOut pode falhar se nunca houve login antes; ignora.
    }

    GoogleSignInAccount? conta;
    try {
      conta = await _instance.signIn();
    } on PlatformException catch (e) {
      throw GoogleAuthException(
        e.code,
        _mensagemParaCodigo(e.code),
      );
    }

    if (conta == null) return null; // usuário cancelou

    final authTokens = await conta.authentication;
    final idToken = authTokens.idToken;
    if (idToken == null) {
      throw GoogleAuthException(
        'sem_id_token',
        'O Google não retornou um token válido. Verifique se o '
            'serverClientId (Client ID web) está configurado corretamente.',
      );
    }
    return idToken;
  }

  static String _mensagemParaCodigo(String codigo) {
    switch (codigo) {
      case 'sign_in_failed':
        // Este é, de longe, o erro mais comum e quase sempre significa que
        // falta cadastrar o Client ID OAuth Android (pacote + SHA-1) no
        // Google Cloud Console — ver README.
        return 'Login com Google falhou (sign_in_failed). Isso geralmente '
            'significa que o Client ID Android ainda não foi cadastrado no '
            'Google Cloud Console para este app (pacote + SHA-1). Veja o '
            'README do projeto para o passo a passo.';
      case 'network_error':
        return 'Sem conexão com os servidores do Google. Verifique sua internet.';
      case 'sign_in_canceled':
        return 'Login cancelado.';
      default:
        return 'Erro do Google Sign-In: $codigo';
    }
  }
}
