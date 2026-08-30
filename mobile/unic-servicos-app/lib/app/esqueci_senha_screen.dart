import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../shared/theme.dart';
import '../modules/financeiro/services/financeiro_api.dart';

class EsqueciSenhaScreen extends StatefulWidget {
  const EsqueciSenhaScreen({super.key});
  @override
  State<EsqueciSenhaScreen> createState() => _EsqueciSenhaScreenState();
}

class _EsqueciSenhaScreenState extends State<EsqueciSenhaScreen> {
  final _api = FinanceiroApi();
  final _email = TextEditingController();
  bool _carregando = false;
  String? _mensagem;
  String? _erro;

  Future<void> _enviar() async {
    if (_email.text.trim().isEmpty) return;
    setState(() {
      _carregando = true;
      _mensagem = null;
      _erro = null;
    });
    try {
      final data = await _api.esqueciSenha(_email.text.trim());
      setState(() => _mensagem = data['mensagem'] ??
          'Se este email estiver cadastrado, um link de redefinição foi gerado.');
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar senha')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Informe seu email cadastrado. Se ele existir no sistema, '
                    'enviaremos um link para você redefinir a senha.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  if (_mensagem != null) ...[
                    const SizedBox(height: 12),
                    Text(_mensagem!, style: const TextStyle(color: AppColors.mint)),
                  ],
                  if (_erro != null) ...[
                    const SizedBox(height: 12),
                    Text(_erro!, style: const TextStyle(color: AppColors.red)),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _carregando ? null : _enviar,
                    child: _carregando
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Enviar link de recuperação'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
