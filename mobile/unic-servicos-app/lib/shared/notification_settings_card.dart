import 'package:flutter/material.dart';
import '../core/notification_service.dart';
import 'theme.dart';

/// Card de configuração de notificações, usado tanto na tela de Perfil do
/// Troca Contas quanto do Troca Cheque Fácil. A configuração é uma só para
/// o app inteiro (mesmo storage, mesmo `NotificationService`) — mudar aqui
/// afeta os avisos dos dois módulos.
///
/// [aoSincronizar] é chamado sempre que algo muda (ligar/desligar, mudar
/// horários) para reagendar os avisos AGORA, sem esperar o próximo
/// login/retomada do app. Cada tela de Perfil passa a sincronização do seu
/// próprio módulo (parcelas ou cheques) — a outra fica com o agendamento
/// que já tinha até a próxima sincronização automática dela.
class NotificationSettingsCard extends StatefulWidget {
  final Future<int> Function() aoSincronizar;
  final String rotuloContagem; // ex: "parcela(s)" ou "cheque(s)"

  const NotificationSettingsCard({
    super.key,
    required this.aoSincronizar,
    this.rotuloContagem = 'conta(s)',
  });

  @override
  State<NotificationSettingsCard> createState() => _NotificationSettingsCardState();
}

class _NotificationSettingsCardState extends State<NotificationSettingsCard> {
  bool _ativado = true;
  bool _permissaoOk = false;
  int _qtdAtivas = 0;
  // Cada item é o horário em MINUTOS desde a meia-noite (ex: 481 = 08:01),
  // aceitando qualquer minuto — não só horas cheias.
  List<int> _horarios = const [8 * 60, 13 * 60, 18 * 60, 21 * 60];
  bool _carregando = true;
  bool _testando = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final ativado = await NotificationService.instance.estaAtivado();
    final permissao = await NotificationService.instance.permissaoConcedida();
    final horarios = await NotificationService.instance.obterHorarios();
    int qtd = 0;
    if (ativado) {
      try {
        qtd = await widget.aoSincronizar();
      } catch (_) {
        // Não bloqueia a tela por falha de rede.
      }
    }
    if (!mounted) return;
    setState(() {
      _ativado = ativado;
      _permissaoOk = permissao;
      _horarios = horarios;
      _qtdAtivas = qtd;
      _carregando = false;
    });
  }

  Future<void> _alternar(bool ativo) async {
    setState(() => _ativado = ativo);
    await NotificationService.instance.definirAtivado(ativo);
    if (ativo) {
      await NotificationService.instance.solicitarPermissaoSeNecessario();
      await _carregar();
    } else {
      setState(() => _qtdAtivas = 0);
    }
  }

  Future<void> _adicionarHorario() async {
    if (_horarios.length >= 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Máximo de 6 horários de aviso por dia.'),
      ));
      return;
    }
    final escolhido = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Escolha um horário de aviso',
    );
    if (escolhido == null) return;
    final novoMinuto = NotificationService.minutoDoDia(escolhido.hour, escolhido.minute);
    if (_horarios.contains(novoMinuto)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Esse horário já está na lista.'),
      ));
      return;
    }
    final novaLista = {..._horarios, novoMinuto}.toList()..sort();
    await _salvarHorarios(novaLista);
  }

  Future<void> _removerHorario(int minutosDoDia) async {
    if (_horarios.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Precisa ficar pelo menos 1 horário de aviso.'),
      ));
      return;
    }
    final novaLista = _horarios.where((m) => m != minutosDoDia).toList();
    await _salvarHorarios(novaLista);
  }

  Future<void> _salvarHorarios(List<int> horarios) async {
    setState(() => _horarios = horarios);
    await NotificationService.instance.definirHorarios(horarios);
    if (_ativado) await _carregar();
  }

  Future<void> _testarAgora() async {
    setState(() => _testando = true);
    try {
      await NotificationService.instance.enviarTeste();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Notificação de teste enviada — confira a central de notificações do celular.'),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Não foi possível enviar a notificação de teste: $e'),
          backgroundColor: AppColors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _testando = false);
    }
  }

  String _horaFmt(int minutosDoDia) {
    final h = NotificationService.horaDoMinuto(minutosDoDia);
    final m = NotificationService.minutoDoMinuto(minutosDoDia);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('Avisar sobre contas vencendo/vencidas'),
              subtitle: Text(_ativado
                  ? '$_qtdAtivas ${widget.rotuloContagem} com aviso ativo agora'
                  : 'Desativado'),
              value: _ativado,
              onChanged: _alternar,
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: Icon(
                _permissaoOk ? Icons.check_circle : Icons.error_outline,
                color: _permissaoOk ? AppColors.green : AppColors.red,
              ),
              title: Text(_permissaoOk
                  ? 'Permissão de notificação concedida'
                  : 'Permissão de notificação NÃO concedida'),
              subtitle: _permissaoOk
                  ? null
                  : const Text('Ative em: Configurações do celular > Apps > Unic Serviços > Notificações'),
              trailing: _carregando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : IconButton(
                      tooltip: 'Atualizar',
                      icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.primary),
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.12),
                        shape: const CircleBorder(),
                      ),
                      onPressed: _carregar,
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Quantas vezes por dia e em quais horários avisar:',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                  IconButton(
                    tooltip: 'Adicionar horário',
                    onPressed: _ativado ? _adicionarHorario : null,
                    icon: Icon(Icons.add_circle_outline,
                        color: _ativado ? Theme.of(context).colorScheme.primary : AppColors.textSoft),
                    style: IconButton.styleFrom(
                      backgroundColor: _ativado
                          ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
                          : AppColors.bgAlt,
                      shape: const CircleBorder(),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: _horarios
                    .map((h) => Chip(
                          label: Text(_horaFmt(h)),
                          onDeleted: _ativado ? () => _removerHorario(h) : null,
                        ))
                    .toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: OutlinedButton.icon(
                onPressed: _testando ? null : _testarAgora,
                icon: _testando
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.notifications_active_outlined),
                label: const Text('Enviar notificação de teste agora'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
