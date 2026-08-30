import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../shared/theme.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../services/cheque_api.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

class ChequeRelatoriosScreen extends StatefulWidget {
  const ChequeRelatoriosScreen({super.key});
  @override
  State<ChequeRelatoriosScreen> createState() => _ChequeRelatoriosScreenState();
}

class _ChequeRelatoriosScreenState extends State<ChequeRelatoriosScreen>
    with SingleTickerProviderStateMixin, ModoDiscretoAware {
  final _api = ChequeApi();
  late final TabController _tabController = TabController(length: 2, vsync: this);
  List<dynamic> _porCliente = [];
  List<dynamic> _porBanco = [];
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
    _tabController.dispose();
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
      final porCliente = await _api.relatorioPorCliente();
      final porBanco = await _api.relatorioPorBanco();
      setState(() {
        _porCliente = porCliente;
        _porBanco = porBanco;
      });
    } catch (e) {
      setState(() => _erro = e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabController,
          labelColor: Theme.of(context).colorScheme.primary,
          tabs: const [
            Tab(text: 'Por cliente'),
            Tab(text: 'Por banco'),
          ],
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
                  ? Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _lista(_porCliente, 'cliente'),
                        _lista(_porBanco, 'banco'),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _lista(List<dynamic> itens, String chaveNome) {
    if (itens.isEmpty) {
      return EmptyState(
        icon: Icons.bar_chart_outlined,
        title: 'Sem dados para exibir',
        message: 'Quando houver cheques cadastrados, o relatório aparecerá aqui.',
      );
    }
    final money = Theme.of(context).extension<MoneyTextStyles>()!;
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: itens.length,
        itemBuilder: (_, i) {
          final item = itens[i] as Map<String, dynamic>;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text('${item[chaveNome] ?? "—"}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${item['qtd_cheques'] ?? 0} cheque(s)', style: money.label),
              trailing: Text(
                ocultar(ModoDiscreto.cheque, _moeda.format(double.tryParse('${item['valor_total'] ?? 0}') ?? 0)),
                style: money.cardValue.copyWith(fontSize: 16),
              ),
            ),
          );
        },
      ),
    );
  }
}
