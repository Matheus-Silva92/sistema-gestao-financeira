import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/whatsapp_share.dart';
import '../models/financeiro_models.dart';
import '../services/financeiro_api.dart';
import 'financeiro_operacoes_screen.dart' show OperacaoDetalheScreen;

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

// Tinta preta usada em cima do card 🟥 vencido/atrasado (mesmo tom do
// MoneyCardColors.of(MoneyCardType.overdue), repetido aqui como const
// para poder ser usado em TextStyle const dentro dos ListTiles).
const _overdueInk = Color(0xFF3B0C0C);

// Tinta preta usada em cima do card 🟩 a receber/pendente.
const _receivableInk = Color(0xFF06210F);

/// Card de linha (lista) no padrão 🟥 vencido/atrasado: usa a mesma
/// superfície vermelho-claro do card de KPI, para as listas "Contas
/// Vencidas" e "Parcelas atrasadas por cliente" ficarem visualmente
/// coerentes com o restante do dashboard.
Widget _overdueRowCard({required Widget child}) {
  final s = MoneyCardColors.of(MoneyCardType.overdue);
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [s.backgroundStart, s.backgroundEnd],
      ),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: s.border, width: 1),
      boxShadow: [
        BoxShadow(color: s.shadow, blurRadius: 12, offset: const Offset(0, 5), spreadRadius: -8),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(color: Colors.transparent, child: child),
  );
}

/// Card de linha (lista) no padrão 🟩 a receber/pendente: mesma
/// superfície verde do card de KPI "Total a Receber", usada nas listas
/// "Contas a Vencer" e "Vencendo hoje" — dinheiro que ainda vai entrar.
Widget _receivableRowCard({required Widget child}) {
  final s = MoneyCardColors.of(MoneyCardType.receivable);
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [s.backgroundStart.withOpacity(0.55), s.backgroundEnd.withOpacity(0.55)],
      ),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: s.border, width: 1),
      boxShadow: [
        BoxShadow(color: s.shadow, blurRadius: 12, offset: const Offset(0, 5), spreadRadius: -8),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(color: Colors.transparent, child: child),
  );
}

class FinanceiroDashboardScreen extends StatefulWidget {
  const FinanceiroDashboardScreen({super.key});
  @override
  State<FinanceiroDashboardScreen> createState() => _FinanceiroDashboardScreenState();
}

