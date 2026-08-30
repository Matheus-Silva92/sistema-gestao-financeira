import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Camada de animação reutilizável do app inteiro.
///
/// Centralizar aqui evita duplicar `flutter_animate`/`AnimatedContainer`
/// em cada tela e garante que toda a modernização visual siga a MESMA
/// linguagem de movimento (durações, curvas, distâncias).
class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 380);

  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;

  /// Atraso por item usado nas listas com entrada progressiva (staggered).
  /// Limitado a 8 itens para a lista nunca "demorar" a aparecer quando
  /// tem muitos elementos.
  static Duration stagger(int index) =>
      Duration(milliseconds: 28 * (index.clamp(0, 8)));
}

/// Entrada padrão (fade + slide leve de baixo pra cima) para itens de
/// lista, cards e seções. Use [index] para escalonar a entrada de listas
/// (efeito "staggered") — cada item some/aparece com um pequeno atraso a
/// mais que o anterior.
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;
  final Duration? delay;
  final double offset;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.delay,
    this.offset = 0.06,
  });

  @override
  Widget build(BuildContext context) {
    return child
        .animate(delay: delay ?? AppMotion.stagger(index))
        .fadeIn(duration: AppMotion.normal, curve: AppMotion.enter)
        .slideY(
          begin: offset,
          end: 0,
          duration: AppMotion.normal,
          curve: AppMotion.enter,
        );
  }
}

/// Envolve qualquer widget tocável (card, botão, item de lista) com uma
/// pequena animação de escala/opacidade ao pressionar — a microinteração
/// de toque pedida para cards e botões, sem exigir InkWell em todo lugar.
class PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;

  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.97,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressionado = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _pressionado = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: _pressionado ? widget.scaleDown : 1.0,
        duration: AppMotion.fast,
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressionado ? 0.92 : 1.0,
          duration: AppMotion.fast,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Placeholder "shimmer" para carregamento (skeleton), usado no lugar do
/// spinner central em listas — dá uma sensação mais premium e moderna de
/// carregamento do que um único CircularProgressIndicator.
class ShimmerBox extends StatelessWidget {
  final double height;
  final double? width;
  final BorderRadiusGeometry borderRadius;

  const ShimmerBox({
    super.key,
    required this.height,
    this.width,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: borderRadius,
      ),
    ).animate(onPlay: (c) => c.repeat()).shimmer(
          duration: 1100.ms,
          color: Colors.white.withOpacity(0.35),
        );
  }
}

/// Lista de skeletons para telas que carregam cards (clientes, parcelas,
/// operações) — substitui o spinner central "cru" por algo que já sugere
/// o formato do conteúdo que vai aparecer.
class SkeletonList extends StatelessWidget {
  final int itemCount;
  final double itemHeight;
  const SkeletonList({super.key, this.itemCount = 6, this.itemHeight = 78});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ShimmerBox(height: itemHeight, borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

/// Transição de tela compartilhada (fade + leve avanço horizontal),
/// usada em toda navegação entre telas do app para substituir o slide
/// padrão do MaterialPageRoute por algo mais fluido e moderno.
Route<T> appPageRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppMotion.slow,
    reverseTransitionDuration: AppMotion.normal,
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return SharedAxisTransition(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        transitionType: SharedAxisTransitionType.horizontal,
        fillColor: Theme.of(context).scaffoldBackgroundColor,
        child: child,
      );
    },
  );
}

/// Bottom sheet padrão do app: cantos arredondados, fundo levemente
/// escurecido/translúcido (efeito de profundidade) e conteúdo com
/// entrada suave (fade + slide), igual ao pedido de "modais modernos".
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    barrierColor: Colors.black.withOpacity(0.45),
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      // Respeita o teclado sempre que o modal tiver campos de texto.
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: builder(ctx)
              .animate()
              .fadeIn(duration: AppMotion.normal, curve: AppMotion.enter)
              .slideY(begin: 0.04, end: 0, duration: AppMotion.normal, curve: AppMotion.enter),
        ),
      ),
    ),
  );
}

/// Número que "conta" suavemente até o valor final sempre que ele muda —
/// usado nos indicadores do dashboard (KPIs) para dar vida aos números
/// sem exigir nenhum estado extra na tela.
class AnimatedCountText extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  const AnimatedCountText({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.maxLines,
    this.overflow,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: AppMotion.slow,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        format(v),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
