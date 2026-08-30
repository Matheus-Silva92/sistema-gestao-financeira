import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'motion.dart';

/// Paleta extraída de public/css/style.css (:root) — "Troca Cheque Fácil /
/// TrocaConta — visual bancário azul". Mesmos tokens usados nos dois
/// módulos, já que o financeiro compartilha a identidade visual.
class AppColors {
  static const primary = Color(0xFF2B57E8);
  static const primaryDark = Color(0xFF1A3FC4);
  static const primaryDarker = Color(0xFF14297A);
  static const primaryLight = Color(0xFFEAF0FF);

  static const mint = Color(0xFF0EA472); // sucesso / pago
  static const mintLight = Color(0xFFE4F6EF);
  static const mintDark = Color(0xFF0A7A56);

  // Verde usado especificamente para as datas de VENCIMENTO PREVISTO no
  // calendário (distinto do "mint" usado para "Pago"), a pedido: as datas
  // de vencimento futuras devem aparecer em verde no calendário.
  static const green = Color(0xFF22A559);
  static const greenLight = Color(0xFFE7F7EC);

  static const gold = Color(0xFFB46A06); // dinheiro / amber
  static const goldLight = Color(0xFFFDF1E0);

  static const blue = Color(0xFF7C5CFA);
  static const red = Color(0xFFDC2F52);
  static const redDark = Color(0xFFB02143);
  static const redLight = Color(0xFFFCE9EC);
  static const slate = Color(0xFF6B7280);

  static const bg = Color(0xFFF3F5FA);
  static const bgAlt = Color(0xFFECEFF7);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0x14101828);
  static const text = Color(0xFF101828);
  static const textMuted = Color(0xFF5B6478);
  static const textSoft = Color(0xFF94A1B8);
}

/// Identidade visual do módulo Troca Cheque: verde, para ficar coerente
/// com o site público (unicservicos.online), que já usa verde como cor
/// principal. Usada SOMENTE dentro do ChequeShell (via Theme() local),
/// nunca no MaterialApp global — o TrocaContas continua azul.
class ChequeColors {
  static const primary = Color(0xFF0E9F6E);
  static const primaryDark = Color(0xFF0B7A55);
  static const primaryDarker = Color(0xFF07543A);
  static const primaryLight = Color(0xFFE3F8EF);
}

/// Categoria semântica de um card de VALOR financeiro. A cor de FUNDO do
/// card passa a comunicar sozinha o tipo do número mostrado (recebido /
/// a receber / vencido) — o conteúdo interno é sempre preto, com
/// hierarquia por peso/tamanho de fonte, nunca por cor de texto. Usado
/// nos dois módulos (Financeiro/TrocaContas e TrocaCheque) para manter
/// os dois com a mesma linguagem visual de "app bancário premium".
enum MoneyCardType {
  /// 🟨 Dinheiro que já ENTROU: recebido, pago, lucro já realizado.
  received,

  /// 🟩 Dinheiro que AINDA VAI entrar: a receber, pendente, previsto.
  receivable,

  /// 🟥 Dinheiro VENCIDO/ATRASADO: inadimplência, parcelas em atraso.
  overdue,

  /// Indicador financeiro que não representa nenhum dos 3 estados acima
  /// (ex.: total emprestado, total vendido — históricos, não são "a
  /// receber" nem "recebido/vencido"). Mantém a superfície neutra do
  /// app, só com o redesenho de layout/tipografia/sombra.
  neutral,
}

/// Paleta + estilo resolvido (fundo, tinta, sombra) para cada
/// [MoneyCardType]. Centralizado aqui para nunca espalhar HEX solto
/// pelas telas dos dois módulos.
@immutable
class MoneyCardStyle {
  final Color backgroundStart;
  final Color backgroundEnd;
  final Color ink; // texto principal (preto/quase-preto)
  final Color inkMuted; // preto com opacidade — rótulos/legendas
  final Color iconBg;
  final Color iconColor;
  final Color shadow;
  final Color border;

  const MoneyCardStyle({
    required this.backgroundStart,
    required this.backgroundEnd,
    required this.ink,
    required this.inkMuted,
    required this.iconBg,
    required this.iconColor,
    required this.shadow,
    required this.border,
  });
}

