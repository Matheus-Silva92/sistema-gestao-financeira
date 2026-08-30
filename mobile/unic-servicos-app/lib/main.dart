import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'app/auth_provider.dart';
import 'app/login_screen.dart';
import 'app/module_selector_screen.dart';
import 'core/notification_service.dart';
import 'modules/financeiro/screens/financeiro_shell.dart';
import 'shared/theme.dart';

/// Usado pelo NotificationService para navegar quando o usuário toca numa
/// notificação de conta/parcela, mesmo sem um BuildContext "vivo" à mão.
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Não pode travar a abertura do app: init() já protege tudo com
  // try/catch internamente.
  await NotificationService.instance.init();
  runApp(const UnicServicosApp());
}

class UnicServicosApp extends StatefulWidget {
  const UnicServicosApp({super.key});

  @override
  State<UnicServicosApp> createState() => _UnicServicosAppState();
}

class _UnicServicosAppState extends State<UnicServicosApp> with WidgetsBindingObserver {
  final _auth = AppAuthProvider();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Espera o primeiro frame para garantir que o navigatorKey já está
    // anexado antes de tentar navegar por causa de uma notificação tocada
    // com o app fechado (cold start).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.setTapHandler(_abrirParcelaPelaNotificacao);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar para primeiro plano, verifica no backend se algo mudou
    // (pagamento feito pelo site, parcela excluída etc.) enquanto o app
    // estava fechado/em segundo plano.
    if (state == AppLifecycleState.resumed) {
      _auth.ressincronizarNotificacoes();
    }
  }

  void _abrirParcelaPelaNotificacao(int parcelaId) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    // Tocar na notificação só abre o app/tela correspondente — nunca marca
    // a parcela como paga nem cancela a notificação por conta do toque.
    if (_auth.autenticado) {
      nav.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const FinanceiroShell(initialIndex: 3)),
        (route) => false,
      );
    } else {
      nav.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _auth,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'TrocaContas',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        // Português do Brasil em TODO o app: calendário (showDatePicker),
        // botões padrão de diálogo, seletor de hora etc. Sem isso o
        // Flutter cai no inglês por padrão, mesmo com o aparelho em
        // português — o calendário aparecia com meses/dias da semana em
        // inglês e os botões "CANCEL"/"OK".
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AuthGate(),
      ),
    );
  }
}

/// Equivalente a `Auth.redirecionarSeLogado()` / `Auth.exigirLogin()`:
/// se já existe uma sessão salva, pula direto para a seleção de módulo;
/// caso contrário mostra o login (tela inicial real do sistema).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    if (auth.carregando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return auth.autenticado ? const ModuleSelectorScreen() : const LoginScreen();
  }
}
