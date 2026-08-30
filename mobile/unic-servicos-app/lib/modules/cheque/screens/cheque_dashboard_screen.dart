import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../models/cheque_models.dart';
import '../services/cheque_api.dart';
import 'cheque_detalhe_screen.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

class ChequeDashboardScreen extends StatefulWidget {
  const ChequeDashboardScreen({super.key});
  @override
  State<ChequeDashboardScreen> createState() => _ChequeDashboardScreenState();
}

class _ChequeDashboardScreenState extends State<ChequeDashboardScreen>
    with ModoDiscretoAware {
  final _api = ChequeApi();
  ResumoDashboardCheque? _resumo;
  List<Cheque> _alertas = [];
  List<dynamic> _graficoStatus = [];
  List<dynamic> _topClientes = [];
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
    DataRefreshBus.instance.addListener(_aoMudarDados);
    escutarModoDiscreto(ModoDiscreto.cheque);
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

  // Mesmo padrão do TrocaContas: tocar num card do dashboard abre a tela
  // de detalhes do item (aqui, do cheque) para visualizar, compartilhar
  // ou editar.
  void _abrirDetalhes(Cheque c) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ChequeDetalheScreen(api: _api, chequeId: c.id)))
        .then((_) => _carregar());
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final resultados = await Future.wait([
        _api.resumoDashboard(),
        _api.alertasVencimento(dias: 7),
        _api.graficoStatus(),
      ]);
      // Top Clientes deste módulo: reaproveita o relatório "por cliente"
      // (mesma rota já usada na aba Relatórios), ordenado do maior valor
      // em cheques para o menor — igual ao "Top Clientes por Dívida" do
      // TrocaContas. Buscado à parte para não travar o resto do dashboard
      // caso essa rota específica falhe.
      List<dynamic> topClientes = [];
      try {
        final porCliente = await _api.relatorioPorCliente();
        final copia = porCliente.map((e) => Map<String, dynamic>.from(e)).toList();
        copia.sort((a, b) => (double.tryParse('${b['valor_total'] ?? 0}') ?? 0)
            .compareTo(double.tryParse('${a['valor_total'] ?? 0}') ?? 0));
        topClientes = copia.take(5).toList();
      } catch (_) {}
      setState(() {
        _resumo = resultados[0] as ResumoDashboardCheque;
        _alertas = resultados[1] as List<Cheque>;
        _graficoStatus = resultados[2] as List<dynamic>;
        _topClientes = topClientes;
      });
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _carregar,
      child: _carregando
          ? const SkeletonList(itemCount: 6, itemHeight: 90)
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
                    // ---- réplica dos 4 .stat-card do dashboard.html ----
                    // Cada card usa a SUPERFÍCIE (não o texto) para indicar o
                    // tipo do valor: 🟨 já recebido · 🟩 a receber · 🟥
                    // vencido/atrasado — mesmo padrão do módulo Financeiro.
                    // A grade escolhe sozinha o número de colunas conforme a
                    // largura disponível (celular, tablet, desktop/web).
                    MoneyStatGrid(children: [
                        _card(0, 'A Receber', _resumo?.aReceber ?? 0,
                            MoneyCardType.receivable,
                            Icons.inbox, '${_resumo?.qtdPendente ?? 0} cheques pendentes'),
                        _card(1, 'Total Recebido', _resumo?.totalRecebido ?? 0,
                            MoneyCardType.received, Icons.check_circle,
                            '${_resumo?.qtdPago ?? 0} cheques pagos'),
                        _card(2, 'Lucro Realizado', _resumo?.lucroRealizado ?? 0,
                            MoneyCardType.received, Icons.trending_up, 'Já recebido em taxas'),
                        _card(3, 'Em Atraso', _resumo?.totalAtrasado ?? 0, MoneyCardType.overdue,
                            Icons.warning_amber, '${_resumo?.qtdAtrasado ?? 0} cheques atrasados'),
                    ]),

                    const SizedBox(height: 20),
                    Text('Cheques por status', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_graficoStatus.isEmpty)
                      EmptyState(
                        icon: Icons.pie_chart_outline,
                        title: 'Sem dados suficientes ainda',
                        message: 'O gráfico aparecerá assim que houver cheques cadastrados.',
                      )
                    else
                      Builder(builder: (context) {
                        final total = _graficoStatus.fold<int>(
                            0, (s, raw) => s + (int.tryParse('${Map<String, dynamic>.from(raw)['quantidade']}') ?? 0));
                        return SizedBox(
                          height: 190,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              PieChart(
                                PieChartData(
                                  sectionsSpace: 3,
                                  centerSpaceRadius: 46,
                                  startDegreeOffset: -90,
                                  sections: _graficoStatus.map((raw) {
                                    final d = Map<String, dynamic>.from(raw);
                                    final status = '${d['status']}';
                                    final qtd = int.tryParse('${d['quantidade']}') ?? 0;
                                    return PieChartSectionData(
                                      color: statusChequeColor(status),
                                      value: qtd.toDouble(),
                                      title: '$qtd',
                                      radius: 54,
                                      titlePositionPercentageOffset: 0.62,
                                      titleStyle: const TextStyle(
                                          color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                                    );
                                  }).toList(),
                                ),
                                swapAnimationDuration: const Duration(milliseconds: 400),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('$total', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text)),
                                  const Text('total', style: TextStyle(fontSize: 11, color: AppColors.textSoft, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    if (_graficoStatus.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: _graficoStatus.map((raw) {
                          final d = Map<String, dynamic>.from(raw);
                          final status = '${d['status']}';
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                      color: statusChequeColor(status), shape: BoxShape.circle)),
                              const SizedBox(width: 4),
                              Text(status, style: const TextStyle(fontSize: 12)),
                            ],
                          );
                        }).toList(),
                      ),
                    ],

                    const SizedBox(height: 24),
                    _secaoCheque(context, Icons.emoji_events, 'Top Clientes',
                        badge: '${_resumo?.totalClientes ?? 0} '
                            '${pluralPalavra(_resumo?.totalClientes ?? 0, "cliente cadastrado", "clientes cadastrados")}'),
                    _tabelaTopClientes(),

                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Icon(Icons.access_time, size: 18, color: AppColors.textMuted),
                        const SizedBox(width: 6),
                        Text('Alertas de vencimento (próximos 7 dias)',
                            style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_alertas.isEmpty)
                      EmptyState(
                        icon: Icons.event_available_outlined,
                        title: 'Nenhum cheque vencendo em breve',
                        message: 'Cheques com vencimento nos próximos 7 dias aparecerão aqui.',
                      )
                    else
                      ..._alertas.asMap().entries.map((entry) => FadeSlideIn(
                            index: entry.key,
                            child: PressableScale(
                              onTap: () => _abrirDetalhes(entry.value),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                decoration: gradientCardDecoration(statusChequeColor(entry.value.status), radius: 14),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: statusChequeColor(entry.value.status).withOpacity(.15),
                                    child: Icon(Icons.receipt_long,
                                        color: statusChequeColor(entry.value.status)),
                                  ),
                                  title: Text(entry.value.clienteNome ?? '—'),
                                  subtitle: Text('Vence em ${formatarDataBr(entry.value.dataVencimento)}'),
                                  trailing: Text(ocultar(ModoDiscreto.cheque, _moeda.format(entry.value.valor))),
                                ),
                              ),
                            ),
                          )),
                    const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _card(int index, String titulo, double valor, MoneyCardType tipo, IconData icone, String sub) {
    return MoneyStatCard(
      index: index,
      type: tipo,
      icon: icone,
      title: titulo,
      value: valor,
      format: (v) => ocultar(ModoDiscreto.cheque, _moeda.format(v)),
      subtitle: sub,
    );
  }

  Widget _secaoCheque(BuildContext context, IconData icone, String titulo, {String? badge}) {
    final cor = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icone, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 6),
          Expanded(child: Text(titulo, style: Theme.of(context).textTheme.titleMedium)),
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: cor.withOpacity(0.25)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.people_alt, size: 13, color: cor),
                  const SizedBox(width: 4),
                  Text(badge,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cor)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Réplica do "Top Clientes por Dívida" do TrocaContas: nome do cliente,
  // quantidade de cheques e valor total em destaque, do maior para o
  // menor valor — mesmas informações (nome, quantidade, valor destacado)
  // no mesmo padrão visual de card.
  Widget _tabelaTopClientes() {
    if (_topClientes.isEmpty) {
      return const EmptyState(
        icon: Icons.emoji_events_outlined,
        title: 'Nenhum cliente com cheques cadastrados',
        message: 'Quando houver cheques cadastrados, os principais clientes aparecerão aqui.',
      );
    }
    final cor = Theme.of(context).colorScheme.primary;
    return Column(
      children: _topClientes.asMap().entries.map((entry) {
        final d = Map<String, dynamic>.from(entry.value);
        final qtd = int.tryParse('${d['qtd_cheques'] ?? 0}') ?? 0;
        return FadeSlideIn(
          index: entry.key,
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            decoration: gradientCardDecoration(cor, radius: 14),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: cor.withOpacity(.12),
                child: Icon(Icons.emoji_events, color: cor, size: 18),
              ),
              title: Text('${d['cliente'] ?? '—'}'),
              subtitle: Text('$qtd ${pluralPalavra(qtd, "cheque", "cheques")}'),
              trailing: Text(
                ocultar(ModoDiscreto.cheque, _moeda.format(double.tryParse('${d['valor_total']}') ?? 0)),
                style: TextStyle(fontWeight: FontWeight.w700, color: cor),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
