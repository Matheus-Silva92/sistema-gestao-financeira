import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../shared/theme.dart';
import '../shared/motion.dart';
import '../modules/cheque/screens/cheque_shell.dart';
import '../modules/financeiro/screens/financeiro_shell.dart';
import 'auth_provider.dart';
import 'login_screen.dart';

/// Tela de seleção de módulo — aparece DEPOIS do login, nunca antes.
///
/// Redesenhada como uma experiência premium de fintech/banco digital:
/// a tela inteira é dividida em duas metades (esquerda = TrocaContas,
/// direita = TrocaCheque), cada uma funcionando como um grande botão.
/// Ao tocar em um lado, ele ganha destaque (escala + brilho) enquanto o
/// outro perde intensidade, e só então navega para o módulo escolhido —
/// mantendo exatamente a mesma lógica de navegação, autenticação e
/// logout que já existia.
class ModuleSelectorScreen extends StatefulWidget {
  const ModuleSelectorScreen({super.key});

  @override
  State<ModuleSelectorScreen> createState() => _ModuleSelectorScreenState();
}

enum _ModuloLado { esquerda, direita }

class _ModuleSelectorScreenState extends State<ModuleSelectorScreen> {
  _ModuloLado? _pressionado;
  _ModuloLado? _selecionado;

  Future<void> _sair() async {
    await context.read<AppAuthProvider>().logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  void _onTapDown(_ModuloLado lado) {
    if (_selecionado != null) return;
    setState(() => _pressionado = lado);
  }

  void _onTapCancel() {
    if (_selecionado != null) return;
    setState(() => _pressionado = null);
  }

  void _onTapUp(_ModuloLado lado) {
    if (_selecionado != null) return;
    setState(() {
      _pressionado = lado;
      _selecionado = lado;
    });
    Future.delayed(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      final rota = lado == _ModuloLado.esquerda
          ? appPageRoute(const FinanceiroShell())
          : appPageRoute(const ChequeShell());
      // IMPORTANTE: aguarda o retorno da navegação (quando o usuário
      // aperta "voltar" dentro do módulo e cai de novo nesta tela) para
      // resetar o estado de seleção. Sem isso, `_selecionado` continuava
      // preenchido pra sempre e todo `if (_selecionado != null) return;`
      // acima passava a barrar QUALQUER novo toque — a tela ficava
      // "travada", mostrando o módulo anterior selecionado sem reagir a
      // mais nada.
      Navigator.of(context).push(rota).then((_) {
        if (!mounted) return;
        setState(() {
          _pressionado = null;
          _selecionado = null;
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDarker,
      body: SafeArea(
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _ModuleHalf(
                    titulo: 'TrocaContas',
                    subtitulo: 'Empréstimos e gestão financeira',
                    assetImage: 'assets/images/module_troca_contas.png',
                    corBrilho: const Color(0xFFFFD650),
                    imageAlignment: Alignment.centerRight,
                    isPressed: _pressionado == _ModuloLado.esquerda,
                    isDimmed: _pressionado != null &&
                        _pressionado != _ModuloLado.esquerda,
                    onTapDown: () => _onTapDown(_ModuloLado.esquerda),
                    onTapCancel: _onTapCancel,
                    onTapUp: () => _onTapUp(_ModuloLado.esquerda),
                  ),
                ),
                Expanded(
                  child: _ModuleHalf(
                    titulo: 'TrocaCheque',
                    subtitulo: 'Gestão de troca de cheques',
                    assetImage: 'assets/images/module_troca_cheque.png',
                    corBrilho: const Color(0xFFFFD650),
                    imageAlignment: Alignment.centerLeft,
                    isPressed: _pressionado == _ModuloLado.direita,
                    isDimmed: _pressionado != null &&
                        _pressionado != _ModuloLado.direita,
                    onTapDown: () => _onTapDown(_ModuloLado.direita),
                    onTapCancel: _onTapCancel,
                    onTapUp: () => _onTapUp(_ModuloLado.direita),
                  ),
                ),
              ],
            ),
            // Divisória central discreta e luminosa entre os dois módulos.
            IgnorePointer(
              child: Align(
                alignment: Alignment.center,
                child: Container(
                  width: 1.4,
                  margin: const EdgeInsets.symmetric(vertical: 28),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withOpacity(0),
                        Colors.white.withOpacity(0.55),
                        Colors.white.withOpacity(0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Pequena indicação de topo, sem tomar espaço das duas áreas.
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: FadeSlideIn(
                    child: Text(
                      'Escolha um módulo',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.85),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Botão "Sair" discreto no topo, sem prejudicar a composição.
            Positioned(
              top: 4,
              right: 8,
              child: _SairButton(
                onPressed: _selecionado == null ? _sair : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SairButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _SairButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withOpacity(0.18),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        icon: const Icon(Icons.logout_rounded, color: Colors.white, size: 20),
        tooltip: 'Sair',
      ),
    );
  }
}

/// Uma metade inteira da tela funcionando como botão do módulo. Controla
/// a própria microinteração de toque (escala, brilho, esmaecimento do
/// lado oposto é decidido pelo pai via [isDimmed]).
class _ModuleHalf extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final String assetImage;
  final Color corBrilho;
  final Alignment imageAlignment;
  final bool isPressed;
  final bool isDimmed;
  final VoidCallback onTapDown;
  final VoidCallback onTapCancel;
  final VoidCallback onTapUp;

  const _ModuleHalf({
    required this.titulo,
    required this.subtitulo,
    required this.assetImage,
    required this.corBrilho,
    required this.imageAlignment,
    required this.isPressed,
    required this.isDimmed,
    required this.onTapDown,
    required this.onTapCancel,
    required this.onTapUp,
  });

  @override
  Widget build(BuildContext context) {
    final scale = isPressed ? 1.02 : 1.0;
    final dimOpacity = isDimmed ? 0.55 : 1.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onTapDown(),
      onTapCancel: onTapCancel,
      onTapUp: (_) => onTapUp(),
      child: AnimatedOpacity(
        duration: AppMotion.normal,
        curve: AppMotion.enter,
        opacity: dimOpacity,
        child: AnimatedScale(
          duration: AppMotion.normal,
          curve: Curves.easeOutCubic,
          scale: scale,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Arte de fundo do módulo (asset independente).
              Image.asset(
                assetImage,
                fit: BoxFit.cover,
                alignment: imageAlignment,
              ),
              // Gradiente para garantir legibilidade do texto sobre a arte.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.05),
                      Colors.black.withOpacity(0.08),
                      Colors.black.withOpacity(0.55),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
              // Brilho/glow extra que aparece ao pressionar.
              AnimatedOpacity(
                duration: AppMotion.fast,
                opacity: isPressed ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.center,
                      radius: 1.1,
                      colors: [
                        corBrilho.withOpacity(0.22),
                        corBrilho.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ),
              // Título + subtítulo + selo "Selecionar".
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.85),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 14),
                    AnimatedContainer(
                      duration: AppMotion.normal,
                      curve: Curves.easeOutCubic,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(isPressed ? 0.28 : 0.16),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.5),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Text(
                            'Selecionar',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
