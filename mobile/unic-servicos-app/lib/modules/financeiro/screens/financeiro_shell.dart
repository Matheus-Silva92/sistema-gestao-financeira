import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/auth_provider.dart';
import '../../../app/login_screen.dart';
import '../../../shared/privacy_mode.dart';
import '../../../shared/theme.dart';
import 'financeiro_dashboard_screen.dart';
import 'financeiro_clientes_screen.dart';
import 'financeiro_operacoes_screen.dart';
import 'financeiro_parcelas_screen.dart';
import 'financeiro_perfil_screen.dart';

class FinanceiroShell extends StatefulWidget {
  /// Aba inicial (0=Dashboard, 1=Clientes, 2=Operações, 3=Parcelas,
  /// 4=Perfil). Usado para abrir direto na aba Parcelas ao tocar numa
  /// notificação de conta vencendo/vencida.
  final int initialIndex;

  const FinanceiroShell({super.key, this.initialIndex = 0});
  @override
  State<FinanceiroShell> createState() => _FinanceiroShellState();
}

class _FinanceiroShellState extends State<FinanceiroShell> {
  late int _index;

  static const _titulos = ['Dashboard', 'Clientes', 'Operações', 'Parcelas', 'Perfil'];

  final _telas = const [
    FinanceiroDashboardScreen(),
    FinanceiroClientesScreen(),
    FinanceiroOperacoesScreen(),
    FinanceiroParcelasScreen(),
    FinanceiroPerfilScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
  }

  // Igual ao botão "Sair" da sidebar do sistema web: encerra a sessão
  // inteira e volta para a tela de login inicial.
  Future<void> _sair() async {
    await context.read<AppAuthProvider>().logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titulos[_index]),
        actions: [
          BotaoModoDiscreto(notifier: ModoDiscreto.financeiro),
          IconButton(
            tooltip: 'Sair',
            onPressed: _sair,
            icon: const Icon(Icons.logout, color: AppColors.red),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.redLight,
              shape: const CircleBorder(),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: _telas),
      // SafeArea garante que a barra de navegação nunca fique escondida
      // atrás dos botões do sistema Android (voltar/início/recentes ou
      // gestos), mesmo em telas edge-to-edge.
      bottomNavigationBar: SafeArea(
        top: false,
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Início'),
            NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Clientes'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Operações'),
            NavigationDestination(icon: Icon(Icons.event_outlined), selectedIcon: Icon(Icons.event), label: 'Parcelas'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
          ],
        ),
      ),
    );
  }
}
