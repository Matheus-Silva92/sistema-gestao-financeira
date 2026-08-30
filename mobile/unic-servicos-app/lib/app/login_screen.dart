import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../core/api_client.dart';
import '../shared/theme.dart';
import '../shared/motion.dart';
import 'auth_provider.dart';
import 'google_auth_service.dart';
import 'cadastro_screen.dart';
import 'esqueci_senha_screen.dart';
import 'module_selector_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _carregando = false;
  bool _carregandoGoogle = false;
  String? _erro;
  String? _erroGoogle;

  Future<void> _entrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await context.read<AppAuthProvider>().login(_email.text.trim(), _senha.text);
      _irParaSelecaoModulo();
    } catch (e) {
      setState(() => _erro = e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  // Login com Google: só entra se a conta já existir — mesmo comportamento
  // do backend/authController.google com modo 'login'. Se não existir,
  // mostra a mesma mensagem genérica do login por senha (sem revelar se o
  // email está ou não cadastrado), igual ao site.
  Future<void> _entrarComGoogle() async {
    setState(() {
      _carregandoGoogle = true;
      _erroGoogle = null;
    });
    try {
      final idToken = await GoogleAuthService.obterIdToken();
      if (idToken == null) return; // usuário cancelou a seleção de conta
      await context
          .read<AppAuthProvider>()
          .loginComGoogle(idToken, modo: 'login');
      _irParaSelecaoModulo();
    } catch (e) {
      final contaNaoEncontrada =
          e is ApiException && e.dados?['conta_nao_encontrada'] == true;
      setState(() => _erroGoogle = contaNaoEncontrada
          ? 'Email ou senha inválidos.'
          : (e is GoogleAuthException || e is ApiException
              ? e.toString()
              : 'Não foi possível entrar com Google: $e'));
    } finally {
      if (mounted) setState(() => _carregandoGoogle = false);
    }
  }

  void _irParaSelecaoModulo() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ModuleSelectorScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tela toda pensada para caber sem rolagem em aparelhos pequenos e
    // esticar com folga em telas grandes: LayoutBuilder mede o espaço
    // disponível de verdade em vez de supor um tamanho de tela fixo.
    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Fundo em degradê (o "momento wow" de entrada da tela mais
          // importante do app — é a primeira coisa que o usuário vê),
          // animado suavemente do centro para fora ao abrir a tela.
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.primaryDarker, AppColors.primary, AppColors.bg],
                  stops: [0.0, 0.34, 0.62],
                ),
              ),
            )
                .animate()
                .fadeIn(duration: AppMotion.slow, curve: AppMotion.enter),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 420,
                        minHeight: constraints.maxHeight - 44,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Logo com entrada em "pop" (escala + fade) — o
                          // toque de destaque pedido, sem exigir nenhuma lib
                          // além da já usada no resto do app.
                          Center(
                            child: Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primaryDarker.withOpacity(0.35),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.account_balance_wallet,
                                  size: 36, color: AppColors.primary),
                            )
                                .animate()
                                .fadeIn(duration: AppMotion.normal, curve: AppMotion.enter)
                                .scale(
                                  begin: const Offset(0.6, 0.6),
                                  end: const Offset(1, 1),
                                  duration: AppMotion.slow,
                                  curve: Curves.elasticOut,
                                ),
                          ),
                          const SizedBox(height: 16),
                          Text('TrocaContas',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800, color: Colors.white))
                              .animate()
                              .fadeIn(delay: 80.ms, duration: AppMotion.normal),
                          const SizedBox(height: 4),
                          Text('Bem-vindo de volta',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white.withOpacity(0.85)))
                              .animate()
                              .fadeIn(delay: 120.ms, duration: AppMotion.normal),
                          const SizedBox(height: 24),

                          // Card branco flutuante com o restante do formulário
                          // — separa visualmente o degredê de topo do conteúdo
                          // e garante contraste/legibilidade em qualquer tamanho
                          // de tela.
                          FadeSlideIn(
                            delay: 140.ms,
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.text.withOpacity(0.08),
                                    blurRadius: 30,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _carregandoGoogle ? null : _entrarComGoogle,
                                    icon: _carregandoGoogle
                                        ? const SizedBox(
                                            height: 16,
                                            width: 16,
                                            child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.g_mobiledata, size: 26),
                                    label: Text(
                                        _carregandoGoogle ? 'Entrando...' : 'Continuar com o Google',
                                        overflow: TextOverflow.ellipsis),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      side: const BorderSide(color: AppColors.border),
                                    ),
                                  ),
                                  if (_erroGoogle != null) ...[
                                    const SizedBox(height: 8),
                                    Text(_erroGoogle!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: AppColors.red, fontSize: 13)),
                                  ],

                                  const SizedBox(height: 18),
                                  Row(children: const [
                                    Expanded(child: Divider()),
                                    Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 10),
                                      child: Text('ou entre com email',
                                          style: TextStyle(color: AppColors.textSoft, fontSize: 12)),
                                    ),
                                    Expanded(child: Divider()),
                                  ]),
                                  const SizedBox(height: 18),

                                  Form(
                                    key: _formKey,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        TextFormField(
                                          controller: _email,
                                          keyboardType: TextInputType.emailAddress,
                                          decoration: const InputDecoration(labelText: 'Email'),
                                          validator: (v) =>
                                              (v == null || v.isEmpty) ? 'Informe o email' : null,
                                        ),
                                        const SizedBox(height: 14),
                                        TextFormField(
                                          controller: _senha,
                                          obscureText: true,
                                          decoration: const InputDecoration(labelText: 'Senha'),
                                          validator: (v) =>
                                              (v == null || v.isEmpty) ? 'Informe a senha' : null,
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: () => Navigator.of(context).push(
                                              MaterialPageRoute(
                                                  builder: (_) => const EsqueciSenhaScreen()),
                                            ),
                                            child: const Text('Esqueci minha senha'),
                                          ),
                                        ),
                                        if (_erro != null) ...[
                                          const SizedBox(height: 4),
                                          Text(_erro!, style: const TextStyle(color: AppColors.red)),
                                        ],
                                        const SizedBox(height: 8),
                                        ElevatedButton(
                                          onPressed: _carregando ? null : _entrar,
                                          child: _carregando
                                              ? const SizedBox(
                                                  height: 20,
                                                  width: 20,
                                                  child: CircularProgressIndicator(
                                                      strokeWidth: 2, color: Colors.white))
                                              : const Text('Entrar'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            alignment: WrapAlignment.center,
                            children: [
                              Text('Ainda não tem conta?',
                                  style: TextStyle(color: Colors.white.withOpacity(0.85))),
                              TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const CadastroScreen()),
                                ),
                                style: TextButton.styleFrom(foregroundColor: Colors.white),
                                child: const Text('Criar conta',
                                    style: TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ).animate().fadeIn(delay: 220.ms, duration: AppMotion.normal),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