class MoneyCardColors {
  MoneyCardColors._();

  // 🟨 Amarelo-canário — dinheiro já recebido/pago/lucro realizado.
  static const received = Color(0xFFFFD83D);
  static const _receivedEnd = Color(0xFFFFCB00);

  // 🟩 Verde — dinheiro a receber/pendente/previsto.
  static const receivable = Color(0xFF43C96B);
  static const _receivableEnd = Color(0xFF2FB558);

  // 🟥 Vermelho claro/pastel — dinheiro vencido/atrasado.
  static const overdue = Color(0xFFFFD6D6);
  static const _overdueEnd = Color(0xFFFFC2C2);

  static const _inkOnReceived = Color(0xFF2B2100);
  static const _inkOnReceivable = Color(0xFF06210F);
  static const _inkOnOverdue = Color(0xFF3B0C0C);

  static MoneyCardStyle of(MoneyCardType type) {
    switch (type) {
      case MoneyCardType.received:
        return MoneyCardStyle(
          backgroundStart: received,
          backgroundEnd: _receivedEnd,
          ink: _inkOnReceived,
          inkMuted: _inkOnReceived.withOpacity(0.62),
          iconBg: _inkOnReceived.withOpacity(0.12),
          iconColor: _inkOnReceived,
          shadow: const Color(0xFFCE9F00).withOpacity(0.35),
          border: _inkOnReceived.withOpacity(0.06),
        );
      case MoneyCardType.receivable:
        return MoneyCardStyle(
          backgroundStart: receivable,
          backgroundEnd: _receivableEnd,
          ink: _inkOnReceivable,
          inkMuted: _inkOnReceivable.withOpacity(0.62),
          iconBg: _inkOnReceivable.withOpacity(0.12),
          iconColor: _inkOnReceivable,
          shadow: const Color(0xFF1F8A44).withOpacity(0.35),
          border: _inkOnReceivable.withOpacity(0.06),
        );
      case MoneyCardType.overdue:
        return MoneyCardStyle(
          backgroundStart: overdue,
          backgroundEnd: _overdueEnd,
          ink: _inkOnOverdue,
          inkMuted: _inkOnOverdue.withOpacity(0.62),
          iconBg: _inkOnOverdue.withOpacity(0.10),
          iconColor: _inkOnOverdue,
          shadow: const Color(0xFFD68A8A).withOpacity(0.40),
          border: _inkOnOverdue.withOpacity(0.06),
        );
      case MoneyCardType.neutral:
        return MoneyCardStyle(
          backgroundStart: AppColors.surface,
          backgroundEnd: AppColors.surface,
          ink: AppColors.text,
          inkMuted: AppColors.textMuted,
          iconBg: AppColors.primaryLight,
          iconColor: AppColors.primary,
          shadow: AppColors.primary.withOpacity(0.14),
          border: AppColors.border,
        );
    }
  }
}

/// Card de VALOR financeiro redesenhado (KPI/indicador de dashboard).
/// A própria superfície do card comunica o tipo do número — nunca a cor
/// do texto. Usado nos dois módulos para o grid de indicadores do
/// dashboard, com entrada animada (fade + slide) escalonada por [index].
class MoneyStatCard extends StatelessWidget {
  final MoneyCardType type;
  final IconData icon;
  final String title;
  final double value;
  final String Function(double) format;
  final String? subtitle;
  final int index;
  final VoidCallback? onTap;

  const MoneyStatCard({
    super.key,
    required this.type,
    required this.icon,
    required this.title,
    required this.value,
    required this.format,
    this.subtitle,
    this.index = 0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = MoneyCardColors.of(type);
    final card = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [s.backgroundStart, s.backgroundEnd],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: s.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: s.shadow,
            blurRadius: 16,
            offset: const Offset(0, 7),
            spreadRadius: -8,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: s.iconBg, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, color: s.iconColor, size: 16),
          ),
          const Spacer(),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: s.inkMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.1),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedCountText(
              value: value,
              format: format,
              style: TextStyle(color: s.ink, fontWeight: FontWeight.w800, fontSize: 19, letterSpacing: -0.3, height: 1.05),
              maxLines: 1,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: s.inkMuted, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
    return FadeSlideIn(
      index: index,
      child: onTap == null ? card : PressableScale(onTap: onTap, child: card),
    );
  }
}

