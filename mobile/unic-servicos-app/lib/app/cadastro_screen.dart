import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_client.dart';
import '../shared/theme.dart';
import '../shared/motion.dart';
import 'auth_provider.dart';
import 'google_auth_service.dart';
import 'module_selector_screen.dart';

class CadastroScreen extends StatefulWidget {
  const CadastroScreen({super.key});
  @override
  State<CadastroScreen> createState() => _CadastroScreenState();
}

class _CadastroScreenState extends State<CadastroScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _carregando = false;
  bool _carregandoGoogle = false;
  String? _erro;
  String? _erroGoogle;

  Future<void> _cadastrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await context
          .read<AppAuthProvider>()
          .registrar(_nome.text.trim(), _email.text.trim(), _senha.text);
      _irParaSelecaoModulo();
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  // Cadastro com Google: cria a conta se não existir, ou loga normalmente
  // se a pessoa já tinha se cadastrado antes com essa mesma conta Google
  // (mesma semântica de modo 'cadastro' em authController.google).
  Future<void> _cadastrarComGoogle() async {
    setState(() {
      _carregandoGoogle = true;
      _erroGoogle = null;
    });
    try {
      final idToken = await GoogleAuthService.obterIdToken();
      if (idToken == null) return;
      await context
          .read<AppAuthProvider>()
          .loginComGoogle(idToken, modo: 'cadastro');
      _irParaSelecaoModulo();
    } catch (e) {
      setState(() => _erroGoogle = e is GoogleAuthException || e is ApiException
          ? e.toString()
          : 'Não foi possível continuar com Google: $e');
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
    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: FadeSlideIn(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Comece grátis, sem cartão de crédito.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted)),
                  const SizedBox(height: 24),

                  OutlinedButton.icon(
                    onPressed: _carregandoGoogle ? null : _cadastrarComGoogle,
                    icon: _carregandoGoogle
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.g_mobiledata, size: 26),
                    label: Text(_carregandoGoogle ? 'Continuando...' : 'Cadastrar com o Google'),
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

                  const SizedBox(height: 20),
                  Row(children: const [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text('ou cadastre-se com email', style: TextStyle(color: AppColors.textSoft, fontSize: 12)),
                    ),
                    Expanded(child: Divider()),
                  ]),
                  const SizedBox(height: 20),

                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _nome,
                          decoration: const InputDecoration(labelText: 'Nome'),
                          validator: (v) => (v == null || v.isEmpty) ? 'Informe o nome' : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                          validator: (v) => (v == null || v.isEmpty) ? 'Informe o email' : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _senha,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Senha (mín. 6 caracteres)'),
                          validator: (v) => (v == null || v.length < 6)
                              ? 'A senha deve ter ao menos 6 caracteres'
                              : null,
                        ),
                        if (_erro != null) ...[
                          const SizedBox(height: 12),
                          Text(_erro!, style: const TextStyle(color: AppColors.red)),
                        ],
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _carregando ? null : _cadastrar,
                          child: _carregando
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('Criar conta gratuita'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Já tem conta?', style: TextStyle(color: AppColors.textMuted)),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Entrar'),
                      ),
                    ],
                  ),
                ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
