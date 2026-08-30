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

class ChequeClientesScreen extends StatefulWidget {
  const ChequeClientesScreen({super.key});
  @override
  State<ChequeClientesScreen> createState() => _ChequeClientesScreenState();
}

class _ChequeClientesScreenState extends State<ChequeClientesScreen>
    with ModoDiscretoAware {
  final _api = ChequeApi();
  final _busca = TextEditingController();
  List<ClienteCheque> _clientes = [];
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
    _busca.dispose();
    DataRefreshBus.instance.removeListener(_aoMudarDados);
    pararDeEscutarModoDiscreto();
    super.dispose();
  }

  void _aoMudarDados() {
    if (mounted) _carregar(busca: _busca.text);
  }

  Future<void> _carregar({String? busca}) async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final lista = await _api.listarClientes(busca: busca);
      setState(() => _clientes = lista);
    } catch (e) {
      setState(() => _erro = e is ApiException ? e.mensagem : e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrirFormulario({ClienteCheque? existente}) async {
    final salvo = await showAppModalBottomSheet<bool>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: _ClienteFormSheet(api: _api, existente: existente),
      ),
    );
    if (salvo == true) _carregar(busca: _busca.text);
  }

  // Pedido do cliente: tocar no card do cliente não abre mais o formulário
  // de edição direto — abre um modal com os cheques cadastrados dele. A
  // edição continua acessível pelo botão de lápis (EditIconButton).
  Future<void> _abrirChequesCliente(ClienteCheque c) async {
    final chequeId = await showAppModalBottomSheet<int>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: _ClienteChequesSheet(api: _api, cliente: c),
      ),
    );
    if (chequeId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChequeDetalheScreen(api: _api, chequeId: chequeId)),
    );
    _carregar(busca: _busca.text);
  }

  Future<void> _remover(ClienteCheque c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: AppTheme.cheque(),
        child: AlertDialog(
          title: const Text('Remover cliente'),
          content: Text('Remover "${c.nome}"? Essa ação não pode ser desfeita.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remover')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _api.removerCliente(c.id);
      _carregar(busca: _busca.text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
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
            child: TextField(
              controller: _busca,
              decoration: InputDecoration(
                hintText: 'Buscar por nome, CPF/CNPJ ou telefone',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _busca.clear();
                    _carregar();
                  },
                ),
              ),
              onSubmitted: (v) => _carregar(busca: v),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _carregar(busca: _busca.text),
              child: _carregando
                  ? const SkeletonList()
                  : _erro != null
                      ? ListView(children: [
                          const SizedBox(height: 80),
                          Center(child: Text(_erro!, style: const TextStyle(color: AppColors.red)))
                        ])
                      : _clientes.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 40),
                              EmptyState(
                                icon: Icons.people_outline,
                                title: _busca.text.isEmpty ? 'Nenhum cliente cadastrado' : 'Nenhum cliente encontrado',
                                message: _busca.text.isEmpty
                                    ? 'Cadastre seu primeiro cliente tocando no botão +.'
                                    : 'Não há resultados para essa busca.',
                              ),
                            ])
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: _clientes.length,
                              itemBuilder: (_, i) {
                                final c = _clientes[i];
                                final cor = statusFinanceiroColor(c.statusFinanceiro);
                                return FadeSlideIn(
                                  index: i,
                                  child: PressableScale(
                                    onTap: () => _abrirChequesCliente(c),
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      decoration: gradientCardDecoration(cor),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                                        child: Row(
                                          children: [
                                            CircleAvatar(
                                              backgroundColor: cor.withOpacity(.15),
                                              child: Icon(Icons.person, color: cor),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    c.nome,
                                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${ocultar(ModoDiscreto.cheque, c.telefone ?? "sem telefone")} · ${c.chequesAtivos} cheque(s) em aberto',
                                                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            // Editar em destaque (verde, lápis) — a ação mais
                                            // usada fica sempre visível, sem precisar abrir menu.
                                            EditIconButton(onPressed: () => _abrirFormulario(existente: c)),
                                            const SizedBox(width: 6),
                                            DeleteIconButton(onPressed: () => _remover(c)),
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
          onPressed: () => _abrirFormulario(),
          child: const Icon(Icons.add),
      ),
      ),
    );
  }
}

/// Modal aberto ao tocar num card de cliente: mostra todos os cheques
/// cadastrados para aquele cliente. Tocar num cheque fecha este modal e
/// devolve o id escolhido, para o chamador abrir a MESMA tela de detalhes
/// usada na aba Cheques (ChequeDetalheScreen) — nunca mais o formulário
/// de edição do cliente.
class _ClienteChequesSheet extends StatefulWidget {
  final ChequeApi api;
  final ClienteCheque cliente;
  const _ClienteChequesSheet({required this.api, required this.cliente});

  @override
  State<_ClienteChequesSheet> createState() => _ClienteChequesSheetState();
}

class _ClienteChequesSheetState extends State<_ClienteChequesSheet> {
  bool _carregando = true;
  String? _erro;
  List<Cheque> _cheques = [];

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
      // Filtro por cliente feito direto no backend (rota já aceita
      // cliente_id), então busca só os cheques deste cliente.
      final lista = await widget.api.listarCheques(clienteId: widget.cliente.id);
      setState(() => _cheques = lista);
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
                      Text('${_cheques.length} cheque${_cheques.length == 1 ? '' : 's'} cadastrado${_cheques.length == 1 ? '' : 's'}',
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
                    : _cheques.isEmpty
                        ? const EmptyState(
                            icon: Icons.receipt_long_outlined,
                            title: 'Nenhum cheque cadastrado',
                            message: 'Este cliente ainda não tem cheques cadastrados.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                            itemCount: _cheques.length,
                            itemBuilder: (_, i) {
                              final c = _cheques[i];
                              final cor = statusChequeColor(c.statusReal);
                              return FadeSlideIn(
                                index: i,
                                child: PressableScale(
                                  onTap: () => Navigator.pop(context, c.id),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    decoration: gradientCardDecoration(cor, radius: 16),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: cor.withOpacity(.15),
                                        child: Icon(Icons.receipt_long, color: cor),
                                      ),
                                      title: Text(
                                          c.numeroCheque != null && c.numeroCheque!.trim().isNotEmpty
                                              ? 'Cheque nº ${c.numeroCheque}'
                                              : 'Cheque',
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text('Vence em ${formatarDataBr(c.dataVencimento)}'),
                                      trailing: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            ocultar(ModoDiscreto.cheque, _moeda.format(c.valor)),
                                            style: TextStyle(fontWeight: FontWeight.w800, color: cor),
                                          ),
                                          const SizedBox(height: 2),
                                          StatusBadge(
                                            label: c.statusReal[0].toUpperCase() + c.statusReal.substring(1),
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

class _ClienteFormSheet extends StatefulWidget {
  final ChequeApi api;
  final ClienteCheque? existente;
  const _ClienteFormSheet({required this.api, this.existente});

  @override
  State<_ClienteFormSheet> createState() => _ClienteFormSheetState();
}

class _ClienteFormSheetState extends State<_ClienteFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.existente?.nome ?? '');
  late final _cpfCnpj = TextEditingController(text: widget.existente?.cpfCnpj ?? '');
  late final _telefone = TextEditingController(text: widget.existente?.telefone ?? '');
  late final _email = TextEditingController(text: widget.existente?.email ?? '');
  late final _obs = TextEditingController(text: widget.existente?.observacoes ?? '');
  bool _salvando = false;
  String? _erro;

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final cliente = ClienteCheque(
      id: widget.existente?.id ?? 0,
      nome: _nome.text.trim(),
      cpfCnpj: _cpfCnpj.text.trim().isEmpty ? null : _cpfCnpj.text.trim(),
      telefone: _telefone.text.trim().isEmpty ? null : _telefone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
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
              Text(widget.existente == null ? 'Novo cliente' : 'Editar cliente',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nome,
                decoration: const InputDecoration(labelText: 'Nome *'),
                validator: (v) => (v == null || v.isEmpty) ? 'Informe o nome' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cpfCnpj,
                decoration: const InputDecoration(labelText: 'CPF/CNPJ'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _telefone,
                decoration: const InputDecoration(labelText: 'Telefone'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _obs,
                decoration: const InputDecoration(labelText: 'Observações'),
                maxLines: 3,
              ),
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
