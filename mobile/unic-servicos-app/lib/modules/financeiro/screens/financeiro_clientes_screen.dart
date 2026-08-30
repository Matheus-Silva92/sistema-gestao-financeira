import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../shared/theme.dart';
import '../../../shared/formatters.dart';
import '../../../shared/motion.dart';
import '../../../shared/refresh_bus.dart';
import '../../../shared/privacy_mode.dart';
import '../models/financeiro_models.dart';
import '../services/financeiro_api.dart';
import 'financeiro_operacoes_screen.dart' show OperacaoDetalheScreen;

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

// Mesmos rótulos usados na aba Operações (const local, já que o mapa de lá
// é privado ao outro arquivo).
const _tiposOperacaoCliente = {
  'emprestimo': 'Empréstimo',
  'venda_parcelada': 'Venda Parcelada',
  'troca_cheque': 'Troca de Cheque',
  'outro': 'Outro',
};

enum _FiltroCliente { todos, comOperacoes, semOperacoes, atrasados }

class FinanceiroClientesScreen extends StatefulWidget {
  const FinanceiroClientesScreen({super.key});
  @override
  State<FinanceiroClientesScreen> createState() => _FinanceiroClientesScreenState();
}

class _FinanceiroClientesScreenState extends State<FinanceiroClientesScreen>
    with ModoDiscretoAware {
  final _api = FinanceiroApi();
  final _busca = TextEditingController();
  List<ClienteFin> _clientes = [];
  bool _carregando = true;
  String? _erro;
  _FiltroCliente _filtro = _FiltroCliente.todos;

  @override
  void initState() {
    super.initState();
    _carregar();
    _busca.addListener(() => setState(() {}));
    // Recarrega sozinha sempre que qualquer tela mudar dados (criar/editar
    // cliente, pagar parcela que muda o status "atrasado" do cliente etc.).
    DataRefreshBus.instance.addListener(_aoMudarDados);
    escutarModoDiscreto(ModoDiscreto.financeiro);
  }

  @override
  void dispose() {
    _busca.dispose();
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
      final lista = await _api.listarClientes();
      setState(() => _clientes = lista);
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  // Filtros + pesquisa aplicados localmente (a API de listagem de
  // clientes não aceita parâmetros de busca/filtro no backend atual),
  // então filtramos em memória sobre a lista já carregada.
  List<ClienteFin> get _clientesFiltrados {
    var lista = _clientes;
    switch (_filtro) {
      case _FiltroCliente.comOperacoes:
        lista = lista.where((c) => c.totalOperacoes > 0).toList();
        break;
      case _FiltroCliente.semOperacoes:
        lista = lista.where((c) => c.totalOperacoes == 0).toList();
        break;
      case _FiltroCliente.atrasados:
        lista = lista.where((c) => c.operacoesAtrasadas > 0).toList();
        break;
      case _FiltroCliente.todos:
        break;
    }
    final termo = _busca.text.trim().toLowerCase();
    if (termo.isNotEmpty) {
      lista = lista.where((c) {
        final nome = c.nome.toLowerCase();
        final telefone = (c.telefone ?? '').toLowerCase();
        return nome.contains(termo) || telefone.contains(termo);
      }).toList();
    }
    return lista;
  }

  Future<void> _abrirFormulario({ClienteFin? existente}) async {
    final salvo = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => _ClienteFinFormSheet(api: _api, existente: existente),
    );
    if (salvo == true) _carregar();
  }

  // Pedido do cliente: tocar no card do cliente não abre mais o formulário
  // de edição direto — abre um modal com as operações/cheques cadastrados
  // dele. A edição continua acessível pelo menu "⋮" (Editar).
  Future<void> _abrirOperacoesCliente(ClienteFin c) async {
    final operacaoId = await showAppModalBottomSheet<int>(
      context: context,
      builder: (_) => _ClienteOperacoesSheet(api: _api, cliente: c),
    );
    if (operacaoId == null) return;
    final alterado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OperacaoDetalheScreen(api: _api, operacaoId: operacaoId)),
    );
    if (alterado == true) _carregar();
  }

  Future<void> _remover(ClienteFin c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remover cliente'),
        content: Text('Remover "${c.nome}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remover')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.removerCliente(c.id);
      _carregar();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _clientesFiltrados;
    return Scaffold(
      body: ResponsiveContent(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _busca,
              decoration: InputDecoration(
                hintText: 'Buscar por nome ou telefone',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _busca.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(_busca.clear),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filtroChip(_FiltroCliente.todos, 'Todos', Icons.people_alt_outlined),
                  _filtroChip(_FiltroCliente.comOperacoes, 'Com operações', Icons.check_circle_outline),
                  _filtroChip(_FiltroCliente.semOperacoes, 'Sem operações', Icons.remove_circle_outline),
                  _filtroChip(_FiltroCliente.atrasados, 'Atrasados', Icons.warning_amber_rounded),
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
                      : lista.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.people_outline,
                                title: _clientes.isEmpty ? 'Nenhum cliente cadastrado' : 'Nenhum cliente encontrado',
                                message: _clientes.isEmpty
                                    ? 'Cadastre seu primeiro cliente tocando no botão +.'
                                    : 'Não há resultados para esse filtro.',
                              ),
                            ])
                          : ListView.builder(
                              padding: const EdgeInsets.only(top: 8, bottom: 90),
                              itemCount: lista.length,
                              itemBuilder: (_, i) {
                                final c = lista[i];
                                final atrasado = c.operacoesAtrasadas > 0;
                                final cor = statusFinanceiroColor(c.statusFinanceiro);
                                final destaque = atrasado ? AppColors.red : cor;
                                return FadeSlideIn(
                                  index: i,
                                  child: PressableScale(
                                    onTap: () => _abrirOperacoesCliente(c),
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      decoration: gradientCardDecoration(destaque, radius: 16),
                                      child: Row(
                                        children: [
                                          // Indicador lateral de atraso — discreto, mas perceptível.
                                          Container(
                                            width: 4,
                                            height: 56,
                                            margin: const EdgeInsets.only(left: 2),
                                            decoration: BoxDecoration(
                                              color: atrasado ? AppColors.red : Colors.transparent,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                          ),
                                          Expanded(
                                            child: ListTile(
                                              leading: CircleAvatar(
                                                backgroundColor: cor.withOpacity(.15),
                                                child: Icon(Icons.person, color: cor),
                                              ),
                                              title: Text(c.nome,
                                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                                              subtitle: Text(
                                                '${ocultar(ModoDiscreto.financeiro, c.telefone ?? "sem telefone")} · ${c.operacoesAtivas} '
                                                '${pluralOperacoes(c.operacoesAtivas)} ativa${c.operacoesAtivas == 1 ? '' : 's'}',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              trailing: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (atrasado)
                                                    const Padding(
                                                      padding: EdgeInsets.only(right: 4),
                                                      child: Icon(Icons.error_rounded,
                                                          color: AppColors.red, size: 20),
                                                    ),
                                                  PopupMenuButton<String>(
                                                    onSelected: (v) {
                                                      if (v == 'editar') _abrirFormulario(existente: c);
                                                      if (v == 'remover') _remover(c);
                                                    },
                                                    itemBuilder: (_) => const [
                                                      PopupMenuItem(value: 'editar', child: Text('Editar')),
                                                      PopupMenuItem(value: 'remover', child: Text('Remover')),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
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
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: FloatingActionButton(
          onPressed: () => _abrirFormulario(),
          child: const Icon(Icons.add),
      ),
      ),
    );
  }

  Widget _filtroChip(_FiltroCliente valor, String label, IconData icone) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          avatar: Icon(icone, size: 16),
          label: Text(label),
          selected: _filtro == valor,
          onSelected: (_) => setState(() => _filtro = valor),
        ),
      );
}

/// Modal aberto ao tocar num card de cliente: mostra todas as operações
/// cadastradas para aquele cliente. Tocar numa operação fecha este modal
/// e devolve o id escolhido, para o chamador abrir a MESMA tela de
/// detalhes usada na aba Operações (OperacaoDetalheScreen) — nunca mais
/// o formulário de edição do cliente.
class _ClienteOperacoesSheet extends StatefulWidget {
  final FinanceiroApi api;
  final ClienteFin cliente;
  const _ClienteOperacoesSheet({required this.api, required this.cliente});

  @override
  State<_ClienteOperacoesSheet> createState() => _ClienteOperacoesSheetState();
}

class _ClienteOperacoesSheetState extends State<_ClienteOperacoesSheet> {
  bool _carregando = true;
  String? _erro;
  List<Operacao> _operacoes = [];
  Set<int> _operacoesComAtraso = {};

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
      final resultados = await Future.wait([
        widget.api.listarOperacoes(),
        widget.api.listarParcelas(),
      ]);
      final todasOperacoes = resultados[0] as List<Operacao>;
      final todasParcelas = resultados[1] as List<Parcela>;
      final doCliente = todasOperacoes.where((o) => o.clienteId == widget.cliente.id).toList();
      final idsDoCliente = doCliente.map((o) => o.id).toSet();
      final comAtraso = <int>{};
      for (final p in todasParcelas) {
        if (idsDoCliente.contains(p.operacaoId) && p.estaAtrasada) comAtraso.add(p.operacaoId);
      }
      setState(() {
        _operacoes = doCliente;
        _operacoesComAtraso = comAtraso;
      });
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: statusFinanceiroColor(widget.cliente.statusFinanceiro).withOpacity(.15),
                  child: Icon(Icons.person, color: statusFinanceiroColor(widget.cliente.statusFinanceiro)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.cliente.nome,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text(
                          '${_operacoes.length} ${pluralOperacoes(_operacoes.length)} cadastrada${_operacoes.length == 1 ? '' : 's'}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _carregando
                ? const SkeletonList(itemCount: 4, itemHeight: 90)
                : _erro != null
                    ? Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                    : _operacoes.isEmpty
                        ? const EmptyState(
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Nenhuma operação cadastrada',
                            message: 'Este cliente ainda não tem operações cadastradas.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                            itemCount: _operacoes.length,
                            itemBuilder: (_, i) {
                              final o = _operacoes[i];
                              final temAtraso = _operacoesComAtraso.contains(o.id);
                              final cor = temAtraso
                                  ? AppColors.red
                                  : (o.status == 'quitado'
                                      ? AppColors.mint
                                      : (o.status == 'cancelado' ? AppColors.slate : AppColors.primary));
                              return FadeSlideIn(
                                index: i,
                                child: PressableScale(
                                  onTap: () => Navigator.pop(context, o.id),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    decoration: gradientCardDecoration(cor, radius: 16),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: cor.withOpacity(.15),
                                        child: Icon(
                                            temAtraso ? Icons.warning_amber : Icons.account_balance_wallet,
                                            color: cor),
                                      ),
                                      title: Text(_tiposOperacaoCliente[o.tipo] ?? o.tipo,
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                          '${o.numeroParcelas}x a cada ${o.intervaloDias}d · desde ${formatarDataBr(o.dataInicial)}'),
                                      trailing: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            // Saldo atualizado (valor total menos pagamentos já
                                            // feitos), igual à listagem de operações — não o valor
                                            // total fixo da criação.
                                            ocultar(ModoDiscreto.financeiro, _moeda.format(o.saldoDevedor)),
                                            style: TextStyle(fontWeight: FontWeight.w800, color: cor),
                                          ),
                                          const SizedBox(height: 2),
                                          StatusBadge(
                                            label: temAtraso
                                                ? 'Atrasado'
                                                : o.status[0].toUpperCase() + o.status.substring(1),
                                            color: cor,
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
        ],
      ),
    );
  }
}

class _ClienteFinFormSheet extends StatefulWidget {
  final FinanceiroApi api;
  final ClienteFin? existente;
  const _ClienteFinFormSheet({required this.api, this.existente});

  @override
  State<_ClienteFinFormSheet> createState() => _ClienteFinFormSheetState();
}

class _ClienteFinFormSheetState extends State<_ClienteFinFormSheet> {
  late final _nome = TextEditingController(text: widget.existente?.nome ?? '');
  late final _cpf = TextEditingController(text: widget.existente?.cpf ?? '');
  late final _telefone = TextEditingController(text: widget.existente?.telefone ?? '');
  late final _email = TextEditingController(text: widget.existente?.email ?? '');
  late final _endereco = TextEditingController(text: widget.existente?.endereco ?? '');
  late final _obs = TextEditingController(text: widget.existente?.observacoes ?? '');
  bool _salvando = false;
  String? _erro;

  Future<void> _salvar() async {
    if (_nome.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o nome do cliente');
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final cliente = ClienteFin(
      id: widget.existente?.id ?? 0,
      nome: _nome.text.trim(),
      cpf: _cpf.text.trim().isEmpty ? null : _cpf.text.trim(),
      telefone: _telefone.text.trim().isEmpty ? null : _telefone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      endereco: _endereco.text.trim().isEmpty ? null : _endereco.text.trim(),
      observacoes: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
    );
    try {
      if (widget.existente == null) {
        await widget.api.criarCliente(cliente);
      } else {
        await widget.api.atualizarCliente(widget.existente!.id, cliente);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Text(widget.existente == null ? 'Novo cliente' : 'Editar cliente',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome *')),
            const SizedBox(height: 12),
            TextField(controller: _cpf, decoration: const InputDecoration(labelText: 'CPF')),
            const SizedBox(height: 12),
            TextField(controller: _telefone, decoration: const InputDecoration(labelText: 'Telefone')),
            const SizedBox(height: 12),
            TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(controller: _endereco, decoration: const InputDecoration(labelText: 'Endereço')),
            const SizedBox(height: 12),
            TextField(
                controller: _obs,
                decoration: const InputDecoration(labelText: 'Observações'),
                maxLines: 3),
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
    );
  }
}