/// Decoração "cartão com gradiente colorido" usada nas listagens de
/// Clientes e Cheques/Operações (e nas mini-listas do dashboard) dos dois
/// módulos — troca a superfície branca lisa do Card padrão por um
/// gradiente suave na cor [accent] (normalmente a mesma cor de status já
/// usada no avatar/badge daquele item), mantendo o texto sempre
/// escuro/legível — mesmo raciocínio visual do MoneyStatCard do
/// dashboard, só que mais sutil para não brigar com o conteúdo da lista.
BoxDecoration gradientCardDecoration(Color accent, {double radius = 18}) {
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(accent.withOpacity(0.16), AppColors.surface),
        Color.alphaBlend(accent.withOpacity(0.04), AppColors.surface),
      ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: accent.withOpacity(0.22), width: 1),
    boxShadow: [
      BoxShadow(
        color: accent.withOpacity(0.16),
        blurRadius: 14,
        offset: const Offset(0, 6),
        spreadRadius: -8,
      ),
    ],
  );
}

/// Grade responsiva para os cards de valor dos dashboards: escolhe o
/// número de colunas e a proporção de cada card de acordo com a largura
/// disponível — do celular pequeno ao tablet/desktop — sem duplicar essa
/// lógica em cada tela. Sempre com `shrinkWrap`, pensado para viver
/// dentro de uma `ListView`/`Column` rolável.
class MoneyStatGrid extends StatelessWidget {
  final List<Widget> children;
  const MoneyStatGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final largura = constraints.maxWidth;
      int colunas;
      double proporcao;
      if (largura >= 860) {
        colunas = 4;
        proporcao = 1.5;
      } else if (largura >= 620) {
        colunas = 3;
        proporcao = 1.3;
      } else if (largura >= 340) {
        colunas = 2;
        proporcao = 1.28;
      } else {
        colunas = 1;
        proporcao = 2.6;
      }
      return GridView.count(
        crossAxisCount: colunas,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: proporcao,
        children: children,
      );
    });
  }
}

/// Tokens tipográficos financeiros: usados para dar destaque real aos
/// valores monetários nos dois módulos (cards, dashboards, listas),
/// via Theme.of(context).extension<MoneyTextStyles>() — evita espalhar
/// dezenas de TextStyle soltos pelas telas.
@immutable
class MoneyTextStyles extends ThemeExtension<MoneyTextStyles> {
  final TextStyle displayValue; // valor grande em destaque (card, dashboard)
  final TextStyle cardValue; // valor em cards de lista
  final TextStyle label; // rótulos secundários (Vencimento, Status, Número)
  final TextStyle secondary; // texto secundário dentro de cards

  const MoneyTextStyles({
    required this.displayValue,
    required this.cardValue,
    required this.label,
    required this.secondary,
  });

  factory MoneyTextStyles.build(Color textColor, Color mutedColor) {
    return MoneyTextStyles(
      displayValue: GoogleFonts.robotoMono(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: textColor,
        height: 1.05,
      ),
      cardValue: GoogleFonts.robotoMono(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: textColor,
        height: 1.05,
      ),
      label: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: mutedColor,
      ),
      secondary: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: mutedColor,
      ),
    );
  }

  @override
  MoneyTextStyles copyWith({
    TextStyle? displayValue,
    TextStyle? cardValue,
    TextStyle? label,
    TextStyle? secondary,
  }) {
    return MoneyTextStyles(
      displayValue: displayValue ?? this.displayValue,
      cardValue: cardValue ?? this.cardValue,
      label: label ?? this.label,
      secondary: secondary ?? this.secondary,
    );
  }

  @override
  MoneyTextStyles lerp(ThemeExtension<MoneyTextStyles>? other, double t) {
    if (other is! MoneyTextStyles) return this;
    return t < 0.5 ? this : other;
  }
}

