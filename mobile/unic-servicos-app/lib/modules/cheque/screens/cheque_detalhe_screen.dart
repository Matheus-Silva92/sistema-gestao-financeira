import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/whatsapp_share.dart';
import '../models/cheque_models.dart';
import '../services/cheque_api.dart';
import 'cheque_cheques_screen.dart' show ChequeFormSheet;

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
const _statusOpcoesDetalhe = ['pendente', 'pago', 'atrasado', 'cancelado'];

/// Tela de detalhes de um cheque — réplica do padrão já usado em
/// "Detalhes da Operação" (TrocaContas): abre ao tocar no card, na aba
/// Cheques ou no dashboard, e reúne visualizar, compartilhar e editar
/// num só lugar (antes esses botões ficavam espremidos dentro do card da
/// lista e cortavam as informações).
class ChequeDetalheScreen extends StatefulWidget {
  final ChequeApi api;
  final int chequeId;
  const ChequeDetalheScreen({super.key, required this.api, required this.chequeId});

  @override
  State<ChequeDetalheScreen> createState() => _ChequeDetalheScreenState();
}

class _ChequeDetalheScreenState extends State<ChequeDetalheScreen>
    with ModoDiscretoAware {
  Cheque? _cheque;
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
    escutarModoDiscreto(ModoDiscreto.cheque);
  }

  @override
  void dispose() {
    pararDeEscutarModoDiscreto();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final data = await widget.api.buscarCheque(widget.chequeId);
      setState(() => _cheque = Cheque.fromJson(data));
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _compartilhar() async {
    final c = _cheque;
    if (c == null) return;
    final mensagem = montarMensagemStatusCheque(
      clienteNome: c.clienteNome,
      numeroCheque: c.numeroCheque,
      banco: c.banco,
      valor: c.valor,
      taxaJuros: c.taxaJuros,
      valorLiquido: c.valorLiquido,
      dataEmissao: c.dataEmissao,
      dataVencimento: c.dataVencimento,
      dataPagamento: c.dataPagamento,
      statusReal: c.statusReal,
    );
    await abrirWhatsappMensagem(telefone: c.clienteTelefone, mensagem: mensagem);
  }

  Future<void> _editar() async {
    final c = _cheque;
    if (c == null) return;
    final salvo = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: ChequeFormSheet(api: widget.api, existente: c),
      ),
    );
    // O resto do app (lista, dashboard) já se atualiza sozinho via
    // DataRefreshBus assim que o backend confirma a alteração — aqui só
    // precisamos recarregar esta própria tela de detalhes.
    if (salvo == true) _carregar();
  }

  Future<void> _mudarStatus() async {
    final c = _cheque;
    if (c == null) return;
    final novo = await showAppModalBottomSheet<String>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                      color: AppColors.border, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const Text('Atualizar status do cheque',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.text)),
              const SizedBox(height: 4),
              const Text('Toque no novo status para dar baixa.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
              const SizedBox(height: 16),
              ..._statusOpcoesDetalhe.map((s) {
                final cor = statusChequeColor(s);
                final atual = s == c.status;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PressableScale(
                    onTap: () => Navigator.pop(context, s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: atual ? cor.withOpacity(.10) : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: atual ? cor.withOpacity(.55) : AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(s[0].toUpperCase() + s.substring(1),
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 14.5, color: AppColors.text)),
                          ),
                          if (atual)
                            Icon(Icons.check_circle, color: cor, size: 20)
                          else
                            const Icon(Icons.chevron_right, color: AppColors.textSoft, size: 20),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
    if (novo == null) return;
    try {
      await widget.api.atualizarStatusCheque(c.id, novo);
      await _carregar();

      // Se o cheque acabou de ser marcado como pago, oferece enviar o
      // comprovante para o cliente por WhatsApp.
      if (novo == 'pago' && mounted) {
        final mensagem = montarMensagemComprovantePagamento(
          clienteNome: c.clienteNome,
          contexto: c.numeroCheque != null && c.numeroCheque!.trim().isNotEmpty
              ? 'Cheque nº ${c.numeroCheque}'
              : 'Cheque',
          valorPago: c.valorLiquido,
          saldoRestante: 0,
          dataPagamento: DateTime.now(),
        );
        await confirmarEnviarComprovante(
          context: context,
          telefone: c.clienteTelefone,
          mensagem: mensagem,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _remover() async {
    final c = _cheque;
    if (c == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.cheque(),
        child: AlertDialog(
          title: const Text('Remover cheque'),
          content: Text(
              'Tem certeza que deseja remover o cheque de ${c.clienteNome ?? "—"}? Essa ação não pode ser desfeita.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remover')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.removerCheque(c.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _cheque;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes do Cheque'),
        actions: [
          if (c != null)
            IconButton(
              tooltip: 'Compartilhar por WhatsApp',
              onPressed: _compartilhar,
              icon: const Icon(Icons.chat_outlined, color: AppColors.mint),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.mintLight,
                shape: const CircleBorder(),
              ),
            ),
          if (c != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: 'Editar',
                onPressed: _editar,
                icon: const Icon(Icons.edit_rounded, color: AppColors.green),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.greenLight,
                  shape: const CircleBorder(),
                ),
              ),
            ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
              ? Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
              : c == null
                  ? const SizedBox.shrink()
                  : _buildVisualizacao(c),
    );
  }

  Widget _buildVisualizacao(Cheque c) {
    final money = Theme.of(context).extension<MoneyTextStyles>()!;
    final cor = statusChequeColor(c.statusReal);
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(c.clienteNome ?? '—',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.text)),
                      ),
                      StatusBadge(
                        label: c.statusReal[0].toUpperCase() + c.statusReal.substring(1),
                        color: cor,
                      ),
                    ],
                  ),
                  if (c.numeroCheque != null && c.numeroCheque!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Cheque nº ${c.numeroCheque}', style: const TextStyle(color: AppColors.textMuted)),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(ocultar(ModoDiscreto.cheque, _moeda.format(c.valor)), style: money.displayValue),
                  ),
                  const Divider(height: 28),
                  _linha('Banco', c.banco?.trim().isNotEmpty == true ? c.banco! : '—'),
                  if (c.agencia != null && c.agencia!.trim().isNotEmpty) _linha('Agência', c.agencia!),
                  if (c.conta != null && c.conta!.trim().isNotEmpty) _linha('Conta', c.conta!),
                  _linha('Data de emissão', formatarDataBr(c.dataEmissao)),
                  _linha('Data de vencimento', formatarDataBr(c.dataVencimento)),
                  _linha('Prazo', prazoChequeLabel(c.dataEmissao, c.dataVencimento)),
                  const Divider(height: 28),
                  _linha('Taxa de juros', '${c.taxaJuros.toStringAsFixed(2)}%'),
                  _linha('Valor líquido', ocultar(ModoDiscreto.cheque, _moeda.format(c.valorLiquido))),
                  if (c.dataPagamento != null && c.dataPagamento!.trim().isNotEmpty)
                    _linha('Pago em', formatarDataBr(c.dataPagamento)),
                  if (c.observacoes != null && c.observacoes!.trim().isNotEmpty) ...[
                    const Divider(height: 28),
                    const Text('Observações', style: TextStyle(color: AppColors.textMuted)),
                    const SizedBox(height: 4),
                    Text(c.observacoes!, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _mudarStatus,
                    icon: const Icon(Icons.sync_alt),
                    label: const Text('Mudar status'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: _remover,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.redLight,
                foregroundColor: AppColors.red,
              ),
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
              label: const Text('Remover cheque', style: TextStyle(color: AppColors.red)),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // Mesmo ajuste do módulo Financeiro: rótulo com Expanded (evita
  // overflow horizontal quando o rótulo é mais longo em telas estreitas).
  Widget _linha(String label, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(color: AppColors.textMuted)),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(valor,
                  style: const TextStyle(fontWeight: FontWeight.w600), textAlign: TextAlign.right),
            ),
          ],
        ),
      );
}
