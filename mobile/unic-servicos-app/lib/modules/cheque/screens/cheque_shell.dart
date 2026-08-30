import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/auth_provider.dart';
import '../../../app/login_screen.dart';
import 'cheque_dashboard_screen.dart';
import 'cheque_clientes_screen.dart';
import 'cheque_cheques_screen.dart';
import 'cheque_relatorios_screen.dart';
import 'cheque_backup_screen.dart';
import 'cheque_perfil_screen.dart';
import '../../../shared/theme.dart';
import '../../../shared/privacy_mode.dart';

class ChequeShell extends StatefulWidget {
  const ChequeShell({super.key});
  @override
  State<ChequeShell> createState() => _ChequeShellState();
}

class _ChequeShellState extends State<ChequeShell> {
  int _index = 0;

  static const _titulos = ['Dashboard', 'Clientes', 'Cheques', 'Relatórios', 'Backup', 'Perfil'];

  final _telas = const [
    ChequeDashboardScreen(),
    ChequeClientesScreen(),
    ChequeChequesScreen(),
    ChequeRelatoriosScreen(),
    ChequeBackupScreen(),
    ChequePerfilScreen(),
  ];

  // Igual ao botão "Sair" do sistema web: encerra a sessão inteira
  // (o módulo Troca Cheque Fácil não tem login próprio) e volta para a
  // tela de login inicial.
  Future<void> _sair() async {
    await context.read<AppAuthProvider>().logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  // Módulo Troca Cheque usa identidade verde (Theme local), coerente com
  // o site público, sem afetar o tema azul global do TrocaContas.
  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.cheque(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(_titulos[_index]),
          actions: [
            BotaoModoDiscreto(notifier: ModoDiscreto.cheque),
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
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Cheques'),
              NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Relatórios'),
              NavigationDestination(icon: Icon(Icons.backup_outlined), selectedIcon: Icon(Icons.backup), label: 'Backup'),
              NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
            ],
          ),
        ),
      ),
    );
  }
}