class AppTheme {
  static ThemeData light() => _build(primary: AppColors.primary, primaryLight: AppColors.primaryLight);

  /// Tema do módulo Troca Cheque (verde) — aplicado apenas dentro do
  /// ChequeShell via um Theme() local, sem tocar no MaterialApp global.
  static ThemeData cheque() => _build(primary: ChequeColors.primary, primaryLight: ChequeColors.primaryLight);

  static ThemeData _build({required Color primary, required Color primaryLight}) {
    final base = ThemeData.light(useMaterial3: true);
    final textTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bg,
      textTheme: textTheme,
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        secondary: AppColors.mint,
        error: AppColors.red,
        surface: AppColors.surface,
      ),
      extensions: [MoneyTextStyles.build(AppColors.text, AppColors.textMuted)],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.text,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shadowColor: primary.withOpacity(0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          animationDuration: const Duration(milliseconds: 160),
        ),
      ),
      // FUNDO COM COR em TODO botão de texto do app (Cancelar/Confirmar de
      // diálogos, "Pagar", "Cobrar", "Dar Baixa", botões de AlertDialog,
      // do DatePicker/TimePicker do calendário, etc.) — antes ficavam sem
      // nenhum fundo (texto solto), o que os deixava quase invisíveis em
      // prints de tela. Agora todo TextButton do app sai com uma pílula
      // colorida por padrão, sem precisar mexer em cada botão um por um.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          backgroundColor: primaryLight,
          foregroundColor: primary,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      // Mesmo raciocínio para os OutlinedButton (ex.: botões de escolher
      // data/calendário na tela de Operações) — agora saem com fundo
      // preenchido em vez de só a borda fina, ficando bem mais visíveis.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: primaryLight,
          foregroundColor: primary,
          side: BorderSide(color: primary.withOpacity(0.35), width: 1.2),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.bgAlt,
        selectedColor: primaryLight,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text),
        secondaryLabelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primary),
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        elevation: 0,
        height: 64,
        indicatorColor: primaryLight,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: MaterialStateProperty.resolveWith((states) => TextStyle(
              fontSize: 11,
              fontWeight: states.contains(MaterialState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: states.contains(MaterialState.selected) ? primary : AppColors.textMuted,
            )),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Color(0x73000000),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: AppColors.text,
        contentTextStyle: const TextStyle(color: Colors.white),
      ),
      // Transição padrão de navegação do app inteiro: fade + avanço
      // horizontal suave (SharedAxisTransition), no lugar do slide
      // padrão do Android/iOS — mais fluida e moderna, sem ser lenta.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final plataforma in TargetPlatform.values)
            plataforma: const _SharedAxisPageTransitionsBuilder(),
        },
      ),
      useMaterial3: true,
    );
  }
}

/// Widget de estado vazio reutilizável (Ponto 3): usado em todas as
/// listas do app (cheques, parcelas, clientes, relatórios etc.) no lugar
/// de uma frase solta no meio da tela.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Color? accentColor;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: color.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: color),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: AppColors.textSoft, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selo discreto "↻ Prorrogado" (Ponto 6) — só deve ser exibido quando o
/// chamador já confirmou, a partir do histórico real da operação, que
/// houve prorrogação. Este widget não decide isso, apenas exibe.
class ProrrogadoBadge extends StatelessWidget {
  const ProrrogadoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.gold.withOpacity(0.13),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.gold.withOpacity(0.35)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.replay_rounded, size: 11, color: AppColors.gold),
          SizedBox(width: 3),
          Text(
            'Prorrogado',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.gold),
          ),
        ],
      ),
    );
  }
}

/// Badge de status reutilizável (Ponto 5): pílula colorida com fundo
/// suave, usada nos cards de cheque e de parcela.
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const StatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// Botão de EDITAR padronizado do app: círculo verde de destaque com
/// ícone de lápis, tamanho "profissional" (44dp por padrão — dentro da
/// área mínima de toque recomendada), usado em qualquer lista (cheques,
/// clientes, operações, parcelas) no lugar de um ícone pequeno e
/// discreto perdido no canto do card.
class EditIconButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;
  final double size;

  const EditIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Editar',
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.greenLight,
        shape: CircleBorder(side: BorderSide(color: AppColors.green.withOpacity(0.25))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(Icons.edit_rounded, size: size * 0.45, color: AppColors.green),
          ),
        ),
      ),
    );
  }
}

