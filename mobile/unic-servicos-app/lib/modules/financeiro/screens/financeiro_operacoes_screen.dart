import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/mini_calendario.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/whatsapp_share.dart';
import '../models/financeiro_models.dart';
import '../services/financeiro_api.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

// Mesmas opções do <select id="opTipo"> em frontend/index.html.
const _tiposOperacao = {
  'emprestimo': 'Empréstimo',
  'venda_parcelada': 'Venda Parcelada',
  'troca_cheque': 'Troca de Cheque',
  'outro': 'Outro',
};
const _tiposJuros = {'simples': 'Simples', 'composto': 'Composto'};
const _modalidades = {
  'parcelado': 'Principal + juros parcelados',
  'somente_juros': 'Somente juros periódicos',
};
const _intervalos = [7, 15, 30];

class FinanceiroOperacoesScreen extends StatefulWidget {
  const FinanceiroOperacoesScreen({super.key});
  @override
  State<FinanceiroOperacoesScreen> createState() => _FinanceiroOperacoesScreenState();
}

class _FinanceiroOperacoesScreenState extends State<FinanceiroOperacoesScreen>
    with ModoDiscretoAware {
  final _api = FinanceiroApi();
  List<Operacao> _operacoes = [];
  // operacaoId -> tem parcela em atraso?
  Set<int> _operacoesComAtraso = {};
  String _filtroStatus = 'todos'; // todos | ativo | quitado | cancelado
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
      // Busca operações e parcelas juntas (igual carregarParcelas() do
      // site) só para saber quais operações têm parcela atrasada e
      // destacar o card em vermelho.
      final resultados = await Future.wait([
        _api.listarOperacoes(),
        _api.listarParcelas(),
      ]);
      final operacoes = resultados[0] as List<Operacao>;
      final parcelas = resultados[1] as List<Parcela>;
      final comAtraso = <int>{};
      for (final p in parcelas) {
        // Usa o cálculo em tempo real (baseado na data de hoje), não o
        // campo `status` cru do backend — ver Parcela.estaAtrasada.
        if (p.estaAtrasada) comAtraso.add(p.operacaoId);
      }
      setState(() {
        _operacoes = operacoes;
        _operacoesComAtraso = comAtraso;
      });
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrirFormulario() async {
    final salvo = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => _OperacaoFormSheet(api: _api),
    );
    if (salvo == true) _carregar();
  }

  Future<void> _abrirDetalhes(Operacao o) async {
    final alterado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OperacaoDetalheScreen(api: _api, operacaoId: o.id)),
    );
    if (alterado == true) _carregar();
  }

  List<Operacao> get _operacoesFiltradas {
    if (_filtroStatus == 'todos') return _operacoes;
    return _operacoes.where((o) => o.status == _filtroStatus).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ResponsiveContent(
        child: Column(
        children: [
          // ---- Filtros por status (não existiam antes; pedido explícito) ----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chipFiltro('todos', 'Todas'),
                  const SizedBox(width: 8),
                  _chipFiltro('ativo', 'Ativas'),
                  const SizedBox(width: 8),
                  _chipFiltro('quitado', 'Quitadas'),
                  const SizedBox(width: 8),
                  _chipFiltro('cancelado', 'Canceladas'),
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
                      : _operacoesFiltradas.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.account_balance_wallet_outlined,
                                title: _filtroStatus == 'todos'
                                    ? 'Nenhuma operação por aqui ainda'
                                    : 'Nenhuma operação nesse status',
                                message: _filtroStatus == 'todos'
                                    ? 'Cadastre sua primeira operação tocando no botão +.'
                                    : 'Não há operações com esse status no momento.',
                              ),
                            ])
                          : ListView.builder(
                              padding: const EdgeInsets.only(top: 4, bottom: 90),
                              itemCount: _operacoesFiltradas.length,
                              itemBuilder: (_, i) {
                                final o = _operacoesFiltradas[i];
                                final temAtraso = _operacoesComAtraso.contains(o.id);
                                final prorrogada = operacaoFoiProrrogada(o.descricao);
                                final cor = temAtraso
                                    ? AppColors.red
                                    : (o.status == 'quitado'
                                        ? AppColors.mint
                                        : (o.status == 'cancelado' ? AppColors.slate : AppColors.primary));
                                final money = Theme.of(context).extension<MoneyTextStyles>()!;
                                return FadeSlideIn(
                                  index: i,
                                  child: PressableScale(
                                    onTap: () => _abrirDetalhes(o),
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      decoration: gradientCardDecoration(cor),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: cor.withOpacity(.15),
                                                  child: Icon(
                                                      temAtraso ? Icons.warning_amber : Icons.account_balance_wallet,
                                                      color: cor, size: 18),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(o.clienteNome ?? '—',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
                                                ),
                                                const SizedBox(width: 8),
                                                StatusBadge(
                                                  label: temAtraso ? 'Atrasado' : o.status[0].toUpperCase() + o.status.substring(1),
                                                  color: cor,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              // Mostra o SALDO ATUALIZADO (valor total menos o que
                                              // já foi pago, seja de parcelas inteiras ou de
                                              // pagamentos avulsos), não o valor total fixo da
                                              // criação — assim o card reflete pagamentos já feitos.
                                              // Quando já existe pagamento parcial, um rótulo
                                              // "Saldo" aparece acima do valor pra deixar claro
                                              // que não é mais o total original do contrato.
                                              child: Builder(builder: (context) {
                                                final temPagamentoParcial = o.modalidade != 'somente_juros' &&
                                                    (o.valorTotal - o.saldoDevedor).abs() > 0.005;
                                                return Column(
                                                  crossAxisAlignment: CrossAxisAlignment.end,
                                                  children: [
                                                    if (temPagamentoParcial)
                                                      Text('Saldo',
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight: FontWeight.w600,
                                                              color: cor.withOpacity(.75))),
                                                    Text(ocultar(ModoDiscreto.financeiro, _moeda.format(o.saldoDevedor)),
                                                        style: money.cardValue.copyWith(color: cor)),
                                                  ],
                                                );
                                              }),
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    '${_tiposOperacao[o.tipo] ?? o.tipo} · ${o.numeroParcelas}x a cada ${o.intervaloDias}d',
                                                    style: money.secondary,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (prorrogada) ...[
                                                  const SizedBox(width: 6),
                                                  const ProrrogadoBadge(),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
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
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: FloatingActionButton(
          onPressed: _abrirFormulario,
          child: const Icon(Icons.add),
      ),
      ),
    );
  }

  Widget _chipFiltro(String valor, String label) => ChoiceChip(
        label: Text(label),
        selected: _filtroStatus == valor,
        onSelected: (_) => setState(() => _filtroStatus = valor),
      );
}

/// Réplica do <div id="modalOperacao"> (formOperacao) do site.
class _OperacaoFormSheet extends StatefulWidget {
  final FinanceiroApi api;
  const _OperacaoFormSheet({required this.api});
  @override
  State<_OperacaoFormSheet> createState() => _OperacaoFormSheetState();
}

class _OperacaoFormSheetState extends State<_OperacaoFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _valor = TextEditingController();
  final _juros = TextEditingController();
  final _multa = TextEditingController(text: '2'); // mesmo default do site (value="2")
  final _parcelas = TextEditingController(text: '1');
  final _descricao = TextEditingController();
  String _tipo = 'emprestimo';
  String _tipoJuros = 'simples';
  String _modalidade = 'parcelado';
  int _intervalo = 30; // default selected no site
  DateTime _dataInicial = DateTime.now(); // opData default = hoje
  List<ClienteFin> _clientes = [];
  ClienteFin? _clienteSelecionado;
  bool _salvando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregarClientes();
  }

  Future<void> _carregarClientes() async {
    try {
      final lista = await widget.api.listarClientes();
      if (mounted) setState(() => _clientes = lista);
    } catch (_) {
      // erro ao carregar clientes é mostrado só se o usuário tentar salvar
    }
  }

  String _fmt(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  // Preview de valores: usa a MESMA regra do backend (services/calculoService.js),
  // pra nunca mostrar pro usuário um total diferente do que vai ser salvo:
  //  - 'parcelado': juros aplicado UMA VEZ sobre o principal (não por
  //    parcela), dividido junto com o principal nas N parcelas.
  //  - 'somente_juros': cada cobrança é só o juro de UM período sobre o
  //    principal (que, na criação, ainda está 100% em aberto).
  String _preview() {
    final valor = double.tryParse(_valor.text.replaceAll(',', '.')) ?? 0;
    final juros = double.tryParse(_juros.text.replaceAll(',', '.')) ?? 0;
    final parcelas = int.tryParse(_parcelas.text) ?? 1;
    if (_modalidade == 'somente_juros') {
      final jurosPeriodo = valor * (juros / 100);
      return 'Principal (fica em aberto): ${_moeda.format(valor)}\n'
          'Juro de cada período: ${_moeda.format(jurosPeriodo)}';
    }
    if (valor <= 0 || parcelas <= 0) {
      final total = valor * (1 + juros / 100);
      return 'Valor total: ${_moeda.format(total)}\nValor por parcela: ${_moeda.format(total)}';
    }
    final total = valor * (1 + juros / 100);
    return 'Valor total: ${_moeda.format(total)}\n'
        'Valor por parcela: ${_moeda.format(total / parcelas)}';
  }

  Map<String, String> _diasCalendario() {
    final parcelas = int.tryParse(_parcelas.text) ?? 1;
    if (parcelas <= 0) return {};
    final datas = calcularDatasVencimento(_dataInicial, _intervalo, parcelas);
    return {for (final d in datas) chaveData(d): 'pendente'};
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_clienteSelecionado == null) {
      setState(() => _erro = 'Selecione um cliente');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    // IMPORTANTE: toda a montagem dos dados (inclusive os double.parse, que
    // podem lançar exceção) fica DENTRO do try — é o que garante que
    // qualquer erro sempre pare o spinner de carregamento e mostre a
    // mensagem, em vez de travar "carregando" para sempre.
    try {
      final operacao = Operacao(
        id: 0,
        clienteId: _clienteSelecionado!.id,
        tipo: _tipo,
        descricao: _descricao.text.trim().isEmpty ? null : _descricao.text.trim(),
        valor: double.parse(_valor.text.replaceAll(',', '.')),
        juros: _juros.text.trim().isEmpty ? 0 : double.parse(_juros.text.replaceAll(',', '.')),
        tipoJuros: _tipoJuros,
        modalidade: _modalidade,
        multa: _multa.text.trim().isEmpty ? 0 : double.parse(_multa.text.replaceAll(',', '.')),
        numeroParcelas: _modalidade == 'somente_juros'
            ? 1
            : int.parse(_parcelas.text.isEmpty ? '1' : _parcelas.text),
        intervaloDias: _intervalo,
        dataInicial: _fmt(_dataInicial),
        valorTotal: 0,
      );
      await widget.api.criarOperacao(operacao);
      if (!mounted) return;

      // Pedido do cliente: assim que a operação é criada, oferecer o
      // compartilhamento da simulação (principal, juros, valor total,
      // parcelas e datas) com o cliente por WhatsApp. Usa os MESMOS
      // valores calculados na prévia (calcularValoresComJuros /
      // calcularDatasVencimento), pra nunca divergir do que foi mostrado
      // na tela antes de salvar.
      final numeroParcelasCalc = operacao.numeroParcelas;
      final datas = calcularDatasVencimento(_dataInicial, _intervalo, numeroParcelasCalc);
      final resultadoJuros = calcularValoresComJuros(
        valor: operacao.valor,
        jurosPercentualMensal: operacao.juros,
        tipoJuros: operacao.tipoJuros,
        dataInicial: _dataInicial,
        datasVencimento: datas,
      );
      final jurosValor = _modalidade == 'somente_juros'
          ? operacao.valor * (operacao.juros / 100)
          : resultadoJuros.jurosTotal;
      final valorTotalCalc = _modalidade == 'somente_juros' ? operacao.valor : resultadoJuros.valorTotal;
      final valorParcelaCalc = _modalidade == 'somente_juros' ? 0.0 : resultadoJuros.valorPorParcela;

      final compartilhar = await showAppAlertDialog<bool>(
        context: context,
        icon: Icons.celebration_outlined,
        accentColor: AppColors.mint,
        title: 'Operação criada!',
        message: 'Deseja compartilhar a simulação com o cliente pelo WhatsApp?',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Agora não'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.chat, size: 18),
            label: const Text('Compartilhar'),
          ),
        ],
      );
      if (compartilhar == true) {
        final mensagem = montarMensagemSimulacaoOperacao(
          clienteNome: _clienteSelecionado!.nome,
          tipo: _tipo,
          modalidade: _modalidade,
          valorPrincipal: operacao.valor,
          jurosPercentual: operacao.juros,
          tipoJuros: _tipoJuros,
          multaPercentual: operacao.multa,
          jurosValor: jurosValor,
          valorTotal: valorTotalCalc,
          numeroParcelas: numeroParcelasCalc,
          valorParcela: valorParcelaCalc,
          dataInicial: _dataInicial,
          datasVencimento: datas,
        );
        await abrirWhatsappMensagem(telefone: _clienteSelecionado!.telefone, mensagem: mensagem);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : 'Não foi possível salvar: $e');
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        // NÃO soma viewInsets.bottom aqui: o wrapper `showAppModalBottomSheet`
        // (lib/shared/motion.dart) já aplica esse respiro do teclado uma vez
        // em volta de TODO modal. Somar de novo aqui duplicava o espaço e
        // deixava um retângulo em branco entre o conteúdo e o teclado.
        bottom: 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: StatefulBuilder(
            builder: (context, setLocalState) {
              void refresh() => setLocalState(() {});
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Nova Operação', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<ClienteFin>(
                    initialValue: _clienteSelecionado,
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    items: _clientes
                        .map((c) => DropdownMenuItem(value: c, child: Text(c.nome)))
                        .toList(),
                    onChanged: (v) => setState(() => _clienteSelecionado = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _tipo,
                    decoration: const InputDecoration(labelText: 'Tipo'),
                    items: _tiposOperacao.entries
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) => setState(() => _tipo = v!),
                  ),
                  const SizedBox(height: 12),
                  // Tipo de cobrança do empréstimo: escolha primeiro, porque
                  // ela decide quais campos abaixo fazem sentido mostrar.
                  Text('Tipo de cobrança', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: _modalidades.entries
                        .map((e) => ButtonSegment(value: e.key, label: Text(e.value, textAlign: TextAlign.center)))
                        .toList(),
                    selected: {_modalidade},
                    onSelectionChanged: (v) {
                      setState(() => _modalidade = v.first);
                      refresh();
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _modalidade == 'somente_juros'
                        ? 'O cliente paga só o juro a cada período. O valor emprestado (principal) continua em aberto até você registrar um pagamento dele.'
                        : 'O principal e os juros são somados e divididos nas parcelas.',
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descricao,
                    decoration: const InputDecoration(labelText: 'Descrição'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _valor,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                              labelText: _modalidade == 'somente_juros' ? 'Principal (R\$)' : 'Valor (R\$)'),
                          onChanged: (_) => refresh(),
                          validator: (v) => (v == null || v.isEmpty) ? 'Informe o valor' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _juros,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                              labelText: _modalidade == 'somente_juros' ? 'Juros por período (%)' : 'Juros (%)'),
                          onChanged: (_) => refresh(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      // "Tipo de Juros" (simples/composto) só faz sentido
                      // quando o juro é aplicado sobre o valor total do
                      // contrato ('parcelado'); em "somente juros" cada
                      // cobrança já é sempre um cálculo simples sobre o
                      // saldo em aberto — por isso o campo some.
                      if (_modalidade != 'somente_juros')
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _tipoJuros,
                            decoration: const InputDecoration(labelText: 'Tipo de Juros'),
                            items: _tiposJuros.entries
                                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                                .toList(),
                            onChanged: (v) => setState(() => _tipoJuros = v!),
                          ),
                        ),
                      if (_modalidade != 'somente_juros') const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _multa,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Multa (%)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      // Na modalidade "somente juros" não existe "quantidade
                      // de parcelas" — cada cobrança só é gerada depois que a
                      // anterior é paga (o valor delas depende de quanto do
                      // principal ainda vai estar em aberto naquela hora).
                      if (_modalidade != 'somente_juros')
                        Expanded(
                          child: TextFormField(
                            controller: _parcelas,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Nº Parcelas'),
                            onChanged: (_) => refresh(),
                          ),
                        ),
                      if (_modalidade != 'somente_juros') const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _dataInicial,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (d != null) {
                              setState(() => _dataInicial = d);
                              refresh();
                            }
                          },
                          child: Text(
                              _modalidade == 'somente_juros'
                                  ? '1ª cobrança: ${formatarDataBr(_dataInicial)}'
                                  : '1ª parc.: ${formatarDataBr(_dataInicial)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _intervalo,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Forma de cobrança'),
                    items: _intervalos
                        .map((d) => DropdownMenuItem(
                              value: d,
                              child: Text(rotuloIntervalo(d),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _intervalo = v!);
                      refresh();
                    },
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_preview(), style: const TextStyle(color: AppColors.primaryDarker)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 6),
                      const Text('Calendário de vencimentos',
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  MiniCalendario(diasStatus: _diasCalendario(), mesInicial: _dataInicial),
                  if (_erro != null) ...[
                    const SizedBox(height: 12),
                    Text(_erro!, style: const TextStyle(color: AppColors.red)),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _salvando ? null : _salvar,
                    child: _salvando
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Criar Operação'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Réplica do <div id="modalDetalhesOperacao"> (visualizar + editar +
/// reagendar parcelas em aberto + lista de parcelas + excluir), com
/// calendário de vencimentos igual ao site.
class OperacaoDetalheScreen extends StatefulWidget {
  final FinanceiroApi api;
  final int operacaoId;
  const OperacaoDetalheScreen({super.key, required this.api, required this.operacaoId});

  @override
  State<OperacaoDetalheScreen> createState() => _OperacaoDetalheScreenState();
}

class _OperacaoDetalheScreenState extends State<OperacaoDetalheScreen>
    with ModoDiscretoAware {
  Map<String, dynamic>? _dados;
  ResumoOperacao? _resumo;
  List<Map<String, dynamic>> _parcelas = [];
  bool _carregando = true;
  bool _editando = false;
  String? _erro;

  // Campos de edição (formEditarOperacao)
  final _valor = TextEditingController();
  final _juros = TextEditingController();
  final _multa = TextEditingController();
  String _tipo = 'emprestimo';
  String _tipoJuros = 'simples';
  String _modalidade = 'parcelado';
  String _status = 'ativo';
  final _descricao = TextEditingController();
  int _intervalo = 30;
  DateTime? _proximaData;
  bool _salvando = false;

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

  /// Compartilha a simulação COMPLETA da operação (principal, juros, valor
  /// total, parcelas) com o cliente por WhatsApp — disponível a qualquer
  /// momento na tela de detalhes, não só na criação.
  Future<void> _compartilharSimulacao() async {
    final d = _dados;
    final resumo = _resumo;
    if (d == null) return;
    final datas = _parcelas
        .map((p) => p['data_vencimento'])
        .where((v) => v != null)
        .toList();
    final mensagem = montarMensagemSimulacaoOperacao(
      clienteNome: d['cliente_nome'],
      tipo: '${d['tipo'] ?? 'outro'}',
      modalidade: _modalidade,
      valorPrincipal: resumo?.principal ?? (double.tryParse('${d['valor']}') ?? 0),
      jurosPercentual: resumo?.jurosPercentual ?? (double.tryParse('${d['juros']}') ?? 0),
      tipoJuros: _tipoJuros,
      multaPercentual: double.tryParse('${d['multa']}') ?? 0,
      jurosValor: _modalidade == 'somente_juros'
          ? (resumo?.proximoJuros ?? 0)
          : (resumo?.jurosTotal ?? 0),
      valorTotal: resumo?.valorTotal ?? (double.tryParse('${d['valor_total']}') ?? 0),
      numeroParcelas: _parcelas.length,
      valorParcela: _parcelas.isEmpty
          ? 0
          : (double.tryParse('${_parcelas.first['valor']}') ?? 0),
      dataInicial: d['data_inicial'] ?? (datas.isNotEmpty ? datas.first : ''),
      datasVencimento: datas,
      // Já recebido até agora (parcelas pagas + pagamentos avulsos), pra
      // mensagem mostrar o saldo ATUALIZADO quando a operação já tiver
      // pagamentos, em vez de sempre repetir o valor total original.
      totalJaPago: resumo?.totalRecebido,
      // Principal ainda em aberto — mostrado ao lado do principal
      // original pra nunca ficar ambíguo qual dos dois é qual.
      valorPrincipalAtualizado: resumo?.principalEmAberto,
    );
    await abrirWhatsappMensagem(telefone: d['cliente_telefone'], mensagem: mensagem);
  }

  /// Compartilha o EXTRATO COMPLETO da operação: valor principal inicial,
  /// valor principal atualizado, todas as parcelas já pagas (com data e
  /// valor de cada uma) e o saldo devedor atualizado.
  Future<void> _compartilharExtratoCompleto() async {
    final d = _dados;
    final resumo = _resumo;
    if (d == null) return;
    final pagas = _parcelas.where((p) => p['status'] == 'pago').toList()
      ..sort((a, b) {
        final na = int.tryParse('${a['numero']}') ?? 0;
        final nb = int.tryParse('${b['numero']}') ?? 0;
        return na.compareTo(nb);
      });
    final parcelasPagas = pagas
        .map((p) => {
              'numero': p['numero'],
              'valor': double.tryParse('${p['valor_pago'] ?? p['valor']}') ?? 0,
              'dataPagamento': p['data_pagamento'],
            })
        .toList();
    final principalInicial = resumo?.principal ?? (double.tryParse('${d['valor']}') ?? 0);
    final principalAtualizado = resumo?.principalEmAberto ?? principalInicial;
    final totalJaPago = resumo?.totalRecebido ?? 0;
    final saldoAtualizado = resumo?.totalAReceber ?? 0;
    final mensagem = montarMensagemExtratoOperacao(
      clienteNome: d['cliente_nome'],
      tipo: '${d['tipo'] ?? 'outro'}',
      valorPrincipalInicial: principalInicial,
      valorPrincipalAtualizado: principalAtualizado,
      jurosPercentual: resumo?.jurosPercentual ?? (double.tryParse('${d['juros']}') ?? 0),
      valorTotalContrato: resumo?.valorTotal ?? (double.tryParse('${d['valor_total']}') ?? 0),
      totalJaPago: totalJaPago,
      saldoAtualizado: saldoAtualizado,
      parcelasPagas: parcelasPagas,
      totalParcelas: _parcelas.length,
    );
    await abrirWhatsappMensagem(telefone: d['cliente_telefone'], mensagem: mensagem);
  }

  /// Compartilha UMA parcela específica (qualquer status: paga, atrasada
  /// ou em aberto) com o contexto completo da operação junto.
  Future<void> _compartilharParcela(Map<String, dynamic> p) async {
    final d = _dados;
    final resumo = _resumo;
    final status = '${p['status'] ?? 'pendente'}';
    String statusReal = status;
    if (status != 'pago') {
      final dataStr = '${p['data_vencimento'] ?? ''}';
      try {
        final soData = dataStr.length >= 10 ? dataStr.substring(0, 10) : dataStr;
        final partes = soData.split('-');
        final dataVenc = DateTime(int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
        final hoje = DateTime.now();
        final hojeSoData = DateTime(hoje.year, hoje.month, hoje.day);
        statusReal = dataVenc.isBefore(hojeSoData) ? 'atrasado' : 'pendente';
      } catch (_) {}
    }
    final mensagem = montarMensagemParcela(
      clienteNome: d?['cliente_nome'],
      numeroParcela: int.tryParse('${p['numero']}') ?? 0,
      totalParcelas: _parcelas.length,
      valorParcela: double.tryParse('${p['valor']}') ?? 0,
      dataVencimento: p['data_vencimento'],
      statusReal: statusReal,
      valorPago: p['valor_pago'] != null ? double.tryParse('${p['valor_pago']}') : null,
      dataPagamento: p['data_pagamento'],
      tipoOperacao: d != null ? '${d['tipo'] ?? 'outro'}' : null,
      valorPrincipal: resumo?.principal,
      valorPrincipalAtualizado: resumo?.principalEmAberto,
      jurosPercentual: resumo?.jurosPercentual,
      valorTotalOperacao: resumo?.valorTotal,
      totalJaRecebido: resumo?.totalRecebido,
      totalAReceber: resumo?.totalAReceber,
    );
    await abrirWhatsappMensagem(telefone: d?['cliente_telefone'], mensagem: mensagem);
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final dados = await widget.api.buscarOperacao(widget.operacaoId);
      final parcelasRaw = (dados['parcelas'] as List?) ?? [];
      final parcelas = parcelasRaw.map((p) => Map<String, dynamic>.from(p)).toList();
      // Ordena sempre pela data de vencimento — não confiamos na ordem que
      // vem do backend — para garantir que "a próxima parcela a vencer"
      // (usada para reagendar) seja SEMPRE a de menor data entre as em
      // aberto, e não simplesmente a primeira da lista.
      parcelas.sort((a, b) {
        final da = '${a['data_vencimento'] ?? ''}';
        final db = '${b['data_vencimento'] ?? ''}';
        return da.compareTo(db);
      });
      setState(() {
        _dados = dados;
        _resumo = dados['resumo'] != null
            ? ResumoOperacao.fromJson(Map<String, dynamic>.from(dados['resumo']))
            : null;
        _parcelas = parcelas;
        _tipo = dados['tipo'] ?? 'emprestimo';
        _tipoJuros = dados['tipo_juros'] ?? 'simples';
        _modalidade = dados['modalidade'] == 'somente_juros' ? 'somente_juros' : 'parcelado';
        _status = dados['status'] ?? 'ativo';
        _valor.text = '${dados['valor'] ?? ''}';
        _juros.text = '${dados['juros'] ?? ''}';
        _multa.text = '${dados['multa'] ?? ''}';
        _descricao.text = '${dados['descricao'] ?? ''}';
        _intervalo = int.tryParse('${dados['intervalo_dias'] ?? 30}') ?? 30;
      });
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _salvarEdicao() async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final body = <String, dynamic>{
        'tipo': _tipo,
        'descricao': _descricao.text.trim(),
        'valor': double.tryParse(_valor.text.replaceAll(',', '.')) ?? 0,
        'juros': double.tryParse(_juros.text.replaceAll(',', '.')) ?? 0,
        'tipo_juros': _tipoJuros,
        'modalidade': _modalidade,
        'multa': double.tryParse(_multa.text.replaceAll(',', '.')) ?? 0,
        'status': _status,
        'intervalo_dias': _intervalo,
      };
      // Sempre manda uma data-base para o backend recalcular as parcelas em
      // aberto: se o usuário escolheu uma nova data (_proximaData), usa ela;
      // senão usa a mesma data de vencimento que a próxima parcela em aberto
      // já tinha (ver _dataBaseReagendamento), para que trocar só a "forma
      // de cobrança" (7x7/15x15/30x30) recalcule as datas a partir da MESMA
      // data, e não de "hoje" ou de outra data qualquer.
      final dataBase = _dataBaseReagendamento();
      if (dataBase != null) {
        body['data_proxima_parcela'] = DateFormat('yyyy-MM-dd').format(dataBase);
      }
      // Obs.: o histórico de prorrogação (quando uma parcela atrasada recebe
      // nova data) é registrado automaticamente pelo backend, não aqui —
      // assim funciona igual para o app e para o site, sem duplicar a nota.
      await widget.api.atualizarOperacao(widget.operacaoId, body);
      if (mounted) {
        // Zera a data escolhida nesta edição — na próxima vez que o
        // usuário abrir "Editar", o campo volta a refletir a parcela em
        // aberto mais próxima de verdade (já recarregada do servidor),
        // em vez de reaproveitar essa escolha antiga.
        setState(() {
          _editando = false;
          _proximaData = null;
        });
        await _carregar();
      }
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : 'Não foi possível salvar: $e');
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _excluir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Excluir operação'),
        content: const Text('Excluir esta operação e suas parcelas?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Excluir')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.removerOperacao(widget.operacaoId);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.mensagem : e.toString())));
      }
    }
  }

  /// "Dar baixa" na cobrança de JUROS (card de cima da lista, ou item da
  /// lista em modalidade parcelado): registra só o juro daquele período.
  /// NUNCA abate principal — isso tem card e ação próprios (ver
  /// `_darBaixaPrincipal`), conforme pedido: os dois botões são
  /// independentes um do outro.
  Future<void> _pagarParcela(Map<String, dynamic> p) async {
    final controller = TextEditingController(text: '${p['valor'] ?? ''}');
    final valorTexto = await showAppBaixaDialog(
      context: context,
      title: 'Pagar cobrança nº ${p['numero']}',
      controller: controller,
    );
    if (valorTexto == null) return;
    try {
      final valor = double.parse(controller.text.replaceAll(',', '.'));
      await widget.api.pagarParcela(p['id'], valorPago: valor);
      await _carregar();
      await _ofertarComprovante(
        contexto: 'Cobrança ${p['numero']}',
        valorPago: valor,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.mensagem : e.toString())));
      }
    }
  }

  /// Busca o saldo restante atualizado (já refletindo o pagamento) e
  /// oferece o modal "Enviar comprovante?" para o cliente da operação.
  Future<void> _ofertarComprovante({
    required String contexto,
    required double valorPago,
  }) async {
    if (!mounted) return;
    final mensagem = montarMensagemComprovantePagamento(
      clienteNome: _dados?['cliente_nome'],
      contexto: contexto,
      valorPago: valorPago,
      saldoRestante: _resumo?.totalAReceber,
      dataPagamento: DateTime.now(),
    );
    await confirmarEnviarComprovante(
      context: context,
      telefone: _dados?['cliente_telefone'],
      mensagem: mensagem,
    );
  }

  /// "Dar baixa" no card do PRINCIPAL (só aparece na modalidade "somente
  /// juros"): quita, total ou parcialmente, o valor emprestado. NUNCA mexe
  /// no juro da cobrança pendente.
  Future<void> _darBaixaPrincipal() async {
    final principalAberto = _resumo?.principalEmAberto ?? 0;
    final controller = TextEditingController(text: principalAberto.toStringAsFixed(2));
    final valorTexto = await showAppBaixaDialog(
      context: context,
      title: 'Dar baixa no principal',
      subtitle: 'Principal em aberto: ${_moeda.format(principalAberto)}',
      controller: controller,
      fieldLabel: 'Valor a abater do principal (R\$)',
    );
    if (valorTexto == null) return;
    try {
      final valor = double.parse(controller.text.replaceAll(',', '.'));
      await widget.api.registrarPagamentoOperacao(widget.operacaoId, valorJuros: 0, valorPrincipal: valor);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Principal atualizado.')));
      }
      await _carregar();
      await _ofertarComprovante(contexto: 'Baixa no principal', valorPago: valor);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.mensagem : e.toString())));
      }
    }
  }

  /// Registra um pagamento direto na operação: juros, principal ou os
  /// dois (misto) — sem precisar de uma parcela. O usuário só digita
  /// quanto pagou de cada; a soma dos dois é o total pago.
  Future<void> _abrirRegistrarPagamento() async {
    final jurosCtrl = TextEditingController();
    final principalCtrl = TextEditingController();
    final obsCtrl = TextEditingController();
    final resumo = _resumo;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocalState) {
          final juros = double.tryParse(jurosCtrl.text.replaceAll(',', '.')) ?? 0;
          final principal = double.tryParse(principalCtrl.text.replaceAll(',', '.')) ?? 0;
          return AlertDialog(
            title: const Text('Registrar pagamento'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (resumo != null)
                    Text('Principal em aberto: ${_moeda.format(resumo.principalEmAberto)}',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: jurosCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Valor de juros pago (R\$)'),
                    onChanged: (_) => setLocalState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: principalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Valor de principal pago (R\$)'),
                    onChanged: (_) => setLocalState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: obsCtrl,
                    decoration: const InputDecoration(labelText: 'Observação (opcional)'),
                  ),
                  const SizedBox(height: 12),
                  Text('Total pago: ${_moeda.format(juros + principal)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
              FilledButton(
                  onPressed: (juros + principal) > 0 ? () => Navigator.pop(dialogContext, true) : null,
                  child: const Text('Confirmar')),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;

    final juros = double.tryParse(jurosCtrl.text.replaceAll(',', '.')) ?? 0;
    final principal = double.tryParse(principalCtrl.text.replaceAll(',', '.')) ?? 0;
    try {
      await widget.api.registrarPagamentoOperacao(
        widget.operacaoId,
        valorJuros: juros,
        valorPrincipal: principal,
        observacao: obsCtrl.text.trim().isEmpty ? null : obsCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Pagamento registrado.')));
      }
      await _carregar();
      await _ofertarComprovante(contexto: 'Pagamento na operação', valorPago: juros + principal);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e is ApiException ? e.mensagem : e.toString())));
      }
    }
  }


  /// IMPORTANTE: não usa cegamente o campo `status` que vem do backend,
  /// porque esse campo só é recalculado no servidor quando a operação é
  /// salva/editada — então uma parcela vencida hoje continuaria aparecendo
  /// como "pendente" (amarela) até o usuário entrar e salvar uma edição.
  /// Em vez disso, calculamos "atrasado" em tempo real comparando a data
  /// de vencimento com a data de hoje, assim que a tela é aberta. Parcelas
  /// já pagas continuam mostrando 'pago', vindo do backend normalmente.
  Map<String, String> _diasCalendarioVisualizacao() {
    final hoje = DateTime.now();
    final hojeSoData = DateTime(hoje.year, hoje.month, hoje.day);
    final mapa = <String, String>{};
    for (final p in _parcelas) {
      final dataStr = p['data_vencimento'] as String?;
      if (dataStr == null) continue;
      final chave = dataStr.substring(0, 10);
      final statusBackend = '${p['status'] ?? 'pendente'}';
      if (statusBackend == 'pago') {
        mapa[chave] = 'pago';
        continue;
      }
      final data = DateTime.parse(chave);
      mapa[chave] = data.isBefore(hojeSoData) ? 'atrasado' : 'pendente';
    }
    return mapa;
  }

  List<Map<String, dynamic>> get _parcelasNaoPagas =>
      _parcelas.where((p) => p['status'] != 'pago').toList();

  /// Data a partir da qual as parcelas em aberto devem ser recalculadas na
  /// prévia (e depois enviadas para salvar):
  /// - se o usuário escolheu uma nova data em "Próxima parcela", usa ela;
  /// - senão, mantém a MESMA data de vencimento que a próxima parcela em
  ///   aberto já tinha (para o caso de o usuário só trocar a forma de
  ///   cobrança, sem mexer na data).
  DateTime? _dataBaseReagendamento() {
    if (_proximaData != null) return _proximaData;
    final naoPagas = _parcelasNaoPagas;
    if (naoPagas.isNotEmpty && naoPagas.first['data_vencimento'] != null) {
      return DateTime.parse((naoPagas.first['data_vencimento'] as String).substring(0, 10));
    }
    return null;
  }

  /// Calendário de prévia da edição: parcelas pagas continuam nas datas
  /// originais, e as parcelas em aberto são SEMPRE recalculadas com o
  /// intervalo (_intervalo) e a data-base (_dataBaseReagendamento) atuais —
  /// atualiza em tempo real a cada mudança de forma de cobrança e/ou data,
  /// mesmo que o usuário só tenha mexido em um dos dois campos.
  Map<String, String> _diasCalendarioEdicao() {
    final pagas = _parcelas.where((p) => p['status'] == 'pago').toList();
    final naoPagas = _parcelasNaoPagas;
    final mapa = <String, String>{
      for (final p in pagas)
        if (p['data_vencimento'] != null) (p['data_vencimento'] as String).substring(0, 10): 'pago'
    };
    final dataBase = _dataBaseReagendamento();
    if (dataBase != null && naoPagas.isNotEmpty) {
      final hoje = DateTime.now();
      final hojeSoData = DateTime(hoje.year, hoje.month, hoje.day);
      final novasDatas = calcularDatasVencimento(dataBase, _intervalo, naoPagas.length);
      for (final d in novasDatas) {
        mapa[chaveData(d)] = d.isBefore(hojeSoData) ? 'atrasado' : 'pendente';
      }
    }
    return mapa;
  }

  DateTime _mesCalendarioEdicao() {
    final dataBase = _dataBaseReagendamento();
    if (dataBase != null) return dataBase;
    final pagas = _parcelas.where((p) => p['status'] == 'pago').toList();
    if (pagas.isNotEmpty && pagas.first['data_vencimento'] != null) {
      return DateTime.parse((pagas.first['data_vencimento'] as String).substring(0, 10));
    }
    return DateTime.now();
  }

  DateTime _mesCalendarioVisualizacao() {
    if (_parcelas.isNotEmpty && _parcelas.first['data_vencimento'] != null) {
      return DateTime.parse((_parcelas.first['data_vencimento'] as String).substring(0, 10));
    }
    return DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da Operação'),
        actions: [
          if (!_carregando && _erro == null && !_editando)
            PopupMenuButton<String>(
              tooltip: 'Compartilhar por WhatsApp',
              icon: const Icon(Icons.share_outlined),
              onSelected: (v) {
                if (v == 'simulacao') _compartilharSimulacao();
                if (v == 'extrato') _compartilharExtratoCompleto();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'simulacao',
                  child: ListTile(
                    leading: Icon(Icons.description_outlined),
                    title: Text('Compartilhar simulação'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'extrato',
                  child: ListTile(
                    leading: Icon(Icons.receipt_long_outlined),
                    title: Text('Extrato completo (parcelas pagas)'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          if (!_carregando && _erro == null)
            TextButton(
              onPressed: () => setState(() => _editando = !_editando),
              // BUG CORRIGIDO: estava com `color: Colors.white` — texto
              // branco sobre a AppBar branca do tema, ou seja, o botão
              // renderizava mas ficava INVISÍVEL. Sem cor fixa, ele usa a
              // cor do tema da AppBar (escura), igual aos outros botões.
              child: Text(_editando ? 'Cancelar' : 'Editar'),
            ),
        ],
      ),
      // SafeArea garante que nada no final da lista (como o botão "Excluir
      // Operação") fique atrás da barra de navegação do Android (gestos ou
      // os 3 botões físicos/virtuais), em qualquer fabricante/versão — sem
      // isso, o Scaffold não reserva esse espaço porque não há
      // bottomNavigationBar nesta tela.
      body: SafeArea(
        bottom: true,
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                : _editando
                    ? _buildEdicao()
                    : _buildVisualizacao(),
      ),
    );
  }

  Widget _buildVisualizacao() {
    final d = _dados!;
    final money = Theme.of(context).extension<MoneyTextStyles>()!;
    final prorrogadaOperacao = operacaoFoiProrrogada('${d['descricao'] ?? ''}');
    final numerosProrrogados = numerosParcelasProrrogadas('${d['descricao'] ?? ''}');
    return ListView(
      // Padding inferior extra (além do que a SafeArea já reserva) como
      // margem de segurança para aparelhos/fabricantes que reportam o
      // inset da barra de navegação de forma imprecisa.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
                      child: Text(d['cliente_nome'] ?? '—',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.text)),
                    ),
                    if (prorrogadaOperacao) const ProrrogadoBadge(),
                  ],
                ),
                const SizedBox(height: 4),
                Text(_tiposOperacao[d['tipo']] ?? '${d['tipo']}',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 12),
                // Título do valor em destaque muda conforme o contexto: some
                // "Total a receber" (saldo já atualizado pelos pagamentos)
                // quando já temos o resumo do backend — é o número que mais
                // importa no dia a dia. O valor total do CONTRATO (fixo,
                // original) continua visível logo abaixo, menor, só como
                // referência, pra não perder essa informação.
                Builder(builder: (context) {
                  final valorTotalContrato = double.tryParse('${d['valor_total']}') ?? 0;
                  final temResumo = _resumo != null;
                  final destaque = temResumo ? _resumo!.totalAReceber : valorTotalContrato;
                  final mostrarValorContrato = temResumo &&
                      _modalidade != 'somente_juros' &&
                      (valorTotalContrato - destaque).abs() > 0.005;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        temResumo ? 'Total a receber' : 'Valor total',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(ocultar(ModoDiscreto.financeiro, _moeda.format(destaque)), style: money.displayValue),
                      if (mostrarValorContrato) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Valor total do contrato: ${ocultar(ModoDiscreto.financeiro, _moeda.format(valorTotalContrato))}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                      ],
                    ],
                  );
                }),
                const Divider(height: 28),
                _linha('Descrição', '${d['descricao'] ?? '—'}'),
                _linha('Multa', '${d['multa'] ?? 0}%'),
                _linha('Status', '${d['status']}'),
                const Divider(height: 28),
                // ---------------------------------------------------------
                // Resumo financeiro separado de verdade — PRINCIPAL, JUROS,
                // PAGO e A RECEBER nunca aparecem misturados num "Valor
                // Total com Juros" só. Vem pronto do backend em `resumo`.
                // ---------------------------------------------------------
                Text(
                  _modalidade == 'somente_juros' ? 'Somente juros periódicos' : 'Principal + juros parcelados',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary),
                ),
                const SizedBox(height: 8),
                if (_resumo != null) ...[
                  _linha('Principal', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.principal))),
                  _linha('Principal já pago', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.principalPago))),
                  _linha('Principal em aberto', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.principalEmAberto))),
                  _linha('Juros', '${_resumo!.jurosPercentual}%'),
                  if (_modalidade == 'somente_juros')
                    _linha('Próximo juro (sobre o saldo em aberto)', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.proximoJuros ?? 0)))
                  else ...[
                    _linha('Juros total do contrato', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.jurosTotal ?? 0))),
                    _linha('Juros já recebidos', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.jurosRecebidos))),
                    _linha('Juros a receber', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.jurosAReceber ?? 0))),
                  ],
                  const Divider(height: 24),
                  _linha('Total já recebido', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.totalRecebido))),
                  _linha('Total a receber', ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.totalAReceber))),
                ] else
                  _linha('Parcelas', '${d['numero_parcelas']}x a cada ${d['intervalo_dias']} dias'),
                const SizedBox(height: 12),
                // O botão de pagamento misto/flexível fica disponível pra
                // TODAS as modalidades — inclusive "somente juros" (é ele
                // que resolve, por exemplo, "o cliente pagou só R$100 de
                // juros", sem precisar bater exatamente com a cobrança
                // pendente).
                OutlinedButton.icon(
                  onPressed: _abrirRegistrarPagamento,
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Registrar pagamento (juros / principal)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          const Icon(Icons.calendar_today, size: 14, color: AppColors.textMuted),
          const SizedBox(width: 6),
          const Text('Calendário de vencimentos',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
        const SizedBox(height: 8),
        MiniCalendario(
            diasStatus: _diasCalendarioVisualizacao(), mesInicial: _mesCalendarioVisualizacao()),
        const SizedBox(height: 20),
        // -----------------------------------------------------------------
        // "Somente juros": card dedicado do PRINCIPAL, com botão de baixa
        // próprio — separado da cobrança de juros. Clicar aqui NUNCA mexe
        // no juro; só abate o principal.
        // -----------------------------------------------------------------
        if (_modalidade == 'somente_juros' && _resumo != null) ...[
          Builder(builder: (context) {
            final quitado = _resumo!.principalEmAberto <= 0.01;
            // Enquanto houver principal em aberto é dinheiro "a receber"
            // (🟩 verde); quando quita, vira uma informação neutra (não é
            // mais um valor pendente).
            final s = MoneyCardColors.of(quitado ? MoneyCardType.neutral : MoneyCardType.receivable);
            return Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [s.backgroundStart, s.backgroundEnd],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: s.border, width: 1),
                boxShadow: [
                  BoxShadow(color: s.shadow, blurRadius: 14, offset: const Offset(0, 6), spreadRadius: -8),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Principal em aberto',
                            style: TextStyle(color: s.inkMuted, fontSize: 12, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Text(ocultar(ModoDiscreto.financeiro, _moeda.format(_resumo!.principalEmAberto)),
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: s.ink)),
                      ],
                    ),
                  ),
                  if (!quitado)
                    FilledButton.tonal(
                      onPressed: _darBaixaPrincipal,
                      style: FilledButton.styleFrom(
                        backgroundColor: s.ink.withOpacity(0.10),
                        foregroundColor: s.ink,
                      ),
                      child: const Text('Dar baixa', style: TextStyle(fontWeight: FontWeight.w700)),
                    )
                  else
                    const StatusBadge(label: 'Quitado', color: AppColors.mint),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
        ],
        Text(_modalidade == 'somente_juros' ? 'Cobrança de juros' : 'Parcelas',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        if (_modalidade == 'somente_juros')
          const Text(
            'A de baixo sem selo "Pago" é a próxima a vencer. A próxima cobrança só aparece depois que essa for paga.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        const SizedBox(height: 8),
        if (_parcelas.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Nenhuma parcela encontrada',
            message: 'Quando houver parcelas cadastradas, elas aparecerão aqui.',
          )
        else if (_modalidade == 'somente_juros' && _parcelas.every((p) => p['status'] == 'pago'))
          const EmptyState(
            icon: Icons.celebration_outlined,
            title: 'Empréstimo quitado 🎉',
            message: 'O principal foi todo pago. Não há mais nenhuma cobrança de juro em aberto.',
          )
        else
          ..._parcelas.map((pm) {
            final cor = statusChequeColor('${pm['status']}');
            final numero = int.tryParse('${pm['numero']}');
            final prorrogada = numero != null && numerosProrrogados.contains(numero);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: cor.withOpacity(.15),
                      child: Text('${pm['numero']}', style: TextStyle(color: cor, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ocultar(ModoDiscreto.financeiro, _moeda.format(double.tryParse('${pm['valor']}') ?? 0)),
                            style: money.cardValue.copyWith(fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          // Data original sempre visível, sem disputar espaço
                          // com o selo de prorrogação (que antes ficava ao
                          // lado do valor e podia sobrepor o resto do card
                          // em telas estreitas ou valores mais longos).
                          Text('Vence ${formatarDataBr(pm['data_vencimento'])}', style: money.secondary),
                          if (prorrogada) ...[
                            const SizedBox(height: 4),
                            const ProrrogadoBadge(),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Compartilhar por WhatsApp',
                      onPressed: () => _compartilharParcela(pm),
                      icon: const Icon(Icons.chat_outlined, size: 20, color: AppColors.mint),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    ),
                    pm['status'] == 'pago'
                        ? const StatusBadge(label: 'Pago', color: AppColors.mint)
                        : TextButton(onPressed: () => _pagarParcela(pm), child: const Text('Dar Baixa')),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _excluir,
          icon: const Icon(Icons.delete_outline, color: AppColors.red),
          label: const Text('Excluir Operação', style: TextStyle(color: AppColors.red)),
          style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.red)),
        ),
      ],
    );
  }

  // Rótulo com Expanded (quebra linha se for muito longo, em vez de
  // estourar a tela) + valor com Flexible alinhado à direita — antes os
  // dois eram Text soltos dentro de um Row, então rótulos longos (ex:
  // "Juros total do contrato") somados a valores grandes causavam
  // overflow horizontal e cortavam informação na tela.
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
              child: Text(
                valor,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );

  Widget _buildEdicao() {
    return StatefulBuilder(
      builder: (context, setLocalState) {
        void refresh() => setLocalState(() {});
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tipo de cobrança', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: _modalidades.entries
                  .map((e) => ButtonSegment(value: e.key, label: Text(e.value, textAlign: TextAlign.center)))
                  .toList(),
              selected: {_modalidade},
              onSelectionChanged: (v) {
                setState(() => _modalidade = v.first);
                refresh();
              },
            ),
            const SizedBox(height: 4),
            const Text(
              'Trocar a modalidade não recalcula as parcelas já geradas — vale para os próximos pagamentos registrados nesta operação.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: _tiposOperacao.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => _tipo = v!),
            ),
            const SizedBox(height: 12),
            TextFormField(
                controller: _descricao, decoration: const InputDecoration(labelText: 'Descrição')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _valor,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor (R\$)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _juros,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Juros (%)'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              if (_modalidade != 'somente_juros')
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _tipoJuros,
                    decoration: const InputDecoration(labelText: 'Tipo de Juros'),
                    items: _tiposJuros.entries
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) => setState(() => _tipoJuros = v!),
                  ),
                ),
              if (_modalidade != 'somente_juros') const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _multa,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Multa (%)'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: const [
                DropdownMenuItem(value: 'ativo', child: Text('Ativo')),
                DropdownMenuItem(value: 'quitado', child: Text('Quitado')),
                DropdownMenuItem(value: 'cancelado', child: Text('Cancelado')),
              ],
              onChanged: (v) => setState(() => _status = v!),
            ),
            const SizedBox(height: 20),
            const Text('Data de vencimento da próxima parcela',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const Text(
              'Parcelas já pagas não são afetadas. Ao alterar a data ou a forma '
              'de cobrança abaixo, TODAS as parcelas em aberto são recalculadas '
              'automaticamente a partir daqui.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _parcelasNaoPagas.isEmpty
                      ? null
                      : () async {
                          final dataAtual = _dataBaseReagendamento() ?? DateTime.now();
                          final d = await showDatePicker(
                            context: context,
                            initialDate: dataAtual,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (d != null) {
                            setState(() => _proximaData = d);
                            refresh();
                          }
                        },
                  child: Builder(builder: (_) {
                    final dataBase = _dataBaseReagendamento();
                    final texto = dataBase == null
                        ? 'Nenhuma parcela em aberto'
                        : 'Próxima parcela a vencer: ${DateFormat('dd/MM/yyyy').format(dataBase)}';
                    return Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis);
                  }),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _intervalo,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Forma de cobrança'),
              items: _intervalos
                  .map((d) => DropdownMenuItem(
                        value: d,
                        child: Text(rotuloIntervalo(d),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (v) {
                setState(() => _intervalo = v!);
                refresh();
              },
            ),
            const SizedBox(height: 12),
            Row(children: [
              const Icon(Icons.calendar_today, size: 14, color: AppColors.textMuted),
              const SizedBox(width: 6),
              const Text('Prévia do calendário',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
            const SizedBox(height: 8),
            MiniCalendario(diasStatus: _diasCalendarioEdicao(), mesInicial: _mesCalendarioEdicao()),
            if (_erro != null) ...[
              const SizedBox(height: 12),
              Text(_erro!, style: const TextStyle(color: AppColors.red)),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _salvando ? null : _salvarEdicao,
              child: _salvando
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Salvar Alterações'),
            ),
          ],
        );
      },
    );
  }
}
