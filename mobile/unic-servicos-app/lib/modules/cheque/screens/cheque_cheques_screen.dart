import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/whatsapp_share.dart';
import '../models/cheque_models.dart';
import '../services/cheque_api.dart';
import 'cheque_detalhe_screen.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
const _statusOpcoes = ['pendente', 'pago', 'atrasado', 'cancelado'];

class ChequeChequesScreen extends StatefulWidget {
  const ChequeChequesScreen({super.key});
  @override
  State<ChequeChequesScreen> createState() => _ChequeChequesScreenState();
}

class _ChequeChequesScreenState extends State<ChequeChequesScreen>
    with ModoDiscretoAware {
  final _api = ChequeApi();
  List<Cheque> _cheques = [];
  String? _filtroStatus;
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

  /// Compartilha o STATUS do cheque (pendente / vencendo / atrasado /
  /// pago) com o cliente por WhatsApp, sempre com todos os dados
  /// importantes do cheque juntos.
  Future<void> _compartilhar(Cheque c) async {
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

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final lista = await _api.listarCheques(status: _filtroStatus);
      setState(() => _cheques = lista);
    } catch (e) {
      setState(() => _erro = e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrirFormulario({Cheque? existente}) async {
    final salvo = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: ChequeFormSheet(api: _api, existente: existente),
      ),
    );
    if (salvo == true) _carregar();
  }

  // Abre a tela de Detalhes do Cheque (ver / compartilhar / editar), no
  // mesmo padrão usado no módulo TrocaContas ao tocar num card da lista
  // de Operações.
  void _abrirDetalhes(Cheque c) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ChequeDetalheScreen(api: _api, chequeId: c.id)))
        .then((_) => _carregar());
  }

  Future<void> _mudarStatus(Cheque c) async {
    final novo = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _statusOpcoes
                .map((s) => ListTile(
                      title: Text(s[0].toUpperCase() + s.substring(1)),
                      leading: Icon(Icons.circle, size: 12, color: statusChequeColor(s)),
                      onTap: () => Navigator.pop(context, s),
                    ))
                .toList(),
          ),
        ),
      ),
    );
    if (novo == null) return;
    try {
      await _api.atualizarStatusCheque(c.id, novo);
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
                  ChoiceChip(
                    label: const Text('Todos'),
                    selected: _filtroStatus == null,
                    onSelected: (_) {
                      setState(() => _filtroStatus = null);
                      _carregar();
                    },
                  ),
                  const SizedBox(width: 8),
                  ..._statusOpcoes.map((s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s[0].toUpperCase() + s.substring(1)),
                          selected: _filtroStatus == s,
                          onSelected: (_) {
                            setState(() => _filtroStatus = s);
                            _carregar();
                          },
                        ),
                      )),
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
                      : _cheques.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.receipt_long_outlined,
                                title: _filtroStatus == null
                                    ? 'Nenhum cheque por aqui ainda'
                                    : 'Nenhum cheque "${_filtroStatus![0].toUpperCase()}${_filtroStatus!.substring(1)}"',
                                message: _filtroStatus == null
                                    ? 'Cadastre seu primeiro cheque tocando no botão +.'
                                    : 'Não há cheques com esse status no momento.',
                              ),
                            ])
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90, top: 4),
                              itemCount: _cheques.length,
                              itemBuilder: (_, i) {
                                final c = _cheques[i];
                                final cor = statusChequeColor(c.statusReal);
                                // Valor do juros em R$ (não só o %): a diferença entre o
                                // valor de face do cheque e o valor líquido calculado pelo
                                // backend — é literalmente "quanto de juros esse cheque
                                // está rendendo", em reais, sempre atualizado com o que
                                // veio na última sincronização.
                                final jurosValorReais = c.valor - c.valorLiquido;
                                final money = Theme.of(context).extension<MoneyTextStyles>()!;
                                return FadeSlideIn(
                                  index: i,
                                  child: PressableScale(
                                    onTap: () => _abrirDetalhes(c),
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      decoration: gradientCardDecoration(cor),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    c.clienteNome ?? '—',
                                                    style: const TextStyle(
                                                        fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                StatusBadge(
                                                  label: c.statusReal[0].toUpperCase() + c.statusReal.substring(1),
                                                  color: cor,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: Text(ocultar(ModoDiscreto.cheque, _moeda.format(c.valor)),
                                                  style: money.cardValue.copyWith(color: cor)),
                                            ),
                                            const SizedBox(height: 10),
                                            // Wrap em vez de Row: cada informação é um "chip" que
                                            // quebra para a linha de baixo sozinho quando não cabe
                                            // na largura da tela, em vez de cortar texto ou
                                            // estourar a borda do card em telas estreitas.
                                            Wrap(
                                              spacing: 14,
                                              runSpacing: 6,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: [
                                                _ChequeInfoChip(
                                                  icon: Icons.percent_rounded,
                                                  text: '${c.taxaJuros.toStringAsFixed(2)}% a.m.',
                                                  style: money.secondary,
                                                ),
                                                _ChequeInfoChip(
                                                  icon: Icons.trending_up_rounded,
                                                  text:
                                                      '${jurosValorReais >= 0 ? '+' : '-'} ${ocultar(ModoDiscreto.cheque, _moeda.format(jurosValorReais.abs()))} de juros',
                                                  style: money.secondary,
                                                ),
                                                _ChequeInfoChip(
                                                  icon: Icons.calendar_today_outlined,
                                                  text: 'Emitido em ${formatarDataBr(c.dataEmissao)}',
                                                  style: money.secondary,
                                                ),
                                                _ChequeInfoChip(
                                                  icon: Icons.timelapse_rounded,
                                                  text: 'Prazo: ${prazoChequeLabel(c.dataEmissao, c.dataVencimento)}',
                                                  style: money.secondary,
                                                ),
                                                _ChequeInfoChip(
                                                  icon: Icons.event_outlined,
                                                  text: 'Vence em ${formatarDataBr(c.dataVencimento)}',
                                                  style: money.secondary,
                                                ),
                                                _ChequeInfoChip(
                                                  icon: Icons.account_balance_wallet_outlined,
                                                  text: 'Líquido ${ocultar(ModoDiscreto.cheque, _moeda.format(c.valorLiquido))}',
                                                  style: money.secondary,
                                                ),
                                              ],
                                            ),
                                            // Botões de ação MOVIDOS para uma linha própria, abaixo
                                            // de todas as informações do card — antes ficavam
                                            // espremidos ao lado do texto (mesma linha de "Vence
                                            // em"/"líquido") e cortavam parte das informações.
                                            const Divider(height: 20),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                Tooltip(
                                                  message: 'Compartilhar por WhatsApp',
                                                  child: Material(
                                                    color: AppColors.mintLight,
                                                    shape: const CircleBorder(),
                                                    clipBehavior: Clip.antiAlias,
                                                    child: InkWell(
                                                      onTap: () => _compartilhar(c),
                                                      child: const SizedBox(
                                                        width: 36,
                                                        height: 36,
                                                        child: Icon(Icons.chat_outlined, size: 17, color: AppColors.mintDark),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                EditIconButton(
                                                  size: 36,
                                                  onPressed: () => _abrirFormulario(existente: c),
                                                ),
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
}

class ChequeFormSheet extends StatefulWidget {
  final ChequeApi api;
  final Cheque? existente;
  const ChequeFormSheet({super.key, required this.api, this.existente});
  @override
  State<ChequeFormSheet> createState() => _ChequeFormSheetState();
}

class _ChequeFormSheetState extends State<ChequeFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _numeroCheque = TextEditingController();
  final _valor = TextEditingController();
  final _taxa = TextEditingController();
  final _obs = TextEditingController();
  DateTime _dataEmissao = DateTime.now();
  DateTime _dataVencimento = DateTime.now().add(const Duration(days: 30));
  List<ClienteCheque> _clientes = [];
  ClienteCheque? _clienteSelecionado;
  Map<String, dynamic>? _simulacao;
  bool _salvando = false;
  String? _erro;

  bool get _editando => widget.existente != null;

  @override
  void initState() {
    super.initState();
    if (widget.existente != null) {
      final c = widget.existente!;
      _numeroCheque.text = c.numeroCheque ?? '';
      _valor.text = c.valor.toString();
      _taxa.text = c.taxaJuros.toString();
      _obs.text = c.observacoes ?? '';
      _dataEmissao = DateTime.parse(c.dataEmissao.substring(0, 10));
      _dataVencimento = DateTime.parse(c.dataVencimento.substring(0, 10));
    }
    _carregarClientes();
  }

  Future<void> _carregarClientes() async {
    final lista = await widget.api.listarClientes();
    setState(() {
      _clientes = lista;
      if (widget.existente != null) {
        final id = widget.existente!.clienteId;
        try {
          _clienteSelecionado = lista.firstWhere((c) => c.id == id);
        } catch (_) {}
      }
    });
    _simular();
  }

  Future<void> _simular() async {
    if (_valor.text.isEmpty || _taxa.text.isEmpty) return;
    try {
      final resultado = await widget.api.simularCheque(
        valor: double.parse(_valor.text.replaceAll(',', '.')),
        taxaJuros: double.parse(_taxa.text.replaceAll(',', '.')),
        dataEmissao: _fmt(_dataEmissao),
        dataVencimento: _fmt(_dataVencimento),
      );
      setState(() => _simulacao = resultado);
    } catch (_) {}
  }

  // Formato "de máquina" (yyyy-MM-dd), usado SOMENTE para falar com a
  // API — nunca deve aparecer na tela para o usuário.
  String _fmt(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  // Formato brasileiro (dd/MM/yyyy), usado em tudo que o usuário vê.
  String _fmtExibicao(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

  Future<void> _selecionarData(bool emissao) async {
    final selecionada = await showDatePicker(
      context: context,
      initialDate: emissao ? _dataEmissao : _dataVencimento,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(data: AppTheme.cheque(), child: child!),
    );
    if (selecionada == null) return;
    setState(() {
      if (emissao) {
        _dataEmissao = selecionada;
      } else {
        _dataVencimento = selecionada;
      }
    });
    _simular();
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate() || _clienteSelecionado == null) {
      if (_clienteSelecionado == null) setState(() => _erro = 'Selecione um cliente');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final cheque = Cheque(
        id: widget.existente?.id ?? 0,
        clienteId: _clienteSelecionado!.id,
        numeroCheque: _numeroCheque.text.trim().isEmpty ? null : _numeroCheque.text.trim(),
        valor: double.parse(_valor.text.replaceAll(',', '.')),
        taxaJuros: double.parse(_taxa.text.replaceAll(',', '.')),
        dataEmissao: _fmt(_dataEmissao),
        dataVencimento: _fmt(_dataVencimento),
        valorLiquido: 0,
        status: widget.existente?.status ?? 'pendente',
        observacoes: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
      );
      if (_editando) {
        await widget.api.atualizarCheque(widget.existente!.id, cheque);
      } else {
        await widget.api.criarCheque(cheque);
        if (mounted) {
          // Pedido do cliente: ao cadastrar um cheque novo, oferecer o
          // compartilhamento da simulação (valor, taxa, desconto, valor
          // líquido e datas) com o cliente por WhatsApp.
          final desconto = double.tryParse('${_simulacao?['desconto'] ?? 0}') ?? 0;
          final valorLiquido = double.tryParse('${_simulacao?['valorLiquido'] ?? 0}') ??
              (cheque.valor - desconto);
          final compartilhar = await showAppAlertDialog<bool>(
            context: context,
            icon: Icons.celebration_outlined,
            accentColor: ChequeColors.primary,
            title: 'Cheque cadastrado!',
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
                  backgroundColor: ChequeColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.chat, size: 18),
                label: const Text('Compartilhar'),
              ),
            ],
          );
          if (compartilhar == true) {
            final mensagem = montarMensagemSimulacaoCheque(
              clienteNome: _clienteSelecionado!.nome,
              numeroCheque: cheque.numeroCheque,
              valor: cheque.valor,
              taxaJuros: cheque.taxaJuros,
              desconto: desconto,
              valorLiquido: valorLiquido,
              dataEmissao: cheque.dataEmissao,
              dataVencimento: cheque.dataVencimento,
            );
            await abrirWhatsappMensagem(
                telefone: _clienteSelecionado!.telefone, mensagem: mensagem);
          }
        }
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
        // NÃO soma viewInsets.bottom aqui: `showAppModalBottomSheet` já
        // aplica esse respiro do teclado uma vez em volta de TODO modal.
        bottom: 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_editando ? 'Editar cheque' : 'Novo cheque', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              DropdownButtonFormField<ClienteCheque>(
                initialValue: _clienteSelecionado,
                decoration: const InputDecoration(labelText: 'Cliente *'),
                items: _clientes
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.nome)))
                    .toList(),
                onChanged: (v) => setState(() => _clienteSelecionado = v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _numeroCheque,
                decoration: const InputDecoration(labelText: 'Número do cheque'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _valor,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor (R\$) *'),
                onChanged: (_) => _simular(),
                validator: (v) => (v == null || v.isEmpty) ? 'Informe o valor' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _taxa,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Taxa de juros mensal (%) *'),
                onChanged: (_) => _simular(),
                validator: (v) => (v == null || v.isEmpty) ? 'Informe a taxa' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _selecionarData(true),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text('Emissão: ${_fmtExibicao(_dataEmissao)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _selecionarData(false),
                      icon: const Icon(Icons.event_available_outlined, size: 18),
                      label: Text('Vencimento: ${_fmtExibicao(_dataVencimento)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Prazo do cheque calculado ao vivo (emissão -> vencimento),
              // mesma lógica exibida depois na listagem.
              Text(
                'Prazo: ${prazoChequeLabel(_fmt(_dataEmissao), _fmt(_dataVencimento))}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textSoft),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _obs,
                decoration: const InputDecoration(labelText: 'Observações'),
                maxLines: 2,
              ),
              if (_simulacao != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Valor líquido estimado: '
                    '${_moeda.format((_simulacao!['valorLiquido'] ?? 0) as num)}\n'
                    'Desconto: ${_moeda.format((_simulacao!['desconto'] ?? 0) as num)}',
                    style: TextStyle(color: ChequeColors.primaryDark, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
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
                    : const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Chip" de informação (ícone + texto) usado nos cards da listagem de
/// cheques. É desenhado para nunca estourar a largura do card: o texto usa
/// [Flexible] com reticências como última linha de defesa, e o próprio
/// widget é pensado para viver dentro de um [Wrap], que já joga o chip
/// inteiro para a linha de baixo quando ele não cabe ao lado dos outros —
/// por isso a informação nunca é cortada de verdade em telas estreitas,
/// só reorganizada.
class _ChequeInfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final TextStyle style;
  const _ChequeInfoChip({required this.icon, required this.text, required this.style});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width - 64),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.textSoft),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