class _FinanceiroDashboardScreenState extends State<FinanceiroDashboardScreen>
    with ModoDiscretoAware {
  final _api = FinanceiroApi();
  ResumoDashboardFin? _resumo;
  List<dynamic> _topDevedores = [];
  List<dynamic> _topAtrasados = [];
  List<dynamic> _contasVencidas = [];
  List<dynamic> _contasAVencer = [];
  List<dynamic> _contasHoje = [];
  int _totalClientes = 0;
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
    // Fica escutando o bus global: se qualquer operação/cliente/parcela
    // mudar em QUALQUER tela do app (mesmo em outra aba), este dashboard
    // recarrega sozinho, mesmo estando "por trás" no IndexedStack.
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
      final resultados = await Future.wait([
        _api.resumoDashboard(),
        _api.topDevedores(),
        _api.topAtrasados(),
        _api.contasVencidas(),
        _api.contasAVencer(),
        _api.contasHoje(),
      ]);
      // Buscado à parte e com fallback silencioso: se essa rota específica
      // não existir em algum backend antigo, o resto do dashboard continua
      // funcionando normalmente (só o número de clientes cadastrados fica
      // como base o tamanho da lista de Top Clientes, no mínimo).
      int totalClientes = 0;
      try {
        totalClientes = await _api.totalClientes();
      } catch (_) {}
      setState(() {
        _resumo = resultados[0] as ResumoDashboardFin;
        _topDevedores = resultados[1] as List<dynamic>;
        _topAtrasados = resultados[2] as List<dynamic>;
        _contasVencidas = resultados[3] as List<dynamic>;
        _contasAVencer = resultados[4] as List<dynamic>;
        _contasHoje = resultados[5] as List<dynamic>;
        _totalClientes = totalClientes;
      });
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _pagarParcela(int parcelaId, double valorSugerido, [Map<String, dynamic>? d]) async {
    final controller = TextEditingController(text: valorSugerido.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Registrar pagamento'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Valor pago (R\$)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final valor = double.parse(controller.text.replaceAll(',', '.'));
      await _api.pagarParcela(parcelaId, valorPago: valor);
      await _carregar();

      // Busca o saldo restante atualizado da operação (se souber qual é)
      // e oferece enviar o comprovante ao cliente.
      double? saldoRestante;
      final operacaoId = d?['operacao_id'];
      if (operacaoId != null) {
        try {
          final id = operacaoId is int ? operacaoId : int.tryParse('$operacaoId');
          if (id != null) {
            final dadosOperacao = await _api.buscarOperacao(id);
            if (dadosOperacao['resumo'] != null) {
              saldoRestante =
                  ResumoOperacao.fromJson(Map<String, dynamic>.from(dadosOperacao['resumo']))
                      .totalAReceber;
            }
          }
        } catch (_) {}
      }

      if (!mounted) return;
      final mensagem = montarMensagemComprovantePagamento(
        clienteNome: d?['cliente_nome'] ?? d?['nome'],
        contexto: 'Parcela',
        valorPago: valor,
        saldoRestante: saldoRestante,
        dataPagamento: DateTime.now(),
      );
      await confirmarEnviarComprovante(
        context: context,
        telefone: d?['telefone'],
        mensagem: mensagem,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e is ApiException ? e.mensagem : e.toString())));
      }
    }
  }

  void _abrirOperacao(dynamic operacaoId) {
    if (operacaoId == null) return;
    final id = operacaoId is int ? operacaoId : int.tryParse('$operacaoId');
    if (id == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => OperacaoDetalheScreen(api: _api, operacaoId: id)))
        .then((alterado) {
      if (alterado == true) _carregar();
    });
  }

  /// Compartilha a parcela do dashboard (contas vencidas / a vencer / hoje)
  /// por WhatsApp, buscando a operação na hora para incluir o contexto
  /// completo (principal, juros, valor total) na mensagem — mesmo padrão
  /// usado na aba Parcelas e nos detalhes da operação.
  Future<void> _cobrar(Map<String, dynamic> d, {double? valorOverride, String status = 'pendente'}) async {
    Map<String, dynamic>? dadosOperacao;
    ResumoOperacao? resumo;
    final operacaoId = d['operacao_id'];
    if (operacaoId != null) {
      try {
        final id = operacaoId is int ? operacaoId : int.tryParse('$operacaoId');
        if (id != null) {
          dadosOperacao = await _api.buscarOperacao(id);
          if (dadosOperacao['resumo'] != null) {
            resumo = ResumoOperacao.fromJson(Map<String, dynamic>.from(dadosOperacao['resumo']));
          }
        }
      } catch (_) {}
    }
    final mensagem = montarMensagemParcela(
      clienteNome: d['cliente_nome'] ?? d['nome'],
      numeroParcela: int.tryParse('${d['numero'] ?? 0}') ?? 0,
      valorParcela: valorOverride ?? (double.tryParse('${d['valor']}') ?? 0),
      dataVencimento: d['data_vencimento'],
      statusReal: status,
      tipoOperacao: dadosOperacao != null ? '${dadosOperacao['tipo'] ?? 'outro'}' : null,
      valorPrincipal: resumo?.principal,
      valorPrincipalAtualizado: resumo?.principalEmAberto,
      jurosPercentual: resumo?.jurosPercentual,
      valorTotalOperacao: resumo?.valorTotal,
      totalJaRecebido: resumo?.totalRecebido,
      totalAReceber: resumo?.totalAReceber,
    );
    await abrirWhatsappMensagem(telefone: d['telefone'], mensagem: mensagem);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _carregar,
      child: _carregando
          ? const SkeletonList(itemCount: 8, itemHeight: 90)
          : _erro != null
              ? ListView(children: [
                  const SizedBox(height: 80),
                  Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                ])
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ResponsiveContent(
                      maxWidth: 900,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    // ---- 9 cards de valores, iguais ao #page-dashboard .cards-grid ----
                    // Cada card usa a SUPERFÍCIE (não o texto) para indicar o tipo do
                    // valor: 🟨 já recebido · 🟩 a receber · 🟥 vencido/atrasado.
                    MoneyStatGrid(children: [
                        _kpi(0, 'Total a Receber', _resumo?.totalAReceber ?? 0,
                            MoneyCardType.receivable, Icons.inbox),
                        _kpi(1, 'Recebido no Mês', _resumo?.recebidoMes ?? 0,
                            MoneyCardType.received, Icons.check_circle),
                        _kpi(2, 'Em Atraso', _resumo?.emAtraso ?? 0,
                            MoneyCardType.overdue, Icons.warning_amber),
                        _kpi(3, 'Vencendo Hoje', _resumo?.vencendoHojeTotal ?? 0,
                            MoneyCardType.receivable, Icons.access_time,
                            sub: '${_resumo?.vencendoHojeQtd ?? 0} '
                                '${pluralPalavra(_resumo?.vencendoHojeQtd ?? 0, "parcela", "parcelas")}'),
                        _kpi(4, 'Próximos 7 dias', _resumo?.proximos7Total ?? 0,
                            MoneyCardType.receivable, Icons.calendar_today,
                            sub: '${_resumo?.proximos7Qtd ?? 0} '
                                '${pluralPalavra(_resumo?.proximos7Qtd ?? 0, "parcela", "parcelas")}'),
                        _kpi(5, 'Lucro Mensal', _resumo?.lucroMensal ?? 0,
                            MoneyCardType.received, Icons.trending_up),
                        _kpi(6, 'Inadimplência', _resumo?.inadimplenciaPercentual ?? 0,
                            MoneyCardType.overdue, Icons.percent,
                            formatador: (v) => '${v.toStringAsFixed(1)}%'),
                        _kpi(7, 'Total Emprestado', _resumo?.totalEmprestado ?? 0,
                            MoneyCardType.neutral, Icons.account_balance),
                        _kpi(8, 'Total Vendido', _resumo?.totalVendido ?? 0,
                            MoneyCardType.neutral, Icons.sell),
                    ]),

                    _secao(context, Icons.emoji_events, 'Top Clientes por Dívida',
                        badge: '$_totalClientes ${pluralPalavra(_totalClientes, "cliente cadastrado", "clientes cadastrados")}'),
                    _tabelaTopDevedores(),

                    _secao(context, Icons.alarm, 'Parcelas atrasadas por cliente'),
                    _tabelaTopAtrasados(),

                    _secao(context, Icons.cancel_outlined, 'Contas Vencidas'),
                    _tabelaContasVencidas(),

                    _secao(context, Icons.error_outline, 'Contas a Vencer (7 dias)'),
                    _tabelaContasAVencer(),

                    _secao(context, Icons.notifications_outlined, 'Vencendo hoje — lembrete do dia'),
                    _tabelaContasHoje(),
                    const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _secao(BuildContext context, IconData icone, String titulo, {String? badge}) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Row(
          children: [
            Icon(icone, size: 18, color: AppColors.textMuted),
            const SizedBox(width: 6),
            Expanded(child: Text(titulo, style: Theme.of(context).textTheme.titleMedium)),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: AppColors.primary.withOpacity(0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people_alt, size: 13, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text(badge,
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _kpi(int index, String titulo, double valor, MoneyCardType tipo, IconData icone,
      {String? sub, String Function(double)? formatador}) {
    final fmtBase = formatador ?? _moeda.format;
    final fmt = (double v) => ocultar(ModoDiscreto.financeiro, fmtBase(v));
    return MoneyStatCard(
      index: index,
      type: tipo,
      icon: icone,
      title: titulo,
      value: valor,
      format: fmt,
      subtitle: sub,
    );
  }

  // Botão "Cobrar" no padrão WhatsApp do site (fundo verde, ícone de chat).
  Widget _botaoCobrar(VoidCallback onTap) => PressableScale(
        onTap: onTap,
        child: TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.chat, size: 16, color: AppColors.mint),
          label: const Text('Cobrar', style: TextStyle(color: AppColors.mint)),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), minimumSize: const Size(0, 0)),
        ),
      );

  Widget _tabelaTopDevedores() {
    if (_topDevedores.isEmpty) return const EmptyState(icon: Icons.emoji_events_outlined, title: 'Nenhum cliente com dívida em aberto', message: 'Quando houver dívidas em aberto, elas aparecerão aqui.');
    return Column(
      children: _topDevedores.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        final totalOp = int.tryParse('${d['total_operacoes'] ?? 0}') ?? 0;
        final parcPend = int.tryParse('${d['parcelas_pendentes'] ?? 0}') ?? 0;
        return FadeSlideIn(
          index: entry.key,
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            decoration: gradientCardDecoration(AppColors.red, radius: 14),
            child: ListTile(
              title: Text('${d['nome'] ?? '—'}'),
              // "1 operação" / "2 operações" — plural correto, sem "ões" fixo.
              subtitle: Text('$totalOp ${pluralOperacoes(totalOp)} · $parcPend '
                  '${pluralPalavra(parcPend, "parcela", "parcelas")}'),
              trailing: Text(ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['valor_devido']}') ?? 0)),
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.red)),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _tabelaTopAtrasados() {
    if (_topAtrasados.isEmpty) return const EmptyState(icon: Icons.alarm_outlined, title: 'Nenhuma parcela atrasada', message: 'Ótimo! Nenhum cliente está com parcelas em atraso.');
    return Column(
      children: _topAtrasados.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        final qtdAtrasadas = int.tryParse('${d['parcelas_atrasadas'] ?? 0}') ?? 0;
        return FadeSlideIn(
          index: entry.key,
          child: PressableScale(
            onTap: () => _abrirOperacao(d['operacao_id']),
            child: _overdueRowCard(
              child: ListTile(
                title: Text('${d['nome'] ?? '—'}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: _overdueInk)),
                subtitle: Text('${_tiposOperacaoDash[d['tipo']] ?? d['tipo']} · $qtdAtrasadas '
                    '${pluralPalavra(qtdAtrasadas, "parcela atrasada", "parcelas atrasadas")}',
                    style: TextStyle(color: _overdueInk.withOpacity(0.65))),
                trailing: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['valor_atrasado']}') ?? 0)),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: _overdueInk)),
                    Text('+ ${ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['juros_atraso']}') ?? 0))} juros',
                        style: TextStyle(fontSize: 11, color: _overdueInk.withOpacity(0.65))),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _tabelaContasVencidas() {
    if (_contasVencidas.isEmpty) return const EmptyState(icon: Icons.cancel_outlined, title: 'Nenhuma conta vencida', message: 'Assim que houver contas vencidas, elas aparecerão aqui.');
    return Column(
      children: _contasVencidas.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        final diasAtraso = d['dias_atraso'] ?? 0;
        return FadeSlideIn(
          index: entry.key,
          child: _overdueRowCard(
            child: ListTile(
              onTap: () => _abrirOperacao(d['operacao_id']),
              title: Text('${d['cliente_nome'] ?? '—'}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: _overdueInk)),
              // Somente data (dd/MM/yyyy), sem horário, + dias de atraso.
              subtitle: Text('Venceu em ${formatarDataBr(d['data_vencimento'])} · '
                  '$diasAtraso ${pluralPalavra(diasAtraso is int ? diasAtraso : 0, "dia", "dias")} de atraso',
                  style: TextStyle(color: _overdueInk.withOpacity(0.65))),
              trailing: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['valor_atualizado'] ?? d['valor']}') ?? 0)),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: _overdueInk)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _botaoCobrar(() => _cobrar(d,
                          valorOverride: double.tryParse('${d['valor_atualizado'] ?? d['valor']}'),
                          status: 'atrasado')),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () =>
                            _pagarParcela(d['id'] as int, double.tryParse('${d['valor']}') ?? 0, d),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.mint,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            minimumSize: const Size(0, 0),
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
      }).toList(),
    );
  }

  Widget _tabelaContasAVencer() {
    if (_contasAVencer.isEmpty) return const EmptyState(icon: Icons.error_outline, title: 'Nada a vencer nos próximos 7 dias', message: 'Contas a vencer nesse período aparecerão aqui.');
    return Column(
      children: _contasAVencer.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        return FadeSlideIn(
          index: entry.key,
          child: _receivableRowCard(
            child: ListTile(
              onTap: () => _abrirOperacao(d['operacao_id']),
              title: Text('${d['cliente_nome'] ?? '—'}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: _receivableInk)),
              subtitle: Text('Vence em ${formatarDataBr(d['data_vencimento'])}',
                  style: TextStyle(color: _receivableInk.withOpacity(0.65))),
              trailing: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['valor']}') ?? 0)),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: _receivableInk)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _botaoCobrar(() => _cobrar(d)),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () => _pagarParcela(
                            d['parcela_id'] as int, double.tryParse('${d['valor']}') ?? 0, d),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.mint,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            minimumSize: const Size(0, 0),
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
      }).toList(),
    );
  }

  Widget _tabelaContasHoje() {
    if (_contasHoje.isEmpty) return const EmptyState(icon: Icons.notifications_outlined, title: 'Nada vencendo hoje', message: 'Contas com vencimento hoje aparecerão aqui.');
    return Column(
      children: _contasHoje.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        return FadeSlideIn(
          index: entry.key,
          child: _receivableRowCard(
            child: ListTile(
              onTap: () => _abrirOperacao(d['operacao_id']),
              title: Text('${d['cliente_nome'] ?? '—'}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: _receivableInk)),
              trailing: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${d['valor']}') ?? 0)),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: _receivableInk)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _botaoCobrar(() => _cobrar(d)),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () => _pagarParcela(
                            d['parcela_id'] as int, double.tryParse('${d['valor']}') ?? 0, d),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.mint,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            minimumSize: const Size(0, 0),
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
      }).toList(),
    );
  }
}

const _tiposOperacaoDash = {
  'emprestimo': 'Empréstimo',
  'venda_parcelada': 'Venda Parcelada',
  'troca_cheque': 'Troca de Cheque',
  'outro': 'Outro',
};