/// Botão de REMOVER padronizado do app: mesmo estilo circular do
/// [EditIconButton], em vermelho suave, para as telas que precisam das
/// duas ações lado a lado (editar em destaque, remover mais discreto).
class DeleteIconButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;
  final double size;

  const DeleteIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Remover',
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.redLight,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(Icons.delete_outline_rounded, size: size * 0.45, color: AppColors.red),
          ),
        ),
      ),
    );
  }
}

/// Centraliza e limita a largura do conteúdo em telas largas (tablet,
/// dobrável, desktop/web) para os cards e textos não ficarem esticados
/// de ponta a ponta da tela — no celular (a grande maioria dos usuários)
/// não muda absolutamente nada, pois a tela já é mais estreita que o
/// limite definido.
class ResponsiveContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveContent({super.key, required this.child, this.maxWidth = 640});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Aplica SharedAxisTransition (do pacote `animations`) como transição
/// padrão de TODAS as rotas do MaterialApp, sem precisar trocar
/// Navigator.push por uma rota customizada em cada tela.
class _SharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SharedAxisPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: SharedAxisTransitionType.horizontal,
      fillColor: Theme.of(context).scaffoldBackgroundColor,
      child: child,
    );
  }
}

/// Cores de status financeiro, iguais em ambos os módulos:
/// 🟢 em_dia · 🔴 atrasado · ⚪ neutro (sem operação em aberto)
Color statusFinanceiroColor(String status) {
  switch (status) {
    case 'em_dia':
      return AppColors.mint;
    case 'atrasado':
      return AppColors.red;
    default:
      return AppColors.textSoft;
  }
}

Color statusChequeColor(String status) {
  switch (status) {
    case 'pago':
      return AppColors.mint;
    case 'atrasado':
      return AppColors.red;
    case 'cancelado':
      return AppColors.slate;
    default:
      return AppColors.green; // pendente / vencimento previsto
  }
}

/// Diálogo padrão modernizado (Problema 3): ícone circular colorido no
/// topo, cantos bem arredondados, tipografia consistente com o resto do
/// app — usado nos modais de "Baixa"/status e de "Compartilhar por
/// WhatsApp" nos dois módulos. Mantém a mesma API de `showDialog` (o
/// chamador decide o que cada botão devolve via `Navigator.pop`).
Future<T?> showAppAlertDialog<T>({
  required BuildContext context,
  required IconData icon,
  required Color accentColor,
  required String title,
  required String message,
  required List<Widget> actions,
}) {
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Theme.of(ctx).scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accentColor, size: 28),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.text),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: AppColors.textSoft, height: 1.4),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: actions
                  .map((a) => Expanded(child: a))
                  .expand((w) => [w, const SizedBox(width: 10)])
                  .toList()
                ..removeLast(),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Modal de "Dar baixa" (pagamento) padronizado e modernizado (Problema
/// 3): mesmo header com ícone/título/mensagem do `showAppAlertDialog`,
/// mas com um campo de valor embutido — usado em todo lugar do app onde
/// se registra o pagamento de uma parcela/cobrança/principal. Devolve o
/// texto digitado no campo (ou null se cancelado), já pronto para
/// `double.parse`.
Future<String?> showAppBaixaDialog({
  required BuildContext context,
  required String title,
  String? subtitle,
  required TextEditingController controller,
  String fieldLabel = 'Valor pago (R\$)',
  Color accentColor = AppColors.mint,
}) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (_) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: accentColor.withOpacity(.12), shape: BoxShape.circle),
                child: Icon(Icons.payments_outlined, color: accentColor, size: 28),
              ),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.text)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft)),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: fieldLabel,
                prefixIcon: const Icon(Icons.attach_money),
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Confirmar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return confirmado == true ? controller.text : null;
}
