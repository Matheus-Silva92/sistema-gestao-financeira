import 'package:flutter/material.dart';
import '../../../core/notification_service.dart';
import '../../../shared/notification_settings_card.dart';
import '../../../shared/theme.dart';
// Login/perfil/senha são todos do backend do Sistema Financeiro (login
// único do sistema inteiro — ver AppAuthProvider), por isso esta tela usa
// o FinanceiroApi para essa parte, e o ChequeApi só para sincronizar as
// notificações dos cheques.
import '../../financeiro/services/financeiro_api.dart';
import '../services/cheque_api.dart';

class ChequePerfilScreen extends StatefulWidget {
  const ChequePerfilScreen({super.key});
  @override
  State<ChequePerfilScreen> createState() => _ChequePerfilScreenState();
}

class _ChequePerfilScreenState extends State<ChequePerfilScreen> {
  final _financeiroApi = FinanceiroApi();
  final _chequeApi = ChequeApi();
  Map<String, dynamic>? _perfil;
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final perfil = await _financeiroApi.obterPerfil();
      setState(() => _perfil = perfil);
    } catch (e) {
      setState(() => _erro = e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _alterarSenha() async {
    final senhaAtual = TextEditingController();
    final novaSenha = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Alterar senha'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: senhaAtual,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Senha atual'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: novaSenha,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Nova senha'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _financeiroApi.alterarSenha(senhaAtual.text, novaSenha.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Senha alterada com sucesso.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)));
    }
    final usuario = _perfil?['usuario'] ?? _perfil ?? {};
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(usuario['nome'] ?? '—'),
              subtitle: Text(usuario['email'] ?? ''),
            ),
          ),
          const SizedBox(height: 16),
          Text('Notificações de vencimento', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          NotificationSettingsCard(
            rotuloContagem: 'cheque(s)',
            aoSincronizar: () async {
              final cheques = await _chequeApi.listarCheques();
              return NotificationService.instance.sincronizarCheques(cheques);
            },
          ),
          const SizedBox(height: 20),
          Text('Conta', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _alterarSenha,
            icon: const Icon(Icons.lock_outline),
            label: const Text('Alterar senha'),
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                const ListTile(
                  dense: true,
                  leading: Icon(Icons.info_outline),
                  title: Text('Unic Serviços'),
                  subtitle: Text('Versão 1.0.0'),
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.support_agent_outlined),
                  title: const Text('Falar com o suporte'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Suporte: entre em contato pelo WhatsApp cadastrado com a equipe.'),
                    ));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
