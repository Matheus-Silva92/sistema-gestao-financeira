import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/whatsapp_share.dart';
import '../models/financeiro_models.dart';
import '../services/financeiro_api.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

class FinanceiroParcelasScreen extends StatefulWidget {
  const FinanceiroParcelasScreen({super.key});
  @override
  State<FinanceiroParcelasScreen> createState() => _FinanceiroParcelasScreenState();
}

class _FinanceiroParcelasScreenState extends State<FinanceiroParcelasScreen>
    with ModoDiscretoAware {
  final _api = FinanceiroApi();
  List<Parcela> _parcelas = [];
  String _filtro = 'todas'; // todas | atrasadas | hoje | proximos7
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
    DataRefreshBus.instance.addListener(_aoMudarDados);
    escutarModoDiscreto(ModoDiscreto.financeiro);
  }

  @override
  void dispose() {
    DataRefreshBus.instance.removeListener(_aoMudarDados);
    pararDeEscutarModoDiscreto();
    super.dispose();
  }

  void _aoMudarDados() {
    if (mounted) _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      List<Parcela> lista;
      switch (_filtro) {
        case 'atrasadas':
          lista = await _api.parcelasAtrasadas();
          break;
        case 'hoje':
          lista = await _api.parcelasHoje();
          break;
        case 'proximos7':
          lista = await _api.parcelasProximos7();
          break;
        default:
          lista = await _api.listarParcelas();
      }
      setState(() => _parcelas = lista);
    } catch (e) {
      setState(() => _erro = e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _pagar(Parcela p) async {
    final controller = TextEditingController(text: p.valor.toStringAsFixed(2));
    final valorTexto = await showAppBaixaDialog(
      context: context,
      title: 'Pagar parcela nº ${p.numero}',
      subtitle: 'Informe o valor efetivamente recebido do cliente.',
      controller: controller,
    );
    if (valorTexto == null) return;
    try {
      final valorPago = double.parse(controller.text.replaceAll(',', '.'));
      await _api.pagarParcela(p.id, valorPago: valorPago);
      await _carregar();

      // Depois de registrar o pagamento, busca o saldo restante atualizado
      // da operação (se possível) e oferece enviar o comprovante.
      double? saldoRestante;
      try {
        final dadosOperacao = await _api.buscarOperacao(p.operacaoId);
        if (dadosOperacao['resumo'] != null) {
          saldoRestante =
              ResumoOperacao.fromJson(Map<String, dynamic>.from(dadosOperacao['resumo']))
                  .totalAReceber;
        }
      } catch (_) {}

      if (!mounted) return;
      final mensagem = montarMensagemComprovantePagamento(
        clienteNome: p.clienteNome,
        contexto: 'Parcela ${p.numero}',
        valorPago: valorPago,
        saldoRestante: saldoRestante,
        dataPagamento: DateTime.now(),
      );
      await confirmarEnviarComprovante(
        context: context,
        telefone: p.clienteTelefone,
        mensagem: mensagem,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  // Compartilha a parcela com o cliente por WhatsApp, com a mensagem
  // adaptada ao status real (atrasada / vencendo / em aberto / paga) e,
  // sempre que possível, com o contexto completo da operação (principal,
  // juros, valor total) — busca a operação na hora, já que a listagem de
  // parcelas não traz esses dados prontos.
  Future<void> _cobrar(Parcela p) async {
    Map<String, dynamic>? dadosOperacao;
    ResumoOperacao? resumo;
    try {
      dadosOperacao = await _api.buscarOperacao(p.operacaoId);
      if (dadosOperacao['resumo'] != null) {
        resumo = ResumoOperacao.fromJson(Map<String, dynamic>.from(dadosOperacao['resumo']));
      }
    } catch (_) {
      // Sem internet ou operação não encontrada: manda mesmo assim, só
      // sem o bloco de contexto da operação.
    }
    final mensagem = montarMensagemParcela(
      clienteNome: p.clienteNome,
      numeroParcela: p.numero,
      valorParcela: p.valor,
      dataVencimento: p.dataVencimento,
      statusReal: p.statusReal,
      valorPago: p.valorPago,
      dataPagamento: p.dataPagamento,
      tipoOperacao: dadosOperacao != null ? '${dadosOperacao['tipo'] ?? 'outro'}' : null,
      valorPrincipal: resumo?.principal,
      valorPrincipalAtualizado: resumo?.principalEmAberto,
      jurosPercentual: resumo?.jurosPercentual,
      valorTotalOperacao: resumo?.valorTotal,
      totalJaRecebido: resumo?.totalRecebido,
      totalAReceber: resumo?.totalAReceber,
    );
    await abrirWhatsappMensagem(telefone: p.clienteTelefone, mensagem: mensagem);
  }

  String _rotuloStatus(String status) {
    switch (status) {
      case 'pago':
        return 'Pago';
      case 'atrasado':
        return 'Atrasado';
      default:
        return 'Pendente';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ResponsiveContent(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('todas', 'Todas'),
                  _chip('atrasadas', 'Atrasadas'),
                  _chip('hoje', 'Hoje'),
                  _chip('proximos7', 'Próx. 7 dias'),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _carregar,
              child: _carregando
                  ? const SkeletonList()
                  : _erro != null
                      ? ListView(children: [
                          const SizedBox(height: 80),
                          Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                        ])
                      : _parcelas.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.receipt_long_outlined,
                                title: 'Nenhuma parcela encontrada',
                                message: _filtro == 'todas'
                                    ? 'Quando houver parcelas cadastradas, elas aparecerão aqui.'
                                    : 'Não há parcelas para esse filtro no momento.',
                              ),
                            ])
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 24, top: 4),
                              itemCount: _parcelas.length,
                              itemBuilder: (_, i) {
                                final p = _parcelas[i];
                                final atrasada = p.estaAtrasada;
                                final paga = p.status == 'pago';
                                final cor = statusChequeColor(p.statusReal);

                                return FadeSlideIn(
                                  index: i,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: atrasada ? AppColors.redLight : AppColors.surface,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: atrasada ? AppColors.red.withOpacity(.55) : AppColors.border,
                                        width: atrasada ? 1.2 : 1,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: cor.withOpacity(.15),
                                            child: Icon(
                                              atrasada
                                                  ? Icons.warning_amber_rounded
                                                  : paga
                                                      ? Icons.check_circle
                                                      : Icons.event,
                                              color: cor,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(p.clienteNome ?? '—',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: AppColors.text)),
                                                const SizedBox(height: 2),
                                                Text(
                                                  // Nunca mostra horário — só dd/MM/yyyy, mesmo se o
                                                  // backend mandar um datetime completo.
                                                  'Parcela ${p.numero} · vence ${formatarDataBr(p.dataVencimento)}',
                                                  style: const TextStyle(
                                                      fontSize: 12, color: AppColors.textMuted),
                                                ),
                                                const SizedBox(height: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: cor.withOpacity(.15),
                                                    borderRadius: BorderRadius.circular(20),
                                                  ),
                                                  child: Text(
                                                    _rotuloStatus(p.statusReal),
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w700,
                                                        color: cor),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Text(ocultar(ModoDiscreto.financeiro, _moeda.format(p.valor)),
                                                    style: Theme.of(context).extension<MoneyTextStyles>()!.cardValue.copyWith(fontSize: 16, color: cor)),
                                              const SizedBox(height: 4),
                                              // Pedido do cliente: o botão de compartilhar por
                                              // WhatsApp agora aparece em TODAS as parcelas —
                                              // atrasadas, vencendo, em aberto e já pagas — com a
                                              // mensagem se adaptando ao status real de cada uma.
                                              PressableScale(
                                                onTap: () => _cobrar(p),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 8, vertical: 5),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.mint.withOpacity(.12),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(Icons.chat, size: 14, color: AppColors.mint),
                                                      const SizedBox(width: 4),
                                                      Text(paga ? 'Comprovante' : 'Cobrar',
                                                          style: const TextStyle(
                                                              fontSize: 12,
                                                              fontWeight: FontWeight.w600,
                                                              color: AppColors.mint)),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (!paga) const SizedBox(height: 6),
                                              // Ação principal da linha — destacada com fundo
                                              // sólido para ficar clara e fácil de identificar.
                                              if (!paga)
                                                FilledButton(
                                                  onPressed: () => _pagar(p),
                                                  style: FilledButton.styleFrom(
                                                      backgroundColor: AppColors.mint,
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                                      minimumSize: const Size(0, 0),
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                                  child: const Text('Pagar'),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _chip(String valor, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filtro == valor,
          onSelected: (_) {
            setState(() => _filtro = valor);
            _carregar();
          },
        ),
      );
}
